-- Casting, bobber, fight input, nets, cooking, traders and screens.
local friskkydev_lib = exports['FD-bridge']:import()

local ROD_MODEL = 'prop_fishing_rod_01'
local ROD_BONE = 60309
local IDLE_DICT, IDLE_ANIM = 'amb@world_human_stand_fishing@idle_a', 'idle_c'
local CAST_DICT, CAST_ANIM = 'mini@tennis', 'forehand_ts_md_far'
local CONTROL_ACTION, CONTROL_ACTION_MOUSE, CONTROL_STOP = 22, 24, 44 -- space, left mouse, Q (X is hands up in qb-smallresources, which locks driving)
local BLOCKED_CONTROLS = { 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 37, 44, 45, 73, 140, 141, 142, 257, 263, 264 }
local CHARGE_MS = 1100   -- time for the cast meter to go from empty to full
local FLIGHT_MS = 900

local session -- { phase, maxCast, rod, bobber, ... } while the rod is out
local traderPeds, traderBlips = {}, {}
local screenOpen = false
local netProps = {} -- net id -> { prop, blip }
local netsReceived = false
local grillProp

local function sendUi(action, data)
    SendNUIMessage({ action = action, data = data })
end

-- ---------- casting ----------

local function playAnimation(dict, name, flag, duration, stillWanted)
    if friskkydev_lib.requestAnimDict(dict) and (not stillWanted or stillWanted()) then
        TaskPlayAnim(PlayerPedId(), dict, name, 3.0, -3.0, duration or -1, flag, 0.0, false, false, false)
        RemoveAnimDict(dict)
    end
end

-- loading an animation takes a moment, and the rod may be put away by then
local function playRodAnimation(dict, name, flag, duration)
    playAnimation(dict, name, flag, duration, function() return session ~= nil end)
end

-- the key of Config.Weather that is active right now, or nil
local function currentWeather()
    local hash = GetPrevWeatherTypeHashName() & 0xFFFFFFFF
    for name in pairs(Config.Weather) do
        if joaat(name) & 0xFFFFFFFF == hash then return name end
    end
end

-- cast meter position from 0 to 1: fills, empties and fills again while the button is held
local function chargePower(startedAt)
    local cycle = (GetGameTimer() - startedAt) / CHARGE_MS % 2
    return cycle <= 1 and cycle or 2 - cycle
end

-- height of open water at a point, or nil when it is land or something is in the way
local function waterHeightAt(x, y, fromZ)
    local found, height = GetWaterHeightNoWaves(x, y, fromZ)
    if not found then return nil end
    local top = math.max(fromZ, height) + 1.0
    -- 1 + 16 = map and objects: a pier, deck or rock above the water line blocks the cast
    local probe = StartExpensiveSynchronousShapeTestLosProbe(x, y, top, x, y, height + 0.1, 17, PlayerPedId(), 4)
    local _, blocked = GetShapeTestResult(probe)
    if blocked == 1 or blocked == true then return nil end
    return height
end

local function rodTip()
    return GetOffsetFromEntityInWorldCoords(session.rod, 0.0, 0.0, 2.49)
end

local function throwBobber(power)
    local ped = PlayerPedId()
    local distance = 6.0 + (session.maxCast - 6.0) * power
    local target = GetOffsetFromEntityInWorldCoords(ped, 0.0, distance, 0.0)
    local height = waterHeightAt(target.x, target.y, target.z)
    if not height then
        sendUi('ready')
        session.phase = 'ready'
        return friskkydev_lib.Notify('Your line has to land on open water', 'error', 3000)
    end
    playRodAnimation(CAST_DICT, CAST_ANIM, 48, 1000)
    if not session then return end
    session.nextPoseCheck = GetGameTimer() + 900 -- let the cast swing finish first
    session.phase, session.flightStart = 'flying', GetGameTimer()
    session.origin, session.target = rodTip(), vector3(target.x, target.y, height)
    session.phaseEndsAt = GetGameTimer() + 45000 -- gives up if the server never answers
    sendUi('waiting', { distance = distance })
    TriggerServerEvent('FD_Fishing:server:cast', { x = target.x, y = target.y, hour = GetClockHours(), weather = currentWeather() })
