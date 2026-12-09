local function fullName(first, last)
    local name = ('%s %s'):format(first or '', last or ''):match('^%s*(.-)%s*$')
    return name ~= '' and name or nil
end

local function itemEntry(name, label, amount, image, slot, info)
    return {
        name = name,
        label = label or name,
        amount = amount,
        image = image or name .. '.png',
        slot = slot,
        info = info,
    }
end

local function playerDataFramework(getPlayer)
    local function data(src)
        local player = getPlayer(src)
        return player and player.PlayerData, player
    end

    return {
        hasBank = true,

        exists = function(src)
            return getPlayer(src) ~= nil
        end,

        name = function(src)
            local pd = data(src)
            return pd and fullName(pd.charinfo.firstname, pd.charinfo.lastname)
        end,

        key = function(src)
            local pd = data(src)
            return pd and pd.citizenid
        end,

        isDown = function(src)
            local pd = data(src)
            return pd ~= nil and (pd.metadata.isdead or pd.metadata.inlaststand) == true
        end,

        money = function(src, account)
            local pd = data(src)
            return pd and pd.money[account] or 0
        end,

        removeMoney = function(src, account, amount)
            local _, player = data(src)
            return player ~= nil and player.Functions.RemoveMoney(account, amount, 'brch-deal') == true
        end,

        addMoney = function(src, account, amount)
            local _, player = data(src)
            if player then player.Functions.AddMoney(account, amount, 'brch-deal') end
        end,
    }
end

local frameworks = {}

frameworks['qb-core'] = function()
    local QBCore = exports['qb-core']:GetCoreObject()
    local items = QBCore.Shared.Items
    local framework = playerDataFramework(QBCore.Functions.GetPlayer)

    framework.inventory = {
        definition = function(name)
            return items[name]
        end,

        item = function(src, name)
            local player = QBCore.Functions.GetPlayer(src)
            local it = player and player.Functions.GetItemByName(name)
            if not it then return end
            local def = items[name] or {}
            return itemEntry(name, it.label or def.label, it.amount, it.image or def.image, it.slot, it.info)
        end,

        canCarry = function()
            return true
        end,

        remove = function(src, it, amount)
            local player = QBCore.Functions.GetPlayer(src)
            return player ~= nil and player.Functions.RemoveItem(it.name, amount, it.slot) == true
        end,

        add = function(src, it, amount)
            local player = QBCore.Functions.GetPlayer(src)
            return player ~= nil and player.Functions.AddItem(it.name, amount, nil, it.info) == true
        end,

        feedback = function(src, name, action, amount)
            TriggerClientEvent('qb-inventory:client:ItemBox', src, items[name], action, amount)
        end,
    }

    return framework
end

frameworks.qbx_core = function()
    return playerDataFramework(function(src)
        return exports.qbx_core:GetPlayer(src)
    end)
end

frameworks.vrp = function()
    load(LoadResourceFile('vrp', 'lib/utils.lua'), '@vrp/lib/utils.lua')()
    local vRP = module('vrp', 'lib/Proxy').getInterface('vRP')

    local function user(src)
        return vRP.getUserId(src)
    end

    return {
        hasBank = true,

        exists = function(src)
            return user(src) ~= nil
        end,

        name = function(src)
            local identity = vRP.getUserIdentity(user(src))
            return identity and fullName(identity.firstname, identity.name)
        end,

        key = function(src)
            local id = user(src)
            return id and 'vrp:' .. id
        end,

        isDown = function()
            return false
        end,

        money = function(src, account)
            local id = user(src)
            if not id then return 0 end
            return account == 'bank' and vRP.getBankMoney(id) or vRP.getMoney(id)
        end,

        removeMoney = function(src, account, amount)
            local id = user(src)
            if not id then return false end
            if account == 'cash' then return vRP.tryPayment(id, amount) == true end
            local balance = vRP.getBankMoney(id)
            if balance < amount then return false end
            vRP.setBankMoney(id, balance - amount)
            return true
        end,

        addMoney = function(src, account, amount)
            local id = user(src)
            if not id then return end
            if account == 'cash' then return vRP.giveMoney(id, amount) end
            vRP.setBankMoney(id, vRP.getBankMoney(id) + amount)
        end,

        inventory = {
            definition = function(name)
                return { label = vRP.getItemName(name) }
            end,

            item = function(src, name)
                local count = vRP.getInventoryItemAmount(user(src), name)
                if count < 1 then return end
                return itemEntry(name, vRP.getItemName(name), count)
            end,

            canCarry = function(src, it, amount)
                local id = user(src)
                return vRP.getInventoryWeight(id) + vRP.getItemWeight(it.name) * amount <= vRP.getInventoryMaxWeight(id)
            end,

            remove = function(src, it, amount)
                return vRP.tryGetInventoryItem(user(src), it.name, amount, false) == true
            end,

            add = function(src, it, amount)
                vRP.giveInventoryItem(user(src), it.name, amount, false)
                return true
            end,
        },
    }
