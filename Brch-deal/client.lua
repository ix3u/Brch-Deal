local Text = Config.Text

local TARGET_DISTANCE = 2.5
local CALL_TIMEOUT = 10000

local TABLET = {
    dict = 'amb@code_human_in_bus_passenger_idles@female@tablet@base',
    name = 'base',
    model = `prop_cs_tablet`,
}

local SEARCH_ANIM = {
    dict = 'anim@gangops@facility@servers@bodysearch@',
    name = 'player_search',
}

local FIGHT_BLOCKED = { 24, 47, 58, 140, 141, 142, 257, 263, 264 }

local uiOpen, pendingBuyer, tablet = false, nil, nil


local calls, lastCall = {}, 0

local function call(name, ...)
    lastCall = lastCall + 1
    local id, p = lastCall, promise.new()
    calls[id] = p

    TriggerServerEvent('brch:deal:call', name, id, ...)
    SetTimeout(CALL_TIMEOUT, function()
        if calls[id] then
            calls[id] = nil
            p:resolve({ n = 0 })
        end
    end)

    local result = Citizen.Await(p)
    return table.unpack(result, 1, result.n)
end

RegisterNetEvent('brch:deal:call', function(id, ...)
    local p = calls[id]
    if not p then return end
    calls[id] = nil
    p:resolve(table.pack(...))
end)


local function message(reason, extra)
    local msg = Text[reason] or Text.failed
    return extra and msg:format(extra) or msg
end

local function serverIdOf(ped)
    local index = NetworkGetPlayerIndexFromPed(ped)
    return index ~= -1 and GetPlayerServerId(index) or nil
end


local function holdTablet()
    local ped = PlayerPedId()
    if tablet or IsPedInAnyVehicle(ped, false) or IsPedDeadOrDying(ped, true) then return end

    Bridge.loadAsset(RequestAnimDict, HasAnimDictLoaded, TABLET.dict)
    Bridge.loadAsset(RequestModel, HasModelLoaded, TABLET.model)
    if not uiOpen or tablet then return end

    tablet = CreateObject(TABLET.model, GetEntityCoords(ped), true, true, false)
    AttachEntityToEntity(tablet, ped, GetPedBoneIndex(ped, 60309), 0.03, 0.002, 0.0, 10.0, 160.0, 0.0, true, false, false, false, 2, true)
    TaskPlayAnim(ped, TABLET.dict, TABLET.name, 3.0, 3.0, -1, 49, 0, false, false, false)
    SetModelAsNoLongerNeeded(TABLET.model)
end

local function dropTablet()
    if not tablet then return end
    StopAnimTask(PlayerPedId(), TABLET.dict, TABLET.name, 1.0)
    DeleteEntity(tablet)
    RemoveAnimDict(TABLET.dict)
    tablet = nil
end


local function openUI(action, data)
    uiOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = action, data = data, imagePath = Bridge.imagePath(), maxPrice = Config.MaxPrice })
    CreateThread(holdTablet)
end

local function closeUI()
    uiOpen, pendingBuyer = false, nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    dropTablet()
end


local function startDeal(buyer)
    if not buyer or uiOpen then return end
    local ok, data, extra = call('open', buyer)
    if not ok then return Bridge.notify(message(data, extra), 'error') end
    pendingBuyer = buyer
    openUI('sell', data)
end

local function recover(target)
    if not target then return end
    local ok, reason = call('canRecover', target)
    if not ok then return Bridge.notify(message(reason), 'error') end

    if Bridge.progress(Text.robbing, Config.RobDuration, SEARCH_ANIM) then
        TriggerServerEvent('brch:deal:recover', target)
    else
        Bridge.notify(Text.cancelled, 'error')
    end
end

local fightUntil, fightLocked = 0, false

local function lockForFight(seconds)
    fightUntil = GetGameTimer() + seconds * 1000
    if fightLocked then return end
    fightLocked = true

    CreateThread(function()
        local lastTick
        while GetGameTimer() < fightUntil do
            local left = math.ceil((fightUntil - GetGameTimer()) / 1000)
            if left ~= lastTick then
                lastTick = left
                PlaySoundFrontend(-1, '3_2_1', 'HUD_MINI_GAME_SOUNDSET', false)
            end
            DisablePlayerFiring(PlayerId(), true)
            for i = 1, #FIGHT_BLOCKED do DisableControlAction(0, FIGHT_BLOCKED[i], true) end
            Wait(0)
        end

        fightLocked = false
        PlaySoundFrontend(-1, 'GO', 'HUD_MINI_GAME_SOUNDSET', false)
        PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', false)
    end)