end

-- the water surface right now, waves included, so the bobber is not buried by them
local function surfaceAt(x, y, calmHeight)
    local found, height = GetWaterHeight(x, y, calmHeight + 5.0)
    return found and height or calmHeight
end

-- where the bobber is this frame
local function bobberPosition()
    local now = GetGameTimer()
    if session.phase == 'flying' then
        local progress = (now - session.flightStart) / FLIGHT_MS
        if progress >= 1.0 then
            session.phase = session.bitten and 'biting' or 'waiting'
            progress = 1.0
        end
        local position = session.origin + (session.target - session.origin) * progress
        return vector3(position.x, position.y, position.z + math.sin(progress * math.pi) * 5.0)
    end
    local target = session.target
    if session.phase == 'fighting' then
        -- pulled towards the player as line comes in, with the fish thrashing it about
        local player = GetEntityCoords(PlayerPedId())
        local flatPlayer = vector3(player.x, player.y, target.z)
        local position = flatPlayer + (target - flatPlayer) * (session.lineLeft or 1.0)
        local x, y = position.x + math.sin(now / 170) * 0.5, position.y + math.cos(now / 230) * 0.5
        return vector3(x, y, surfaceAt(x, y, target.z) - 0.1)
    end
    local dip = session.phase == 'biting' and math.abs(math.sin(now / 90)) * 0.35 or 0.0
    return vector3(target.x, target.y, surfaceAt(target.x, target.y, target.z) + math.sin(now / 600) * 0.04 - dip)
end

local function drawLine()
    local tip, bobber = rodTip(), bobberPosition()
    -- slack line hangs in a curve, a fight pulls it straight
    local sag = session.phase == 'fighting' and 0.0 or #(tip - bobber) * 0.06
    local previous = tip
    for step = 1, 10 do
        local progress = step / 10
        local point = tip + (bobber - tip) * progress
        point = vector3(point.x, point.y, point.z - math.sin(progress * math.pi) * sag)
        DrawLine(previous.x, previous.y, previous.z, point.x, point.y, point.z, 235, 240, 242, 190)
        previous = point
    end
    DrawMarker(28, bobber.x, bobber.y, bobber.z + 0.05, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.09, 0.09, 0.09, 226, 61, 40, 255, false, false, 2, false, nil, nil, false)
    DrawMarker(28, bobber.x, bobber.y, bobber.z - 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.085, 0.085, 0.085, 245, 245, 240, 255, false, false, 2, false, nil, nil, false)
end

-- ---------- session ----------

local function stopFishing(tellServer)
    if not session then return end
    local rod = session.rod
    session = nil
    if DoesEntityExist(rod) then DeleteEntity(rod) end
    ClearPedTasks(PlayerPedId())
    sendUi('hideHud')
    if tellServer then TriggerServerEvent('FD_Fishing:server:stop') end
end

local function backToReady(tellServer)
    session.phase, session.bitten = 'ready', nil
    sendUi('ready')
    if tellServer then TriggerServerEvent('FD_Fishing:server:lost') end
end

local function mustStop(ped)
    return IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedInAnyVehicle(ped, true) or IsPedSwimming(ped)
        or not DoesEntityExist(session.rod)
end

local function pressed(check)
    return check(0, CONTROL_ACTION) or check(0, CONTROL_ACTION_MOUSE)
end