end

frameworks.standalone = function()
    local ox = exports.ox_inventory

    return {
        hasBank = false,

        exists = function()
            return true
        end,

        name = function() end,
        key = function() end,

        isDown = function()
            return false
        end,

        money = function(src, account)
            return account == 'cash' and ox:GetItemCount(src, 'money') or 0
        end,

        removeMoney = function(src, account, amount)
            return account == 'cash' and ox:RemoveItem(src, 'money', amount) == true
        end,

        addMoney = function(src, _, amount)
            ox:AddItem(src, 'money', amount)
        end,
    }
end

local function oxInventory()
    local ox = exports.ox_inventory

    return {
        definition = function(name)
            local def = ox:Items(name)
            return def and { label = def.label, image = def.client and def.client.image }
        end,

        item = function(src, name)
            local count = ox:GetItemCount(src, name)
            if count < 1 then return end
            local slot = ox:GetSlotWithItem(src, name) or {}
            local meta = slot.metadata or {}
            return itemEntry(name, meta.label or slot.label, count, meta.image and meta.image .. '.png')
        end,

        canCarry = function(src, it, amount)
            return ox:CanCarryItem(src, it.name, amount) == true
        end,

        remove = function(src, it, amount)
            return ox:RemoveItem(src, it.name, amount) == true
        end,

        add = function(src, it, amount)
            return ox:AddItem(src, it.name, amount) == true
        end,
    }
end

local loader = frameworks[Config.Framework]
assert(loader, ('[Brch-deal] Unknown framework "%s"'):format(Config.Framework))

local framework = loader()
local inventory = GetResourceState('ox_inventory') == 'started' and oxInventory() or framework.inventory
assert(inventory, '[Brch-deal] No supported inventory found')

Bridge = {
    hasBank = framework.hasBank,
    money = framework.money,
    removeMoney = framework.removeMoney,
    canCarry = inventory.canCarry,
    removeItem = inventory.remove,
    addItem = inventory.add,
    item = inventory.item,
}

function Bridge.exists(src)
    src = tonumber(src)
    return src ~= nil and GetPlayerName(src) ~= nil and framework.exists(src)
end

function Bridge.name(src)
    return framework.name(src) or GetPlayerName(src)
end

function Bridge.key(src)
    return framework.key(src) or GetPlayerIdentifierByType(src, 'license')
end

function Bridge.isDown(src)
    if framework.isDown(src) or Player(src).state.isDead then return true end
    local ped = GetPlayerPed(src)
    return ped ~= 0 and GetEntityHealth(ped) <= 100
end

function Bridge.addMoney(src, account, amount)
    if amount > 0 then framework.addMoney(src, account, amount) end
end

function Bridge.definition(name)
    local def = inventory.definition(name) or inventory.definition(name:lower()) or {}
    return { label = def.label or name, image = def.image or name .. '.png' }
end

function Bridge.itemFeedback(src, name, action, amount)
    if inventory.feedback then inventory.feedback(src, name, action, amount) end
end