end

local function soundMix(coords)
    local dist = #(GetEntityCoords(PlayerPedId()) - coords)
    if dist > Config.SoundRange then return end

    local cam = GetFinalRenderedCamCoord()
    local heading = math.rad(GetFinalRenderedCamRot(2).z)
    local dx, dy = coords.x - cam.x, coords.y - cam.y
    local len = math.sqrt(dx * dx + dy * dy)

    local volume = Config.SoundVolume * (1 - dist / Config.SoundRange) ^ 2
    local pan = len > 0.5 and (dx * math.cos(heading) + dy * math.sin(heading)) / len * 0.8 or 0
    return volume, pan
end


local targets = {
    {
        name = 'brch_deal',
        icon = 'fas fa-handshake',
        label = Text.target_deal,
        distance = TARGET_DISTANCE,
        action = function(ped)
            CreateThread(function() startDeal(serverIdOf(ped)) end)
        end,
        canInteract = function(ped)
            return not uiOpen and not IsPedDeadOrDying(ped, true) and not IsPedDeadOrDying(PlayerPedId(), true)
        end,
    },
    {
        name = 'brch_deal_recover',
        icon = 'fas fa-hand-holding-dollar',
        label = Text.target_recover,
        distance = TARGET_DISTANCE,
        action = function(ped)
            CreateThread(function() recover(serverIdOf(ped)) end)
        end,
        canInteract = function(ped)
            local sid = serverIdOf(ped)
            return sid ~= nil and Player(sid).state.brchDealScammer == GetPlayerServerId(PlayerId())
        end,
    },
}

CreateThread(function()
    Bridge.addPlayerTargets(targets)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if uiOpen then SetNuiFocus(false, false) end
    dropTablet()
    Bridge.removePlayerTargets(targets)
end)


RegisterNetEvent('brch:deal:notify', function(msg, kind)
    Bridge.notify(msg, kind)
end)

RegisterNetEvent('brch:deal:showOffer', function(data)
    openUI('offer', data)
end)

RegisterNetEvent('brch:deal:showDecision', function(data)
    openUI('decision', data)
end)

RegisterNetEvent('brch:deal:closeUI', closeUI)

RegisterNetEvent('brch:deal:paid', function(data)
    SendNUIMessage({ action = 'paid', data = data })
end)

RegisterNetEvent('brch:deal:sound', function(name, coords)
    local volume, pan = soundMix(coords)
    if volume then SendNUIMessage({ action = 'sound', name = name, volume = volume, pan = pan }) end
end)

RegisterNetEvent('brch:deal:fight', function(data)
    if uiOpen then closeUI() end
    SendNUIMessage({ action = 'fight', data = data })
    lockForFight(data.countdown)
end)


RegisterNUICallback('sendDeal', function(data, cb)
    if not pendingBuyer or not data.item then return cb({ ok = false, error = Text.failed }) end
    local ok, reason, extra = call('createDeal', pendingBuyer, data.item, tonumber(data.amount), tonumber(data.price), data.fake == true)
    cb(ok and { ok = true } or { ok = false, error = message(reason, extra) })
end)

RegisterNUICallback('respond', function(data, cb)
    closeUI()
    TriggerServerEvent('brch:deal:respond', data.id, data.method)
    cb(1)
end)

RegisterNUICallback('decision', function(data, cb)
    closeUI()
    TriggerServerEvent('brch:deal:decision', data.id, data.choice)
    cb(1)
end)

RegisterNUICallback('leaderboard', function(_, cb)
    cb(call('leaderboard') or {})
end)

RegisterNUICallback('setAlias', function(data, cb)
    cb({ ok = call('setAlias', data.alias) == true })
end)

RegisterNUICallback('close', function(_, cb)
    closeUI()
    cb(1)
end)