-- one frame of the session: input, then drawing
local function sessionFrame()
    for _, control in ipairs(BLOCKED_CONTROLS) do DisableControlAction(0, control, true) end
    local now, phase = GetGameTimer(), session.phase
    local justPressed = not screenOpen and pressed(IsDisabledControlJustPressed)

    if phase == 'ready' and justPressed then
        session.phase, session.chargeStart = 'charging', now
        sendUi('charge', { duration = CHARGE_MS, maxCast = session.maxCast })
    elseif phase == 'charging' and not pressed(IsDisabledControlPressed) then
        throwBobber(chargePower(session.chargeStart))
    elseif phase == 'biting' then
        if justPressed then
            session.phase, session.lineLeft = 'fighting', 1.0
            session.reeling = nil
            TriggerServerEvent('FD_Fishing:server:hooked')
            sendUi('fight', session.fight)
        elseif now > session.phaseEndsAt then
            friskkydev_lib.Notify('It took the bait and got away', 'error', 3000)
            backToReady(true)
        end
    elseif phase == 'fighting' then
        local reeling = pressed(IsDisabledControlPressed) and not screenOpen
        if reeling ~= session.reeling then
            session.reeling = reeling
            sendUi('reel', { reeling = reeling })
        end
    elseif phase == 'waiting' and now > session.phaseEndsAt then
        backToReady(true)
    end

    if not session then return end
    -- the cast swing (or another script) replaces the holding pose, so put it back
    if now > (session.nextPoseCheck or 0) then
        session.nextPoseCheck = now + 500
        if not IsEntityPlayingAnim(PlayerPedId(), IDLE_DICT, IDLE_ANIM, 3) then
            playRodAnimation(IDLE_DICT, IDLE_ANIM, 49)
            if not session then return end
        end
    end

    phase = session.phase
    if phase ~= 'ready' and phase ~= 'charging' then drawLine() end
end

RegisterNetEvent('FD_Fishing:client:start', function(data)
    if session then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, true) or IsPedSwimming(ped) or friskkydev_lib.isDead() then
        TriggerServerEvent('FD_Fishing:server:stop')
        return friskkydev_lib.Notify('Stand on solid ground or a deck to fish', 'error', 4000)
    end
    local model = friskkydev_lib.requestModel(ROD_MODEL)
    if not model or session then return TriggerServerEvent('FD_Fishing:server:stop') end
    local coords = GetEntityCoords(ped)
    local rod = CreateObject(model, coords.x, coords.y, coords.z, true, true, false)
    SetModelAsNoLongerNeeded(model)
    AttachEntityToEntity(rod, ped, GetPedBoneIndex(ped, ROD_BONE), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
    session = { phase = 'ready', maxCast = data.maxCast, rod = rod }
    playRodAnimation(IDLE_DICT, IDLE_ANIM, 49)
    if not session then return end
    sendUi('ready')

    -- runs only while the rod is out
    CreateThread(function()
        local current = session
        while session == current do
            if mustStop(PlayerPedId()) or (not screenOpen and IsDisabledControlJustPressed(0, CONTROL_STOP)) then
                stopFishing(true)
                break
            end
            sessionFrame()
            Wait(0)
        end
    end)
end)

RegisterNetEvent('FD_Fishing:client:stop', function() stopFishing(false) end)

RegisterNetEvent('FD_Fishing:client:castAccepted', function(data)
    if session then sendUi('castInfo', data) end
end)

RegisterNetEvent('FD_Fishing:client:castRejected', function()
    if session then backToReady(false) end
end)

