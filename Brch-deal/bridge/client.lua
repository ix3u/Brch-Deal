local function started(name)
    return GetResourceState(name) == 'started'
end

local function loadAsset(request, isLoaded, asset)
    request(asset)
    local timeout = GetGameTimer() + 3000
    while not isLoaded(asset) and GetGameTimer() < timeout do Wait(0) end
end

local function nativeNotify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

local BLOCKED_WHILE_BUSY = { 21, 22, 24, 25, 30, 31 }

local function nativeProgress(label, duration, anim)
    local ped = PlayerPedId()
    loadAsset(RequestAnimDict, HasAnimDictLoaded, anim.dict)
    TaskPlayAnim(ped, anim.dict, anim.name, 8.0, -8.0, -1, 49, 0, false, false, false)

    BeginTextCommandBusyspinnerOn('STRING')
    AddTextComponentSubstringPlayerName(label .. '  ~c~[X]')
    EndTextCommandBusyspinnerOn(4)

    local finish, ok = GetGameTimer() + duration, true
    while GetGameTimer() < finish do
        for i = 1, #BLOCKED_WHILE_BUSY do DisableControlAction(0, BLOCKED_WHILE_BUSY[i], true) end
        if IsControlJustPressed(0, 73) or IsPedDeadOrDying(ped, true) then
            ok = false
            break
        end
        Wait(0)
    end

    BusyspinnerOff()
    ClearPedTasks(ped)
    RemoveAnimDict(anim.dict)
    return ok
end

local frameworks = {}

frameworks['qb-core'] = function()
    local QBCore = exports['qb-core']:GetCoreObject()

    return {
        notify = function(msg, kind)
            QBCore.Functions.Notify(msg, kind)
        end,

        progress = function(label, duration, anim)
            local p = promise.new()
            QBCore.Functions.Progressbar('brch_deal', label, duration, false, true,
                { disableMovement = true, disableCarMovement = true, disableCombat = true },
                { animDict = anim.dict, anim = anim.name, flags = 49 }, {}, {},
                function() p:resolve(true) end,
                function() p:resolve(false) end)
            local ok = Citizen.Await(p)
            ClearPedTasks(PlayerPedId())
            return ok
        end,
    }
end

frameworks.qbx_core = function()
    return {
        notify = function(msg, kind)
            exports.qbx_core:Notify(msg, kind == 'primary' and 'inform' or kind)
        end,
    }
end

local framework = (frameworks[Config.Framework] or function() return {} end)()

Bridge = {
    loadAsset = loadAsset,
    notify = framework.notify or nativeNotify,
    progress = framework.progress or nativeProgress,
}

function Bridge.imagePath()
    if started('ox_inventory') then return 'nui://ox_inventory/web/images/' end
    for _, name in ipairs({ 'qb-inventory', 'ps-inventory', 'lj-inventory' }) do
        if started(name) then return ('nui://%s/html/images/'):format(name) end
    end
    return ''
end

function Bridge.addPlayerTargets(options)
    if started('ox_target') then
        local list = {}
        for i, opt in ipairs(options) do
            list[i] = {
                name = opt.name,
                icon = opt.icon,
                label = opt.label,
                distance = opt.distance,
                canInteract = opt.canInteract,
                onSelect = function(data) opt.action(data.entity) end,
            }
        end
        exports.ox_target:addGlobalPlayer(list)
    elseif started('qb-target') then
        exports['qb-target']:AddGlobalPlayer({ options = options, distance = options[1].distance })
    end
end

function Bridge.removePlayerTargets(options)
    local names, labels = {}, {}
    for i, opt in ipairs(options) do
        names[i], labels[i] = opt.name, opt.label
    end

    if started('ox_target') then
        exports.ox_target:removeGlobalPlayer(names)
    elseif started('qb-target') then
        exports['qb-target']:RemoveGlobalPlayer(labels)
    end
end
