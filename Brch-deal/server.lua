local Text = Config.Text
local KVP_PREFIX = 'brch_deal:'
local BOARD_SIZE = 35
local BOARD_CACHE = 30000
local FIGHT_RADIUS = 60.0
local RECOVER_RANGE = 4.5

local offers, deals, scams, cooldowns = {}, {}, {}, {}
local lastId = 0

local function nextId()
    lastId = lastId + 1
    return lastId
end


local function online(src)
    return src ~= nil and GetPlayerName(src) ~= nil
end

local function coordsOf(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and GetEntityCoords(ped) or nil
end

local function distance(a, b)
    local ca, cb = coordsOf(a), coordsOf(b)
    return ca and cb and #(ca - cb) or math.huge
end

local function notify(src, key, kind, ...)
    if not online(src) then return end
    local msg = Text[key] or key
    if ... then msg = msg:format(...) end
    TriggerClientEvent('brch:deal:notify', src, msg, kind or 'error')
end

local function playSound(src, name)
    local pos = coordsOf(src)
    if pos then TriggerClientEvent('brch:deal:sound', -1, name, pos) end
end

local function closeUI(...)
    for _, src in ipairs({ ... }) do
        if online(src) then TriggerClientEvent('brch:deal:closeUI', src) end
    end
end

local function involves(entry, src)
    return entry.sellerId == src or entry.buyerId == src
end

local function isBusy(src)
    for _, list in ipairs({ offers, deals }) do
        for _, entry in pairs(list) do
            if involves(entry, src) then return true end
        end
    end
    return false
end


local function cooldownLeft(src)
    local left = (cooldowns[Bridge.key(src)] or 0) - os.time()
    return left > 0 and left or nil
end

local function startCooldown(src)
    cooldowns[Bridge.key(src)] = os.time() + Config.SellCooldown
end

local function checkCooldown(src)
    local left = cooldownLeft(src)
    if left then return 'cooldown', ('%d min'):format(math.ceil(left / 60)) end
end


local board, boardTime = nil, 0

local function storageKey(src)
    local key = Bridge.key(src)
    return key and KVP_PREFIX .. key
end

local function readStats(src)
    local key = storageKey(src)
    local data = key and json.decode(GetResourceKvpString(key) or '{}') or {}
    return {
        sold = data.sold or 0,
        bought = data.bought or 0,
        scams = data.scams or 0,
        name = data.name,
        alias = data.alias,
    }, key
end

local function writeStats(src, change)
    local data, key = readStats(src)
    if not key then return end

    local name = Bridge.name(src)
    if not change and data.name == name then return end
    if change then change(data) end

    data.name = name
    SetResourceKvp(key, json.encode(data))
    board = nil
end

local function increment(src, field)
    writeStats(src, function(data) data[field] = data[field] + 1 end)
end

local function getBoard()
    if board and GetGameTimer() - boardTime < BOARD_CACHE then return board end

    local list = {}
    local handle = StartFindKvp(KVP_PREFIX)
    if handle ~= -1 then
        repeat
            local key = FindKvp(handle)
            local row = key and json.decode(GetResourceKvpString(key) or '{}')
            if row and row.name then
                local sold, bought, scamCount = row.sold or 0, row.bought or 0, row.scams or 0
                list[#list + 1] = {
                    key = key,
                    name = row.alias or row.name,
                    sold = sold,
                    bought = bought,
                    scams = scamCount,
                    score = sold * 2 + bought - scamCount * 3,
                }
            end
        until not key
        EndFindKvp(handle)
    end

    table.sort(list, function(a, b) return a.score > b.score end)
    board, boardTime = { table.unpack(list, 1, math.min(BOARD_SIZE, #list)) }, GetGameTimer()
    return board
end

local function rankOf(src)
    local key = storageKey(src)
    for i, row in ipairs(getBoard()) do
        if row.key == key then return i end
    end
end

local function publicProfile(src)
    local data = readStats(src)
    data.name, data.alias, data.rank = Bridge.name(src), nil, rankOf(src)
    return data
end

local function ownProfile(src)
    local data = readStats(src)
    data.name, data.rank, data.me = Bridge.name(src), rankOf(src), true
    return data
end


local BANNED_WORDS = {
    'fuck', 'fuk', 'shit', 'bitch', 'cunt', 'dick', 'pussy', 'nigg', 'fag', 'whore', 'slut', 'cock', 'asshole',
    'bastard', 'rape', 'porn', 'sex', 'penis', 'vagina', 'retard', 'hitler', 'nazi',
    'sharmo', 'sharmu', 'gahba', 'qahba', 'ga7ba', 'kosom', 'kusom', 'kuss', 'zebi', 'zby', 'manyak', 'manyok',
    'nayek', 'neek', 'khara', 'kalb', 'ibnel', 'ayre', 'ayri', 'tiz', 'teez', 'mnyok', 'dayooth', 'dayouth', 'ashtar',
}

local LEET = { ['0'] = 'o', ['1'] = 'i', ['3'] = 'e', ['4'] = 'a', ['5'] = 's' }

local function cleanAlias(alias)
    if type(alias) ~= 'string' or alias:find('[^%w _%-]') then return end
    alias = alias:match('^%s*(.-)%s*$')
    if #alias > 16 or (#alias > 0 and #alias < 3) then return end

    local plain = alias:lower():gsub('%d', LEET):gsub('[^%a]', '')
    for _, word in ipairs(BANNED_WORDS) do
        if plain:find(word, 1, true) then return end
    end
    return alias
end


local catalog

local function getCatalog()
    if catalog then return catalog end
    catalog = {}
    for _, entry in ipairs(Config.Items) do
        local def = Bridge.definition(entry.name)
        catalog[entry.name] = { name = entry.name, label = def.label, image = def.image, max = math.max(1, entry.max or 1) }
    end
    return catalog
end

local function ownedCount(src, name)
    local it = Bridge.item(src, name)
    return it and it.amount or 0
end


local function settle(deal)
    if deals[deal.id] ~= deal then return false end
    deals[deal.id] = nil
    return true
end

local function refund(deal)
    if online(deal.buyerId) then Bridge.addMoney(deal.buyerId, deal.method, deal.price) end
end

local function transferItem(deal)
    local seller, buyer = deal.sellerId, deal.buyerId
    local it = Bridge.item(seller, deal.item)

    if not it or it.amount < deal.amount then return 'no_item' end
    if not Bridge.canCarry(buyer, it, deal.amount) then return 'buyer_full' end
    if not Bridge.removeItem(seller, it, deal.amount) then return 'failed' end
    if not Bridge.addItem(buyer, it, deal.amount) then
        Bridge.addItem(seller, it, deal.amount)
        return 'buyer_full'
    end

    Bridge.itemFeedback(seller, deal.item, 'remove', deal.amount)
    Bridge.itemFeedback(buyer, deal.item, 'add', deal.amount)
end

local function deliver(deal)
    if not settle(deal) then return end
    local seller, buyer = deal.sellerId, deal.buyerId
    closeUI(seller, buyer)

    if not Bridge.exists(seller) or not Bridge.exists(buyer) then return refund(deal) end

    local failure = transferItem(deal)
    if failure then
        refund(deal)
        notify(seller, failure)
        return notify(buyer, failure)
    end

    Bridge.addMoney(seller, deal.method, deal.price)
    startCooldown(seller)
    increment(seller, 'sold')
    increment(buyer, 'bought')
    notify(seller, 'done', 'success')
    notify(buyer, 'done', 'success')
end


local function findScam(victim)
    local now = os.time()
    for _, entry in pairs(scams) do
        if entry.victimId == victim and now < entry.expiresAt then return entry end
    end
end

local function clearScam(id)
    local entry = scams[id]
    if not entry then return end
    if online(entry.scammerId) then Player(entry.scammerId).state:set('brchDealScammer', nil, true) end
    scams[id] = nil
end

local function startFight(seller, buyer)
    local payload = { countdown = Config.FightCountdown }
    local center = coordsOf(seller) or coordsOf(buyer)

    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local pos = coordsOf(src)
        if src == seller or src == buyer or (center and pos and #(pos - center) <= FIGHT_RADIUS) then
            TriggerClientEvent('brch:deal:fight', src, payload)
        end
    end
end

local function scam(deal)
    if not settle(deal) then return end
    local seller, buyer = deal.sellerId, deal.buyerId
    closeUI(seller, buyer)

    if not Bridge.exists(seller) or not Bridge.exists(buyer) then return refund(deal) end

    Bridge.addMoney(seller, deal.method, deal.price)
    startCooldown(seller)

    local id = nextId()
    scams[id] = { id = id, scammerId = seller, victimId = buyer, amount = deal.price, expiresAt = os.time() + Config.ScamTime }
    Player(seller).state:set('brchDealScammer', buyer, true)

    increment(seller, 'scams')
    notify(seller, 'scammer')
    notify(buyer, 'scammed')
    startFight(seller, buyer)
end


local function validatePair(seller, buyer)
    if not buyer or buyer == seller or not Bridge.exists(buyer) then return 'failed' end
    local reason, extra = checkCooldown(seller)
    if reason then return reason, extra end
    if isBusy(seller) or isBusy(buyer) then return 'busy' end
end

local function sendOffer(offer, seller)
    TriggerClientEvent('brch:deal:showOffer', offer.buyerId, {
        id = offer.id,
        sellerName = Bridge.name(seller),
        label = offer.label,
        image = offer.image,
        amount = offer.amount,
        price = offer.price,
        bank = Bridge.hasBank,
        profile = publicProfile(seller),
    })

    SetTimeout(Config.OfferTimeout * 1000, function()
        if offers[offer.id] ~= offer then return end
        offers[offer.id] = nil
        closeUI(offer.buyerId, seller)
        notify(seller, 'declined')
    end)
end

local function sendDecision(offer, deal)
    TriggerClientEvent('brch:deal:showDecision', deal.sellerId, {
        id = deal.id,
        buyerName = offer.buyerName,
        profile = publicProfile(deal.buyerId),
        label = offer.label,
        image = offer.image,
        amount = offer.amount,
        price = offer.price,
        method = deal.method,
    })

    SetTimeout(Config.DecisionTimeout * 1000, function() deliver(deal) end)
end

local function recoverFailure(src, target)
    local entry = findScam(src)
    if not entry or entry.scammerId ~= target then return 'scam_expired' end
    if distance(src, target) > RECOVER_RANGE then return 'too_far' end
    if not Bridge.isDown(target) then return 'not_down' end
    return nil, entry
end

local function paymentFailure(offer, buyer, method)
    local seller = offer.sellerId
    if not online(seller) or distance(buyer, seller) > Config.MaxDealDistance then return 'too_far' end
    if not offer.fake and ownedCount(seller, offer.item) < offer.amount then return 'no_item' end
    if Bridge.money(buyer, method) < offer.price or not Bridge.removeMoney(buyer, method, offer.price) then return 'no_money' end
end


local handlers = {}

function handlers.open(src, buyer)
    buyer = tonumber(buyer)
    local reason, extra = validatePair(src, buyer)
    if reason then return false, reason, extra end

    writeStats(src)
    local items = {}
    for _, entry in ipairs(Config.Items) do
        local def = getCatalog()[entry.name]
        items[#items + 1] = {
            name = def.name,
            label = def.label,
            image = def.image,
            max = def.max,
            owned = math.min(ownedCount(src, def.name), def.max),
        }
    end

    return true, { items = items, target = buyer, profile = publicProfile(buyer) }
end

function handlers.createDeal(src, buyer, name, amount, unitPrice, fake)
    buyer = tonumber(buyer)
    amount = math.floor(tonumber(amount) or 0)
    unitPrice = math.floor(tonumber(unitPrice) or 0)
    fake = fake == true

    local def = type(name) == 'string' and getCatalog()[name]
    local price = amount * unitPrice

    local reason, extra = validatePair(src, buyer)
    if reason then return false, reason, extra end
    if not def or amount < 1 or amount > def.max or unitPrice < 1 or price > Config.MaxPrice then return false, 'invalid' end
    if distance(src, buyer) > Config.MaxDealDistance then return false, 'too_far' end
    if not fake and ownedCount(src, name) < amount then return false, 'no_item' end

    writeStats(buyer)
    local it = Bridge.item(src, name) or def
    local offer = {
        id = nextId(),
        sellerId = src,
        buyerId = buyer,
        buyerName = Bridge.name(buyer),
        item = name,
        label = it.label,
        image = it.image,
        amount = amount,
        price = price,
        fake = fake,
    }

    offers[offer.id] = offer
    sendOffer(offer, src)
    return true
end

function handlers.canRecover(src, target)
    local reason = recoverFailure(src, tonumber(target))
    if reason then return false, reason end
    return true
end

function handlers.leaderboard(src)
    writeStats(src)
    local mine = storageKey(src)
    local rows = {}
    for i, row in ipairs(getBoard()) do
        rows[i] = { name = row.name, sold = row.sold, bought = row.bought, scams = row.scams, me = row.key == mine or nil }
    end
    return { rows = rows, me = ownProfile(src) }
end

function handlers.setAlias(src, alias)
    alias = cleanAlias(alias)
    if not alias then return false end
    writeStats(src, function(data) data.alias = alias ~= '' and alias or nil end)
    return true
end


RegisterNetEvent('brch:deal:call', function(name, id, ...)
    local src = source
    local handler = handlers[name]
    if handler then TriggerClientEvent('brch:deal:call', src, id, handler(src, ...)) end
end)

RegisterNetEvent('brch:deal:respond', function(id, method)
    local src = source
    local offer = offers[id]
    if not offer or offer.buyerId ~= src then return end
    offers[id] = nil

    local seller = offer.sellerId
    closeUI(seller)

    if method == 'decline' then return notify(seller, 'declined') end
    if method ~= 'cash' and not (method == 'bank' and Bridge.hasBank) then return end

    local failure = paymentFailure(offer, src, method)
    if failure then
        playSound(src, 'failed')
        notify(src, failure)
        return notify(seller, failure)
    end

    local deal = { id = id, sellerId = seller, buyerId = src, item = offer.item, amount = offer.amount, price = offer.price, method = method }
    deals[id] = deal

    TriggerClientEvent('brch:deal:paid', src, { role = 'buyer', price = deal.price, method = method })
    TriggerClientEvent('brch:deal:paid', seller, { role = 'seller', price = deal.price, method = method })
    playSound(src, 'pay')

    if offer.fake then return scam(deal) end
    sendDecision(offer, deal)
end)

RegisterNetEvent('brch:deal:decision', function(id, choice)
    local deal = deals[id]
    if not deal or deal.sellerId ~= source then return end
    if choice == 'deliver' then
        deliver(deal)
    elseif choice == 'scam' then
        scam(deal)
    end
end)

RegisterNetEvent('brch:deal:recover', function(target)
    local src = source
    target = tonumber(target)
    local reason, entry = recoverFailure(src, target)
    if reason then return notify(src, reason) end

    local amount = math.min(entry.amount, Bridge.money(target, 'cash'))
    if amount <= 0 or not Bridge.removeMoney(target, 'cash', amount) then return notify(src, 'nothing_left') end

    Bridge.addMoney(src, 'cash', amount)
    clearScam(entry.id)
    notify(src, 'recovered', 'success', amount)
    notify(target, 'robbed', 'error', amount)
end)

AddEventHandler('playerDropped', function()
    local src = source

    for id, offer in pairs(offers) do
        if involves(offer, src) then
            offers[id] = nil
            local other = offer.sellerId == src and offer.buyerId or offer.sellerId
            closeUI(other)
            notify(other, 'cancelled')
        end
    end

    for _, deal in pairs(deals) do
        if involves(deal, src) and settle(deal) then
            refund(deal)
            closeUI(deal.sellerId, deal.buyerId)
            notify(deal.sellerId, 'cancelled')
        end
    end

    for id, entry in pairs(scams) do
        if entry.scammerId == src or entry.victimId == src then clearScam(id) end
    end
end)

CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()

        for id, entry in pairs(scams) do
            if now >= entry.expiresAt then
                clearScam(id)
                notify(entry.victimId, 'scam_expired')
            end
        end

        for key, expiresAt in pairs(cooldowns) do
            if now >= expiresAt then cooldowns[key] = nil end
        end
    end
end)