RegisterNetEvent('FD_Fishing:client:bite', function(fight)
    if not session or (session.phase ~= 'waiting' and session.phase ~= 'flying') then return end
    session.fight = fight
    session.phaseEndsAt = GetGameTimer() + math.floor(fight.window * 1000)
    if session.phase == 'waiting' then session.phase = 'biting' else session.bitten = true end
    PlaySoundFrontend(-1, 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
    sendUi('bite', { window = fight.window })
end)

RegisterNetEvent('FD_Fishing:client:caught', function(caught)
    sendUi('caught', caught)
end)

-- the fight runs in the UI (html/fight.js) and reports back here
RegisterNUICallback('fightProgress', function(data, respond)
    if session and session.phase == 'fighting' then session.lineLeft = tonumber(data.lineLeft) or session.lineLeft end
    respond({})
end)

RegisterNUICallback('fightEnd', function(data, respond)
    respond({})
    if not session or session.phase ~= 'fighting' then return end
    if data.result == 'landed' then
        TriggerServerEvent('FD_Fishing:server:landed')
        backToReady(false)
    else
        friskkydev_lib.Notify(data.result == 'snapped' and 'The line snapped' or 'The hook came loose', 'error', 3500)
        backToReady(true)
    end
end)

-- ---------- screens ----------

local function openScreen(action, data)
    screenOpen = true
    SetNuiFocus(true, true)
    sendUi(action, data)
end

RegisterNetEvent('FD_Fishing:client:openSonar', function(data)
    data.conditions = Conditions.at(GetClockHours(), currentWeather())
    openScreen('openSonar', data)
end)
RegisterNetEvent('FD_Fishing:client:openTrader', function(data) openScreen('openTrader', data) end)
RegisterNetEvent('FD_Fishing:client:updateTrader', function(data)
    if screenOpen then sendUi('updateTrader', data) end
end)

RegisterNetEvent('FD_Fishing:client:openAdmin', function(data) openScreen('openAdmin', data) end)
RegisterNetEvent('FD_Fishing:client:adminPlayer', function(data)
    if screenOpen then sendUi('adminPlayer', data) end
end)

local function removeGrill()
    if not grillProp then return end
    if DoesEntityExist(grillProp) then DeleteEntity(grillProp) end
    grillProp = nil
    ClearPedTasks(PlayerPedId())
end

RegisterNUICallback('close', function(_, respond)
    screenOpen = false
    SetNuiFocus(false, false)
    if grillProp then
        removeGrill()
        TriggerServerEvent('FD_Fishing:server:closeGrill')
    end
    respond({})
end)

RegisterNUICallback('waypoint', function(data, respond)
    SetNewWaypoint(data.x + 0.0, data.y + 0.0)
    friskkydev_lib.Notify('Hotspot marked on your map', 'success', 3000)
    respond({})
end)

for _, action in ipairs({ 'buy', 'sell', 'rentBoat', 'boardBoat', 'returnBoat', 'upgrade', 'deliver', 'cook', 'adminLoad', 'adminSave', 'adminHotspot', 'adminTournament' }) do
    RegisterNUICallback(action, function(data, respond)
        TriggerServerEvent('FD_Fishing:server:' .. action, data)
        respond({})
    end)
end

-- ---------- cooking ----------

-- also sent again after every batch, to refresh the list
RegisterNetEvent('FD_Fishing:client:openGrill', function(data)
    if grillProp then return sendUi('openGrill', data) end
    local model = friskkydev_lib.requestModel('prop_bbq_4')
    local ped = PlayerPedId()
    if not model or IsPedInAnyVehicle(ped, true) or IsPedSwimming(ped) then
        TriggerServerEvent('FD_Fishing:server:closeGrill')
        return friskkydev_lib.Notify('Stand on solid ground to use the grill', 'error', 4000)
    end
    local spot = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.85, 0.0)
    grillProp = CreateObject(model, spot.x, spot.y, spot.z, true, true, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityHeading(grillProp, GetEntityHeading(ped))
    PlaceObjectOnGroundProperly(grillProp)
    FreezeEntityPosition(grillProp, true)
    openScreen('openGrill', data)
    playAnimation('amb@prop_human_bbq@male@idle_a', 'idle_b', 49, -1, function() return grillProp ~= nil end)
end)

RegisterNetEvent('FD_Fishing:client:cooking', function(data) sendUi('cooking', data) end)

RegisterNetEvent('FD_Fishing:client:eat', function()
    if not session then playAnimation('mp_player_inteat@burger', 'mp_player_int_eat_burger', 49, 3000) end
end)

-- ---------- nets ----------

local function clearNets()
    for _, net in pairs(netProps) do
        if DoesEntityExist(net.prop) then DeleteEntity(net.prop) end
        RemoveBlip(net.blip)
    end
    netProps = {}
end

-- shortcut: buoys only exist for their owner, sync them through the server if nets should be stealable
RegisterNetEvent('FD_Fishing:client:nets', function(nets)
    netsReceived = true
    local model = friskkydev_lib.requestModel('prop_dock_bouy_5')
    clearNets()
    if not model then return end
    for _, net in ipairs(nets) do
        local prop = CreateObjectNoOffset(model, net.x, net.y, net.z, false, false, false)
        SetEntityAsMissionEntity(prop, true, true)
        FreezeEntityPosition(prop, true)
        friskkydev_lib.addLocalEntity(prop, 'fd_fishing_net_' .. net.id, 'Pull up the net', 'fas fa-fish', 8.0, nil, function()
            TriggerServerEvent('FD_Fishing:server:collectNet', { id = net.id })
        end)
        local blip = AddBlipForCoord(net.x, net.y, net.z)
        SetBlipSprite(blip, 68)
        SetBlipColour(blip, 5)
        SetBlipScale(blip, 0.6)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Your fishing net')
        EndTextCommandSetBlipName(blip)
        netProps[net.id] = { prop = prop, blip = blip }
    end
    SetModelAsNoLongerNeeded(model)
end)

RegisterNetEvent('FD_Fishing:client:placeNet', function()
    local spot = GetOffsetFromEntityInWorldCoords(PlayerPedId(), 0.0, 5.0, 0.0)
    local height = waterHeightAt(spot.x, spot.y, spot.z)
    if not height then return friskkydev_lib.Notify('Face open water to place the net', 'error', 4000) end
    TriggerServerEvent('FD_Fishing:server:placeNet', { x = spot.x, y = spot.y, z = height })
end)

-- asks until a character is loaded, then stops
CreateThread(function()
    while not netsReceived do
        TriggerServerEvent('FD_Fishing:server:nets')
        Wait(5000)
    end
end)

-- ---------- boats ----------

-- a boat that was just rented can take a moment to appear. nil when it does not
local function waitForBoat(netId)
    local giveUpAt = GetGameTimer() + 3000
    while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() < giveUpAt do Wait(50) end
    return NetworkDoesEntityExistWithNetworkId(netId) and NetworkGetEntityFromNetworkId(netId) or nil
end

-- only the client that controls a boat can change it
local function takeControl(boat)
    local giveUpAt = GetGameTimer() + 1500
    while not NetworkHasControlOfEntity(boat) and GetGameTimer() < giveUpAt do
        NetworkRequestControlOfEntity(boat)
        Wait(50)
    end
    return NetworkHasControlOfEntity(boat)
end

-- The server's plate arrives later than the boat. Key scripts go by the plate and lock the engine
-- when it does not match yet, so it is set here as well. nil when the boat is not there
local function rentedBoat(rental)
    local boat = waitForBoat(rental.netId)
    if boat and takeControl(boat) then SetVehicleNumberPlateText(boat, rental.plate) end
    return boat
end

RegisterNetEvent('FD_Fishing:client:fillBoat', function(rental)
    local boat = rentedBoat(rental)
    if not boat then return end
    if GetResourceState(Config.FuelResource) == 'started' then
        exports[Config.FuelResource]:SetFuel(boat, 100.0)
    else
        SetVehicleFuelLevel(boat, 100.0)
        Entity(boat).state:set('fuel', 100.0, true) -- ox_fuel reads this
    end
end)

RegisterNetEvent('FD_Fishing:client:boardBoat', function(rental)
    local boat = rentedBoat(rental)
    if not boat then return friskkydev_lib.Notify('The boat is not ready yet. Try again', 'error', 4000) end
    SetPedIntoVehicle(PlayerPedId(), boat, -1)
    SetVehicleEngineOn(boat, true, true, false) -- false: the engine may start by itself again
end)

-- ---------- anchor ----------

-- the boat the player sits in, or the closest one within 8 metres
local function nearbyBoat()
    local ped = PlayerPedId()
    local seat = GetVehiclePedIsIn(ped, false)
    if seat ~= 0 then return IsThisModelABoat(GetEntityModel(seat)) and seat or nil end
    local position, closest, closestDistance = GetEntityCoords(ped), nil, 8.0
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local distance = #(GetEntityCoords(vehicle) - position)
        if distance < closestDistance and IsThisModelABoat(GetEntityModel(vehicle)) then closest, closestDistance = vehicle, distance end
    end
    return closest
end

RegisterNetEvent('FD_Fishing:client:anchor', function()
    local boat = nearbyBoat()
    if not boat then return friskkydev_lib.Notify('Use the anchor on a boat', 'error', 4000) end
    if not takeControl(boat) then return friskkydev_lib.Notify('Someone else is steering this boat', 'error', 4000) end

    if IsBoatAnchored(boat) then
        SetBoatAnchor(boat, false)
        SetBoatRemainsAnchoredWhilePlayerIsDriver(boat, false)
        return friskkydev_lib.Notify('Anchor raised', 'success', 3000)
    end
    if GetEntitySpeed(boat) > 3.0 then return friskkydev_lib.Notify('Slow down before you drop the anchor', 'error', 4000) end
    if not CanAnchorBoatHere(boat) then return friskkydev_lib.Notify('You cannot anchor here', 'error', 4000) end
    SetBoatRemainsAnchoredWhilePlayerIsDriver(boat, true)
    SetBoatAnchor(boat, true)
    friskkydev_lib.Notify('Anchor dropped. Use it again to raise it', 'success', 4000)
end)

-- ---------- poaching ----------

-- Police blip for a poaching report (sent by sendPoachingAlert in server/main.lua)
RegisterNetEvent('FD_Fishing:client:poachingAlert', function(coords, seconds)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 410)
    SetBlipColour(blip, 1)
    SetBlipFlashes(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Poaching report')
    EndTextCommandSetBlipName(blip)
    SetTimeout((tonumber(seconds) or 60) * 1000, function() RemoveBlip(blip) end)
end)

-- ---------- traders ----------

CreateThread(function()
    for id, trader in pairs(Config.Traders) do
        if trader.enabled then
            local coords = trader.ped.coords
            local model = friskkydev_lib.requestModel(trader.ped.model)
            if model then
                local ped = CreatePed(4, model, coords.x, coords.y, coords.z - 1.0, coords.w, false, true)
                SetModelAsNoLongerNeeded(model)
                SetEntityAsMissionEntity(ped, true, true)
                FreezeEntityPosition(ped, true)
                SetEntityInvincible(ped, true)
                SetBlockingOfNonTemporaryEvents(ped, true)
                if trader.ped.scenario then TaskStartScenarioInPlace(ped, trader.ped.scenario, 0, true) end
                traderPeds[#traderPeds + 1] = ped
                friskkydev_lib.addLocalEntity(ped, 'fd_fishing_' .. id, trader.ped.talk,
                    'fas fa-fish', 2.5, nil, function() TriggerServerEvent('FD_Fishing:server:openTrader', { trader = id }) end)
            end
            if trader.blip then
                local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
                SetBlipSprite(blip, trader.blip.sprite)
                SetBlipColour(blip, trader.blip.color)
                SetBlipScale(blip, trader.blip.scale + 0.0)
                SetBlipAsShortRange(blip, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(trader.blip.label or trader.label)
                EndTextCommandSetBlipName(blip)
                traderBlips[#traderBlips + 1] = blip
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    stopFishing(false)
    if screenOpen then SetNuiFocus(false, false) end
    removeGrill()
    clearNets()
    for _, ped in ipairs(traderPeds) do DeleteEntity(ped) end
    for _, blip in ipairs(traderBlips) do RemoveBlip(blip) end
end)
