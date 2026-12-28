-- Core server logic. The server picks every catch; clients only report how the cast and fight went.
local friskkydev_lib = exports['FD-bridge']:import()
local IS_ESX = GetResourceState('es_extended') ~= 'missing'

local sessions = {}   -- source -> { rod, phase, ... } while the player is holding a rod
local profiles = {}   -- source -> cached database profile
local activeBait = {} -- source -> bait item the player put on the hook
local rentals = {}    -- source -> { entity, plate, deposit }
local market = {}     -- fish item -> { factor, updatedAt }, saved in the database
local grilling = {}   -- source -> where the player's grill stands
local foodBuff = {}   -- source -> { luck, label, expiresAt }. shortcut: lost on relog, save it if meals get expensive
local tournament      -- { endsAt, entries = { [source] = { name, label, weight, score } } } while one is running
local nextTournamentAt
local hotspot, hotspotEndsAt
local demandItem

local fishByItem, traderById = {}, {}
for _, fish in ipairs(Config.Fish) do fishByItem[fish.item] = fish end

-- ---------- change these to fit your server ----------

local function sendEmbed(title, description, color)
    -- skips the empty / placeholder value so nothing is posted until a real webhook is set
    if type(Config.DiscordWebhook) ~= 'string' or not Config.DiscordWebhook:find('^https://') then return end
    PerformHttpRequest(Config.DiscordWebhook, function() end, 'POST', json.encode({
        embeds = { { title = title, description = description, color = color, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') } },
    }), { ['Content-Type'] = 'application/json' })
end

-- Name shown on the leaderboard and records: the character's name, or the player's name without one.
local function getDisplayName(source)
    local player = friskkydev_lib.GetPlayerData(source)
    local charinfo = player and player.charinfo
    if charinfo and charinfo.firstname then return ('%s %s'):format(charinfo.firstname, charinfo.lastname or '') end
    if player and player.getName then return player.getName() end
    return GetPlayerName(source) or 'Unknown'
end

-- Return false to stop a player from fishing (jobs, licences, prison, etc.).
local function canFish(source)
    return true
end

-- Pays for protected species. Default: one qb-core 'markedbills' item worth the amount.
-- ox_inventory: friskkydev_lib.AddItem(source, 'black_money', amount)
-- ESX: friskkydev_lib.AddMoney(source, 'black_money', amount) and return true
-- Must return false when the player could not be paid, so the fish are given back.
local function giveBlackMoney(source, amount)
    return friskkydev_lib.AddItem(source, 'markedbills', 1, { worth = amount })
end

-- true for on-duty police (Config.Poaching.policeJobs)
local function isPolice(source)
    local player = friskkydev_lib.GetPlayerData(source)
    local job = player and player.job
    if not job then return false end
    for _, name in ipairs(Config.Poaching.policeJobs) do
        if job.name == name then return job.onduty ~= false end -- ESX has no duty flag: counts as on duty
    end
    return false
end

-- Sent when landing a protected species tips off the police. Swap in your dispatch script here.
local function sendPoachingAlert(coords, fishLabel)
    for _, playerId in ipairs(GetPlayers()) do
        playerId = tonumber(playerId)
        if isPolice(playerId) then
            friskkydev_lib.Notify(playerId, ('Poaching reported: %s'):format(fishLabel), 'error', 10000)
            TriggerClientEvent('FD_Fishing:client:poachingAlert', playerId, coords, Config.Poaching.blipSeconds)
        end
    end
end

-- entity = the boat on the server. Hook your own key script here (FD-bridge already gave the keys).
local function onBoatRented(source, entity, plate)

end

-- Called after a player eats a meal from the grill. meal = a row of Config.Meals.
-- Default: qb-core and Qbox hunger, plus the qb-hud update. ESX: TriggerClientEvent('esx_status:add', source, 'hunger', meal.hunger * 10000)
local function onMealEaten(source, meal)
    local hunger = friskkydev_lib.GetMetaData(source, 'hunger')
    if type(hunger) ~= 'number' then return end
    hunger = math.min(100, hunger + meal.hunger)
    friskkydev_lib.SetMetadata(source, 'hunger', hunger)
    TriggerClientEvent('hud:client:UpdateNeeds', source, hunger, friskkydev_lib.GetMetaData(source, 'thirst') or 100)
end

-- Called for every fish. isRecord = it beat an existing server record.
local function onFishCaught(source, fish, weight, isRecord)
    if isRecord then
        sendEmbed('New fishing record', ('%s landed a %s of %.2f kg'):format(getDisplayName(source), fish.label, weight / 1000), 15909680)
    end
end

-- Called when a client sends a request a normal player cannot. It is already printed to the console.
local function onSuspiciousActivity(source, reason)
    sendEmbed('Suspicious fishing request', ('%s (ID %s): %s'):format(GetPlayerName(source) or '?', source, reason), 14169131)
end

-- ---------- config lookups ----------

-- a rod, bait or the sonar as something a trader can sell
local function shopEntry(item)
    if item == Config.SonarItem then return { label = 'Handheld sonar', price = Config.SonarPrice, level = 1 }, 'sonar' end
    if Config.Rods[item] then return Config.Rods[item], 'rod' end
    if Config.Gear[item] then return Config.Gear[item], 'gear' end
    return Config.Baits[item], 'bait'
end

local function findBoat(model)
    for _, boat in ipairs(Config.Boats) do
        if boat.model == model then return boat end
    end
end

local function contains(list, value)
    for _, entry in ipairs(list or {}) do
        if entry == value then return true end
    end
    return false
end

for id, trader in pairs(Config.Traders) do
    -- parts left out of the config become empty tables
    trader.id, trader.shop, trader.fish, trader.boats = id, trader.shop or {}, trader.fish or {}, trader.boats or {}
    if trader.enabled then traderById[id] = trader end
    for _, item in ipairs(trader.shop.items or {}) do
        if not shopEntry(item) then print(('^3[FD_Fishing] config: trader %s sells unknown item %s^7'):format(trader.id, item)) end
    end
    for _, model in ipairs(trader.boats.models or {}) do
        if not findBoat(model) then print(('^3[FD_Fishing] config: trader %s rents unknown boat %s^7'):format(trader.id, model)) end
    end
end

local function debugPrint(message, ...)
    if Config.Debug then print(('^5[FD_Fishing]^7 ' .. message):format(...)) end
end

local function notify(source, message, kind)
    friskkydev_lib.Notify(source, message, kind or 'primary', 5000)
end

-- logged every time (not only in debug): a normal client never sends these requests
local function flagPlayer(source, reason)
    print(('^1[FD_Fishing] suspicious request from %s (%d): %s^7'):format(GetPlayerName(source) or '?', source, reason))
    onSuspiciousActivity(source, reason)
end

-- every net event from clients goes through here: a cooldown per event and a lock per player
local lastRequest, busy = {}, {}
local function secureEvent(name, cooldownMs, handler)
    RegisterNetEvent('FD_Fishing:server:' .. name, function(data)
        local source = source
        if type(source) ~= 'number' or source <= 0 then return end
        local now = GetGameTimer()
        local times = lastRequest[source] or {}
        lastRequest[source] = times
        if busy[source] or now - (times[name] or -cooldownMs) < cooldownMs then
            return debugPrint('%d %s ignored: too fast', source, name)
        end
        times[name] = now
        busy[source] = true
        local ok, err = pcall(handler, source, type(data) == 'table' and data or {})
        busy[source] = nil
        if not ok then print(('^1[FD_Fishing] %s failed: %s^7'):format(name, err)) end
    end)
end

-- ---------- inventory and profile ----------

local function hasItem(source, item)
    local count = friskkydev_lib.HasItem(source, item, 1) -- ox returns a count, the others a boolean
    return count == true or (type(count) == 'number' and count > 0)
end

local function giveItem(source, item, amount)
    local result = friskkydev_lib.AddItem(source, item, amount)
    if result == nil then return IS_ESX end -- ESX returns nothing
    return result ~= false
end

local function takeItem(source, item, amount)
    if not hasItem(source, item) then return false end
    local result = friskkydev_lib.RemoveItem(source, item, amount)
    if result == nil then return IS_ESX end
    return result ~= false
end

-- takes an amount that may be spread over several stacks: all of it or nothing
local function takeAmount(source, item, amount)
    local stacks = {}
    for _, entry in ipairs(friskkydev_lib.GetInventoryItems(source) or {}) do
        if entry.name == item then stacks[#stacks + 1] = entry end
    end
    table.sort(stacks, function(first, second) return (first.slot or 0) < (second.slot or 0) end)
    local left = amount
    for _, entry in ipairs(stacks) do
        local part = math.min(left, entry.amount)
        if part > 0 and takeItem(source, item, part) then left = left - part end
    end
    if left == 0 then return true end
    if left < amount then giveItem(source, item, amount - left) end
    return false
end

local function getProfile(source)
    local citizenid = friskkydev_lib.GetIdentifierCID(source)
    if not citizenid then return nil end
    local profile = profiles[source]
    if not profile or profile.citizenid ~= citizenid then -- first use, or the player switched character
        profile = Database.GetProfile(citizenid, getDisplayName(source))
        local upgrades = Database.GetUpgrades(citizenid)
        profile.reel, profile.line = upgrades.reel, upgrades.line
        profile.nets = Database.GetNets(citizenid)
        profiles[source] = profile
        activeBait[source], foodBuff[source] = nil, nil
        TriggerClientEvent('FD_Fishing:client:nets', source, profile.nets)
    end
    return profile
end

local function addExperience(source, profile, experience, catches)
    local before = Logic.levelFor(profile.xp)
    profile.xp, profile.catches = profile.xp + experience, profile.catches + catches
    Database.AddExperience(profile.citizenid, experience, catches)
    local level = Logic.levelFor(profile.xp)
    if level > before then notify(source, ('Fishing level %d reached'):format(level), 'success') end
end

-- ---------- fishing ----------

local function endSession(source)
    sessions[source] = nil
    TriggerClientEvent('FD_Fishing:client:stop', source)
end

local function useRod(source, rodItem)
    if sessions[source] then return endSession(source) end -- using the rod again puts it away
    local rod = Config.Rods[rodItem]
    local profile = getProfile(source)
    if not profile or not canFish(source) then return end
    if Logic.levelFor(profile.xp) < rod.level then
        return notify(source, ('You need fishing level %d for the %s'):format(rod.level, rod.label), 'error')
    end
    sessions[source] = {
        rodItem = rodItem, rod = rod, phase = 'ready',
        reelSpeed = Config.Fight.reelSpeed * Logic.upgradeBonus('reel', profile.reel),
        power = rod.power * Logic.upgradeBonus('line', profile.line),
    }
    TriggerClientEvent('FD_Fishing:client:start', source, { maxCast = rod.maxCast })
end

-- the bait the player chose, else the best legal bait they carry
local function pickBait(source, level)
    local chosen = activeBait[source]
    if chosen and hasItem(source, chosen) then return chosen, Config.Baits[chosen] end
    local bestItem, best
    for item, bait in pairs(Config.Baits) do
        if not bait.illegal and bait.level <= level and (not best or bait.order > best.order) and hasItem(source, item) then
            bestItem, best = item, bait
        end
    end
    return bestItem, best
end

local function foodLuck(source)
    local buff = foodBuff[source]
    return buff and buff.expiresAt > os.time() and buff.luck or 1.0
end

local function rejectCast(source, message)
    notify(source, message, 'error')
    TriggerClientEvent('FD_Fishing:client:castRejected', source)
end

secureEvent('cast', 700, function(source, data)
    local session = sessions[source]
    if not session then return TriggerClientEvent('FD_Fishing:client:stop', source) end
    local x, y, hour = tonumber(data.x), tonumber(data.y), math.floor(tonumber(data.hour) or 12)
    -- x ~= x catches NaN
    if not x or not y or x ~= x or y ~= y then return flagPlayer(source, 'cast without coordinates') end
    local position = friskkydev_lib.getPlayerCoords(source)
    local distance = math.sqrt((x - position.x) ^ 2 + (y - position.y) ^ 2)
    if distance > session.rod.maxCast + 10.0 then
        TriggerClientEvent('FD_Fishing:client:castRejected', source)
        return flagPlayer(source, ('cast %.0f m with a %.0f m rod'):format(distance, session.rod.maxCast))
    end
    if not hasItem(source, session.rodItem) then return endSession(source) end

    local profile = getProfile(source)
    if not profile then return endSession(source) end
    local level = Logic.levelFor(profile.xp)
    local zone = Logic.zoneAt(x, y)
    if level < Config.Zones[zone].level then
        return rejectCast(source, ('%s needs fishing level %d'):format(Config.Zones[zone].label, Config.Zones[zone].level))
    end
    local baitItem, bait = pickBait(source, level)
    if not baitItem then return rejectCast(source, 'You have no bait. Buy some from a dock trader') end
    if not takeItem(source, baitItem, 1) then return rejectCast(source, 'You have no bait left') end

    local inHotspot = Logic.inHotspot(x, y, hotspot)
    -- shortcut: hour and weather come from the client, ask your weather script here if players fake them
    local conditions = Conditions.at(hour, data.weather)
    local extraLuck = (inHotspot and Config.Hotspot.luck or 1.0) * conditions.luck * foodLuck(source)
    local caught = Logic.rollCatch(zone, bait, hour, extraLuck, math.random, conditions.storm)
    session.phase, session.caught, session.position = 'waiting', caught, vector3(x, y, position.z)
    session.distance = math.max(8.0, distance)
    local castId = (session.castId or 0) + 1
    session.castId = castId

    local wait = Config.BiteTime.min + math.random() * (Config.BiteTime.max - Config.BiteTime.min)
    wait = wait / bait.speed / conditions.speed / (inHotspot and Config.Hotspot.speed or 1.0)
    TriggerClientEvent('FD_Fishing:client:castAccepted', source, { bait = bait.label, hotspot = inHotspot, zone = Config.Zones[zone].label })
    debugPrint('%d cast in %s (%s): %s in %.1f s', source, zone, bait.label, caught.label, wait)

    SetTimeout(math.floor(wait * 1000), function()
        if sessions[source] ~= session or session.castId ~= castId or session.phase ~= 'waiting' then return end
        session.phase, session.bitAt = 'biting', GetGameTimer()
        TriggerClientEvent('FD_Fishing:client:bite', source, {
            window = Config.HookWindow,
            distance = session.distance,
            strength = caught.strength / session.power,
            behaviour = caught.behaviour,
            reelSpeed = session.reelSpeed,
            slackSeconds = Config.Fight.slackSeconds,
        })
    end)
end)

secureEvent('hooked', 200, function(source)
    local session = sessions[source]
    if not session or session.phase ~= 'biting' then return end
    if GetGameTimer() - session.bitAt > (Config.HookWindow + 2.5) * 1000 then -- 2.5 s of slack for ping
        session.phase = 'ready'
        return
    end
    session.phase, session.hookedAt = 'fighting', GetGameTimer()
end)

secureEvent('lost', 200, function(source)
    local session = sessions[source]
    if session and session.phase ~= 'ready' then session.phase, session.caught = 'ready', nil end
end)

-- scored by how big the fish is for its species
local function enterTournament(source, profile, caught)
    if not tournament or caught.fish.illegal then return end
    local score = caught.weight / caught.fish.maxWeight
    local entry = tournament.entries[source]
    if entry and entry.score >= score then return end
    tournament.entries[source] = { name = profile.name, label = caught.label, weight = caught.weight, score = score }
    notify(source, ('Tournament score: %.1f%%'):format(score * 100), 'success')
end

secureEvent('landed', 200, function(source)
    local session = sessions[source]
    if not session or session.phase ~= 'fighting' then return end
    local caught = session.caught
    local seconds = (GetGameTimer() - session.hookedAt) / 1000
    session.phase, session.caught = 'ready', nil
    if seconds < session.distance / session.reelSpeed * 0.8 then
        return flagPlayer(source, ('landed a %s in %.1f s'):format(caught.label, seconds))
    end
    local profile = getProfile(source)
    if not profile then return endSession(source) end

    local stored = giveItem(source, caught.item, 1)
    if not stored then notify(source, 'You cannot carry this, so it went back in the water', 'error') end

    local experience = Logic.experienceFor(caught)
    local isRecord = false
    if caught.kind == 'fish' then
        local record = Database.GetRecordWeight(caught.item)
        isRecord = record ~= nil and caught.weight > record
        Database.AddCatch(profile.citizenid, caught.item, caught.weight)
        onFishCaught(source, caught.fish, caught.weight, isRecord)
        enterTournament(source, profile, caught)
        if isRecord and Config.AnnounceRecords then
            notify(-1, ('%s set a server record: %s, %.2f kg'):format(profile.name, caught.label, caught.weight / 1000), 'success')
        end
        if caught.fish.illegal and math.random() * 100 < Config.Poaching.alertChance then
            sendPoachingAlert(session.position, caught.label)
        end
    end
    addExperience(source, profile, experience, caught.kind == 'fish' and 1 or 0)
    TriggerClientEvent('FD_Fishing:client:caught', source, {
        item = caught.item, label = caught.label, weight = caught.weight, experience = experience, trophy = caught.trophy,
        rarity = caught.fish and Config.Rarities[caught.fish.rarity].label, rarityKey = caught.fish and caught.fish.rarity,
        record = isRecord, stored = stored, illegal = caught.fish and caught.fish.illegal,
    })
end)

secureEvent('stop', 200, function(source)
    sessions[source] = nil
end)

-- ---------- market ----------

local function shopPrice(trader, entry)
    return math.max(1, math.floor(entry.price * (trader.shop.priceMultiplier or 1.0) + 0.5))
end

local function junkPrice(trader)
    return math.max(1, math.floor(Config.JunkPrice * (trader.fish.priceMultiplier or 1.0) + 0.5))
end

local function marketPrice(fish, trader)
    local factor = Logic.marketFactor(market[fish.item], os.time())
    local inDemand = fish.item == demandItem
    -- everything that multiplies the price here, apart from the market itself
    local bonus = (inDemand and Config.Market.demandBonus or 1.0) * (trader and trader.fish.priceMultiplier or 1.0)
    return math.max(1, math.floor(fish.price * factor * bonus)), factor, bonus, inDemand
end

Database.OnReady(function()
    for _, row in ipairs(Database.GetMarket()) do
        market[row.fish] = market[row.fish] or { factor = row.factor, updatedAt = row.updated_at }
    end
    Database.DeleteOldContracts(tonumber(os.date('%Y%m%d')))
end)

-- ---------- tournaments ----------

local function standings()
    local list = {}
    for source, entry in pairs(tournament.entries) do
        list[#list + 1] = { source = source, name = entry.name, label = entry.label, weight = entry.weight, score = entry.score }
    end
    table.sort(list, function(first, second) return first.score > second.score end)
    return list
end

local function finishTournament(finished)
    if tournament ~= finished then return end
    local list = standings()
    tournament = nil
    if #list == 0 then return notify(-1, 'The fishing tournament ended without a catch') end
    for place, prize in ipairs(Config.Tournament.prizes) do
        local entry = list[place]
        if entry then
            friskkydev_lib.AddMoney(entry.source, 'cash', prize)
            notify(entry.source, ('You finished number %d and won $%d'):format(place, prize), 'success')
        end
    end
    notify(-1, ('%s won the fishing tournament with a %s of %.2f kg'):format(list[1].name, list[1].label, list[1].weight / 1000), 'success')
end

local function startTournament()
    if tournament then return false end
    local started = { endsAt = os.time() + Config.Tournament.minutes * 60, entries = {} }
    tournament = started
    notify(-1, ('A fishing tournament has started. You have %d minutes to land the biggest fish for its kind'):format(Config.Tournament.minutes), 'success')
    SetTimeout(Config.Tournament.minutes * 60000, function() finishTournament(started) end)
    return true
end

if Config.Tournament.enabled then
    CreateThread(function()
        while true do
            nextTournamentAt = os.time() + Config.Tournament.everyMinutes * 60
            Wait(Config.Tournament.everyMinutes * 60000)
            if #GetPlayers() >= Config.Tournament.minPlayers then startTournament() end
        end
    end)
end

-- true = restricted: console, or players with the ace command.fishtournament
RegisterCommand('fishtournament', function()
    print(startTournament() and '[FD_Fishing] tournament started' or '[FD_Fishing] a tournament is already running')
end, true)

-- ---------- hotspot ----------

-- Moves to a random other place. The last one is kept over restarts, so it never repeats.
local function moveHotspot()
    local count, previous = #Config.HotspotLocations, GetResourceKvpInt('hotspot')
    if count == 0 then return end
    local index
    if count > 1 and previous >= 1 and previous <= count then
        index = math.random(count - 1)
        if index >= previous then index = index + 1 end
    else
        index = math.random(count)
    end
    SetResourceKvpInt('hotspot', index)
    hotspot, hotspotEndsAt = Config.HotspotLocations[index], os.time() + Config.Hotspot.minutes * 60
    debugPrint('hotspot moved to %s', hotspot.label)
end

CreateThread(function()
    moveHotspot()
    while hotspot do
        Wait(math.max(1, hotspotEndsAt - os.time()) * 1000)
        if os.time() >= hotspotEndsAt then moveHotspot() end -- not yet when an admin moved it meanwhile
    end
end)

-- ---------- admin ----------

local ADMIN_ACE = 'command.fishingadmin'
local MAX_ADMIN_XP = 10000000

-- clients can send these events without the command, so every one checks the permission itself
local function adminEvent(name, handler)
    secureEvent(name, 300, function(source, data)
        if not IsPlayerAceAllowed(source, ADMIN_ACE) then return flagPlayer(source, name .. ' without admin permission') end
        handler(source, data)
    end)
end

local function sendAdminPlayer(source, target)
    local profile = target and GetPlayerName(target) and getProfile(target)
    if not profile then return notify(source, 'No player with that ID is online', 'error') end
    TriggerClientEvent('FD_Fishing:client:adminPlayer', source, {
        id = target, citizenid = profile.citizenid, name = profile.name, xp = profile.xp, catches = profile.catches,
        reel = profile.reel, line = profile.line,
    })
end

-- true = restricted: only players with the ace command.fishingadmin
RegisterCommand('fishingadmin', function(source)
    if source == 0 then return print('[FD_Fishing] use this command in game') end
    TriggerClientEvent('FD_Fishing:client:openAdmin', source, {
        id = source, levels = Config.Levels, steps = { reel = #Config.Upgrades.reel.steps, line = #Config.Upgrades.line.steps },
    })
    sendAdminPlayer(source, source)
end, true)

adminEvent('adminLoad', function(source, data)
    sendAdminPlayer(source, math.tointeger(tonumber(data.id)))
end)

adminEvent('adminSave', function(source, data)
    local target = math.tointeger(tonumber(data.id))
    local profile = target and GetPlayerName(target) and getProfile(target)
    -- the citizen id catches a player who left or switched character since the screen loaded them
    if not profile or profile.citizenid ~= data.citizenid then
        return notify(source, 'That player changed or left. Load the ID again', 'error')
    end
    local function whole(value, highest)
        local number = math.tointeger(tonumber(value))
        return number and number >= 0 and number <= highest and number or nil
    end
    local xp = whole(data.xp, MAX_ADMIN_XP)
    local reel, line = whole(data.reel, #Config.Upgrades.reel.steps), whole(data.line, #Config.Upgrades.line.steps)
    if not xp or not reel or not line then return notify(source, 'Those values are not valid', 'error') end
    profile.xp, profile.reel, profile.line = xp, reel, line
    Database.SetExperience(profile.citizenid, xp)
    Database.SaveUpgrades(profile.citizenid, reel, line)
    print(('[FD_Fishing] %s (%d) set %s (%s) to %d XP, reel %d, line %d'):format(GetPlayerName(source), source, profile.name, profile.citizenid, xp, reel, line))
    notify(source, ('Saved: %s is level %d'):format(profile.name, Logic.levelFor(xp)), 'success')
    sendAdminPlayer(source, target)
end)

adminEvent('adminHotspot', function(source)
    moveHotspot()
    if hotspot then notify(source, ('The hotspot moved to %s'):format(hotspot.label), 'success') end
end)

adminEvent('adminTournament', function(source)
    if not startTournament() then notify(source, 'A tournament is already running', 'error') end
end)

local function tournamentData(source)
    if not tournament then
        return { nextIn = nextTournamentAt and math.max(0, nextTournamentAt - os.time()), prizes = Config.Tournament.prizes }
    end
    local list = {}
    for place, entry in ipairs(standings()) do
        if place <= Config.LeaderboardSize or entry.source == source then
            list[#list + 1] = { place = place, name = entry.name, label = entry.label, weight = entry.weight, score = entry.score, you = entry.source == source }
        end
    end
    return { secondsLeft = math.max(0, tournament.endsAt - os.time()), prizes = Config.Tournament.prizes, standings = list }
end

-- ---------- sonar ----------

-- the enabled trader that pays most for 'legal' or 'protected' fish, and whether others pay less
local function bestBuyer(kind)
    local best, differs
    for _, trader in pairs(traderById) do
        if trader.fish.buys == kind then
            local pays, bestPays = trader.fish.priceMultiplier or 1.0, best and best.fish.priceMultiplier or 1.0
            differs = differs or (best ~= nil and pays ~= bestPays)
            if not best or pays > bestPays then best = trader end
        end
    end
    return best, differs
end

local function sendSonar(source)
    local profile = getProfile(source)
    if not profile then return end
    local level = Logic.levelFor(profile.xp)

    local logged = {}
    for _, row in ipairs(Database.GetLog(profile.citizenid)) do logged[row.fish] = row end
    local dock, docksDiffer = bestBuyer('legal')
    local smuggler = bestBuyer('protected')
    local species = {}
    for _, fish in ipairs(Config.Fish) do
        local buyer = dock
        if fish.illegal then buyer = smuggler end
        local row, price = logged[fish.item], marketPrice(fish, buyer)
        species[#species + 1] = {
            item = fish.item, label = fish.label, rarity = fish.rarity, zones = fish.zones, night = fish.night, storm = fish.storm, illegal = fish.illegal,
            price = price, basePrice = math.floor(fish.price * (buyer and buyer.fish.priceMultiplier or 1.0)), demand = fish.item == demandItem,
            amount = row and row.amount or 0, best = row and row.best_weight or 0, maxWeight = fish.maxWeight,
        }
    end

    local records, seen = {}, {}
    for _, row in ipairs(Database.GetRecords()) do
        local fish = fishByItem[row.fish]
        if fish and not seen[row.fish] then
            seen[row.fish] = true
            records[#records + 1] = { item = row.fish, label = fish.label, weight = row.weight, name = row.name }
        end
    end
    table.sort(records, function(first, second) return first.weight > second.weight end)

    local leaders = {}
    for _, row in ipairs(Database.GetLeaderboard(Config.LeaderboardSize)) do
        leaders[#leaders + 1] = { name = row.name, level = Logic.levelFor(row.xp), catches = row.catches, you = row.citizenid == profile.citizenid }
    end

    TriggerClientEvent('FD_Fishing:client:openSonar', source, {
        profile = { name = profile.name, xp = profile.xp, level = level, catches = profile.catches, levelXp = Config.Levels[level], nextXp = Config.Levels[level + 1] },
        bait = activeBait[source] and Config.Baits[activeBait[source]].label,
        hotspot = hotspot and { label = hotspot.label, x = hotspot.x, y = hotspot.y, zone = Config.Zones[Logic.zoneAt(hotspot.x, hotspot.y)].label, secondsLeft = math.max(0, hotspotEndsAt - os.time()) },
        bestDock = docksDiffer and dock.label or nil, smuggler = smuggler ~= nil,
        species = species, records = records, leaders = leaders, tournament = tournamentData(source),
        food = foodLuck(source) > 1.0 and { label = foodBuff[source].label, secondsLeft = foodBuff[source].expiresAt - os.time() } or nil,
    })
end

-- ---------- traders ----------

local function isNearTrader(source, trader)
    return friskkydev_lib.checkDistance(source, trader.ped.coords, 8.0)
end

local function sendTrader(source, trader, event)
    local profile = getProfile(source)
    if not profile then return end
    local level = Logic.levelFor(profile.xp)
    local smuggler = trader.fish.buys == 'protected'

    local stock = {}
    for _, item in ipairs(trader.shop.items or {}) do
        local entry, group = shopEntry(item)
        if entry then
            stock[#stock + 1] = {
                item = item, label = entry.label, price = shopPrice(trader, entry), level = entry.level, group = group,
                maxCast = entry.maxCast, power = entry.power, luck = entry.luck, speed = entry.speed, about = entry.about,
            }
        end
    end
    table.sort(stock, function(first, second)
        if first.group ~= second.group then return first.group > second.group end
        return first.price < second.price
    end)

    local carried = {}
    for _, entry in ipairs(friskkydev_lib.GetInventoryItems(source) or {}) do
        carried[entry.name] = (carried[entry.name] or 0) + entry.amount
    end
    local buying = {}
    for _, fish in ipairs(Config.Fish) do
        local amount = carried[fish.item]
        if trader.fish.buys and amount and (fish.illegal or false) == smuggler then
            local price, factor, bonus, inDemand = marketPrice(fish, trader)
            buying[#buying + 1] = {
                item = fish.item, label = fish.label, amount = amount, price = price, basePrice = math.floor(fish.price * (trader.fish.priceMultiplier or 1.0)),
                total = Logic.quote(fish.price, amount, factor, bonus), demand = inDemand,
            }
        end
    end
    if trader.fish.buys and not smuggler then
        local price = junkPrice(trader)
        for _, item in ipairs(Config.Junk) do
            if carried[item] then
                buying[#buying + 1] = { item = item, label = 'Junk', amount = carried[item], price = price, basePrice = price, total = price * carried[item] }
            end
        end
    end

    local upgrades
    if trader.shop.upgrades then
        upgrades = {}
        for _, kind in ipairs({ 'reel', 'line' }) do
            local upgrade, owned = Config.Upgrades[kind], profile[kind]
            local nextStep = upgrade.steps[owned + 1]
            upgrades[#upgrades + 1] = {
                kind = kind, label = upgrade.label, owned = owned, steps = #upgrade.steps, bonus = Logic.upgradeBonus(kind, owned),
                price = nextStep and shopPrice(trader, nextStep), level = nextStep and nextStep.level, nextBonus = nextStep and nextStep.bonus,
            }
        end
    end

    local contracts
    if trader.fish.contracts then
        local day = tonumber(os.date('%Y%m%d'))
        local finished = {}
        for _, row in ipairs(Database.GetFinishedContracts(profile.citizenid, day)) do finished[row.slot] = true end
        contracts = Logic.contractsFor(day)
        for _, contract in ipairs(contracts) do
            contract.done = finished[contract.slot] or false
            contract.carried = carried[contract.item] or 0
        end
    end

    local boats
    if trader.boats.spawn then
        boats = {}
        for _, model in ipairs(trader.boats.models or {}) do boats[#boats + 1] = findBoat(model) end
    end

    TriggerClientEvent('FD_Fishing:client:' .. event, source, {
        id = trader.id, label = trader.label, smuggler = smuggler, level = level, cash = friskkydev_lib.getMoney(source, 'cash'),
        stock = stock, buying = buying, boats = boats, buysFish = trader.fish.buys ~= nil, upgrades = upgrades, contracts = contracts,
        rented = rentals[source] and rentals[source].deposit or nil,
    })
end

-- trader actions share these checks: a real trader, and the player standing next to it
local function traderEvent(name, cooldownMs, handler)
    secureEvent(name, cooldownMs, function(source, data)
        local trader = traderById[data.trader]
        if not trader then return flagPlayer(source, name .. ' with an unknown trader') end
        if not isNearTrader(source, trader) then return debugPrint('%d %s too far from the trader', source, name) end
        handler(source, trader, data)
    end)
end

traderEvent('openTrader', 500, function(source, trader)
    sendTrader(source, trader, 'openTrader')
end)

local function pay(source, price)
    if friskkydev_lib.getMoney(source, 'cash') < price then
        notify(source, 'You do not have enough cash', 'error')
        return false
    end
    friskkydev_lib.RemoveMoney(source, 'cash', price)
    return true
end

traderEvent('buy', 300, function(source, trader, data)
    local item = data.item
    local entry = contains(trader.shop.items, item) and shopEntry(item)
    if not entry then return flagPlayer(source, 'bought an item this trader does not sell') end
    local amount = Config.Baits[item] and math.floor(tonumber(data.amount) or 1) or 1
    if amount ~= amount or amount < 1 or amount > 50 then return flagPlayer(source, 'bought an invalid amount') end
    local profile = getProfile(source)
    if not profile then return end
    if Logic.levelFor(profile.xp) < entry.level then
        return notify(source, ('You need fishing level %d'):format(entry.level), 'error')
    end
    local price = shopPrice(trader, entry) * amount
    if not pay(source, price) then return end
    if giveItem(source, item, amount) then
        notify(source, ('Bought %s for $%d'):format(entry.label, price), 'success')
    else
        friskkydev_lib.AddMoney(source, 'cash', price)
        notify(source, 'You cannot carry this. Your money was returned', 'error')
    end
    sendTrader(source, trader, 'updateTrader')
end)

-- takes every stack of an item and returns how many were really removed
local function takeAll(source, inventory, item)
    local removed = 0
    for _, entry in ipairs(inventory) do
        if entry.name == item and takeItem(source, item, entry.amount) then removed = removed + entry.amount end
    end
    return removed
end

-- data.item = one species, or nothing to sell everything this trader buys
traderEvent('sell', 500, function(source, trader, data)
    if not trader.fish.buys then return flagPlayer(source, 'sold fish to a trader that does not buy') end
    local smuggler = trader.fish.buys == 'protected'
    local inventory = friskkydev_lib.GetInventoryItems(source) or {}
    local total, sold, given = 0, 0, {}
    for _, fish in ipairs(Config.Fish) do
        if (fish.illegal or false) == smuggler and (not data.item or data.item == fish.item) then
            local removed = takeAll(source, inventory, fish.item)
            if removed > 0 then
                local _, factor, bonus = marketPrice(fish, trader)
                local earned, newFactor = Logic.quote(fish.price, removed, factor, bonus)
                given[#given + 1] = { item = fish.item, amount = removed, factor = newFactor }
                total, sold = total + earned, sold + removed
            end
        end
    end
    if not smuggler then
        for _, item in ipairs(Config.Junk) do
            if not data.item or data.item == item then
                local removed = takeAll(source, inventory, item)
                total, sold = total + removed * junkPrice(trader), sold + removed
            end
        end
    end
    if sold == 0 then return notify(source, 'You have nothing to sell here', 'error') end

    if smuggler then
        if giveBlackMoney(source, total) == false then
            for _, entry in ipairs(given) do giveItem(source, entry.item, entry.amount) end
            return notify(source, 'You cannot carry the payment', 'error')
        end
    else
        friskkydev_lib.AddMoney(source, 'cash', total)
    end
    for _, entry in ipairs(given) do
        market[entry.item] = { factor = entry.factor, updatedAt = os.time() }
        Database.SaveMarketPrice(entry.item, entry.factor, os.time())
    end
    notify(source, ('Sold %d for $%d'):format(sold, total), 'success')
    sendTrader(source, trader, 'updateTrader')
end)

traderEvent('upgrade', 500, function(source, trader, data)
    if not trader.shop.upgrades or (data.kind ~= 'reel' and data.kind ~= 'line') then return flagPlayer(source, 'bought an unknown upgrade') end
    local profile = getProfile(source)
    if not profile then return end
    local kind = data.kind
    local nextStep = Config.Upgrades[kind].steps[profile[kind] + 1]
    if not nextStep then return notify(source, 'This is already fully upgraded') end
    if Logic.levelFor(profile.xp) < nextStep.level then
        return notify(source, ('You need fishing level %d'):format(nextStep.level), 'error')
    end
    if not pay(source, shopPrice(trader, nextStep)) then return end
    profile[kind] = profile[kind] + 1
    Database.SaveUpgrades(profile.citizenid, profile.reel, profile.line)
    notify(source, ('%s upgraded. Take your rod out again to use it'):format(Config.Upgrades[kind].label), 'success')
    sendTrader(source, trader, 'updateTrader')
end)

traderEvent('deliver', 500, function(source, trader, data)
    if not trader.fish.contracts then return flagPlayer(source, 'delivered to a trader without contracts') end
    local profile = getProfile(source)
    if not profile then return end
    local day, contract = tonumber(os.date('%Y%m%d')), nil
    for _, entry in ipairs(Logic.contractsFor(day)) do
        if entry.slot == data.slot then contract = entry end
    end
    if not contract then return flagPlayer(source, 'delivered an unknown contract') end
    if not takeAmount(source, contract.item, contract.amount) then
        return notify(source, ('You need %d %s'):format(contract.amount, contract.label), 'error')
    end
    if not Database.FinishContract(profile.citizenid, day, contract.slot) then
        giveItem(source, contract.item, contract.amount)
        return notify(source, 'You already finished this contract today', 'error')
    end
    friskkydev_lib.AddMoney(source, 'cash', contract.reward)
    notify(source, ('Contract finished: $%d'):format(contract.reward), 'success')
    addExperience(source, profile, contract.experience, 0)
    sendTrader(source, trader, 'updateTrader')
end)

-- ---------- boats ----------

local function removeRental(source)
    local rental = rentals[source]
    if not rental then return end
    rentals[source] = nil
    if DoesEntityExist(rental.entity) then DeleteEntity(rental.entity) end
end

traderEvent('rentBoat', 1500, function(source, trader, data)
    local boat = contains(trader.boats.models, data.boat) and findBoat(data.boat)
    local spawn = trader.boats.spawn
    if not boat or not spawn then return flagPlayer(source, 'rented an unknown boat') end
    if rentals[source] then return notify(source, 'Return your other boat first', 'error') end
    local profile = getProfile(source)
    if not profile then return end
    if Logic.levelFor(profile.xp) < boat.level then return notify(source, ('You need fishing level %d'):format(boat.level), 'error') end
    if not pay(source, boat.price + boat.deposit) then return end

    local entity = CreateVehicleServerSetter(joaat(boat.model), 'boat', spawn.x, spawn.y, spawn.z, spawn.w)
    local giveUpAt = GetGameTimer() + 5000
    while not DoesEntityExist(entity) and GetGameTimer() < giveUpAt do Wait(50) end
    if not DoesEntityExist(entity) then
        friskkydev_lib.AddMoney(source, 'cash', boat.price + boat.deposit)
        return notify(source, 'The boat could not be launched. Your money was returned', 'error')
    end
    local plate = ('FISH%04d'):format(math.random(0, 9999))
    SetVehicleNumberPlateText(entity, plate)
    rentals[source] = { entity = entity, plate = plate, deposit = boat.deposit }
    if not GetPlayerName(source) then return removeRental(source) end -- left while the boat was launching
    friskkydev_lib.AddKeys(source, plate)
    TriggerClientEvent('FD_Fishing:client:fillBoat', source, { netId = NetworkGetNetworkIdFromEntity(entity), plate = plate })
    onBoatRented(source, entity, plate)
    notify(source, ('%s is ready at the dock'):format(boat.label), 'success')
    sendTrader(source, trader, 'updateTrader')
end)

-- puts the player in the driver's seat, only while the boat is still at this dock
traderEvent('boardBoat', 1000, function(source, trader)
    local rental, spawn = rentals[source], trader.boats.spawn
    if not rental or not spawn then return end
    if not DoesEntityExist(rental.entity) or #(GetEntityCoords(rental.entity) - vector3(spawn.x, spawn.y, spawn.z)) > Config.BoatReturnDistance then
        return notify(source, 'Your boat is not at this dock', 'error')
    end
    if GetPedInVehicleSeat(rental.entity, -1) ~= 0 then return notify(source, 'Someone is in the driver\'s seat', 'error') end
    TriggerClientEvent('FD_Fishing:client:boardBoat', source, { netId = NetworkGetNetworkIdFromEntity(rental.entity), plate = rental.plate })
end)

traderEvent('returnBoat', 1500, function(source, trader)
    local rental, spawn = rentals[source], trader.boats.spawn
    if not rental or not spawn then return end
    if DoesEntityExist(rental.entity) then
        if #(GetEntityCoords(rental.entity) - vector3(spawn.x, spawn.y, spawn.z)) > Config.BoatReturnDistance then
            return notify(source, 'Bring the boat back to this dock first', 'error')
        end
        friskkydev_lib.AddMoney(source, 'cash', rental.deposit)
        notify(source, ('Boat returned. You got your $%d deposit back'):format(rental.deposit), 'success')
    else
        notify(source, 'Your boat is gone, so the deposit is kept', 'error')
    end
    friskkydev_lib.RemoveKeys(source, rental.plate)
    removeRental(source)
    sendTrader(source, trader, 'updateTrader')
end)

-- ---------- nets ----------

-- the client asks for its nets until a character is loaded. getProfile sends them on the first load
secureEvent('nets', 2000, function(source)
    local profile = getProfile(source)
    if profile then TriggerClientEvent('FD_Fishing:client:nets', source, profile.nets) end
end)

secureEvent('placeNet', 1500, function(source, data)
    local x, y, z = tonumber(data.x), tonumber(data.y), tonumber(data.z)
    if not x or not y or not z or x ~= x or y ~= y or z ~= z then return flagPlayer(source, 'net without coordinates') end
    local position = friskkydev_lib.getPlayerCoords(source)
    if (x - position.x) ^ 2 + (y - position.y) ^ 2 > 15.0 ^ 2 or math.abs(z - position.z) > 30.0 then return flagPlayer(source, 'net placed far away') end
    local profile = getProfile(source)
    if not profile then return end
    local level, zone = Logic.levelFor(profile.xp), Config.Zones[Logic.zoneAt(x, y)]
    local needed = math.max(Config.Gear[Config.Nets.item] and Config.Gear[Config.Nets.item].level or 1, zone.level)
    if level < needed then return notify(source, ('You need fishing level %d to put a net here'):format(needed), 'error') end
    if #profile.nets >= Config.Nets.max then return notify(source, ('You already have %d nets out'):format(#profile.nets), 'error') end
    if not takeItem(source, Config.Nets.item, 1) then return end
    local placedAt = os.time()
    local id = Database.AddNet(profile.citizenid, x, y, z, placedAt)
    profile.nets[#profile.nets + 1] = { id = id, x = x, y = y, z = z, placed_at = placedAt }
    TriggerClientEvent('FD_Fishing:client:nets', source, profile.nets)
    notify(source, ('Net placed. It is full in %d minutes'):format(Config.Nets.minutesPerFish * Config.Nets.maxFish), 'success')
end)

secureEvent('collectNet', 1000, function(source, data)
    local profile = getProfile(source)
    if not profile then return end
    local index, net
    for position, entry in ipairs(profile.nets) do
        if entry.id == data.id then index, net = position, entry end
    end
    if not net then return end
    local position = friskkydev_lib.getPlayerCoords(source)
    if (net.x - position.x) ^ 2 + (net.y - position.y) ^ 2 > 15.0 ^ 2 then return flagPlayer(source, 'collected a net from far away') end
    if not giveItem(source, Config.Nets.item, 1) then return notify(source, 'You have no room for the net', 'error') end
    if not Database.RemoveNet(net.id, profile.citizenid) then
        takeItem(source, Config.Nets.item, 1)
        return
    end
    table.remove(profile.nets, index)
    TriggerClientEvent('FD_Fishing:client:nets', source, profile.nets)

    local zone, kept = Logic.zoneAt(net.x, net.y), 0
    local amount = math.floor(Logic.fishInNet(net.placed_at, os.time()))
    for _ = 1, amount do
        local caught = Logic.rollFish(zone, { luck = Config.Nets.luck }, 12, 1.0, math.random, false)
        if giveItem(source, caught.item, 1) then kept = kept + 1 end
    end
    if amount == 0 then return notify(source, 'The net was still empty') end
    notify(source, kept == amount and ('The net held %d fish'):format(amount) or ('The net held %d fish, but you could only carry %d'):format(amount, kept), 'success')
    if kept > 0 then addExperience(source, profile, kept * Config.Nets.experience, 0) end
end)

-- ---------- cooking ----------

local function sendGrill(source)
    local carried = {}
    for _, entry in ipairs(friskkydev_lib.GetInventoryItems(source) or {}) do
        carried[entry.name] = (carried[entry.name] or 0) + entry.amount
    end
    local cookable = {}
    for _, fish in ipairs(Config.Fish) do
        local mealItem = Config.Cooking.mealFor[fish.rarity]
        if carried[fish.item] and not fish.illegal and mealItem then
            cookable[#cookable + 1] = { item = fish.item, label = fish.label, amount = carried[fish.item], meal = mealItem }
        end
    end
    TriggerClientEvent('FD_Fishing:client:openGrill', source, {
        fish = cookable, meals = Config.Meals, seconds = Config.Cooking.secondsPerFish, maxPerBatch = Config.Cooking.maxPerBatch,
    })
end

-- not a secureEvent: closing has to work while a batch is cooking, and it only ever stops something
RegisterNetEvent('FD_Fishing:server:closeGrill', function() grilling[source] = nil end)

secureEvent('cook', 500, function(source, data)
    local grill, fish = grilling[source], fishByItem[data.item]
    local amount = math.floor(tonumber(data.amount) or 0)
    if not grill then return end
    if not fish or fish.illegal or amount ~= amount or amount < 1 or amount > Config.Cooking.maxPerBatch then return flagPlayer(source, 'cooked something impossible') end
    local mealItem = Config.Cooking.mealFor[fish.rarity]
    if not mealItem then return end
    TriggerClientEvent('FD_Fishing:client:cooking', source, { item = fish.item, seconds = amount * Config.Cooking.secondsPerFish })
    local function atGrill() return GetPlayerName(source) and grilling[source] == grill and friskkydev_lib.checkDistance(source, grill, 4.0) end
    for _ = 1, amount do
        Wait(Config.Cooking.secondsPerFish * 1000)
        -- the fish is taken when its meal is done, so walking away or a crash never costs one
        if not atGrill() or not takeAmount(source, fish.item, 1) then break end
        if not giveItem(source, mealItem, 1) then
            giveItem(source, fish.item, 1)
            notify(source, 'You cannot carry more meals', 'error')
            break
        end
    end
    if atGrill() then sendGrill(source) end
end)

-- ---------- items ----------

friskkydev_lib.CreateUsableItem(Config.Nets.item, function(source)
    if getProfile(source) then TriggerClientEvent('FD_Fishing:client:placeNet', source) end
end)

friskkydev_lib.CreateUsableItem(Config.AnchorItem, function(source) TriggerClientEvent('FD_Fishing:client:anchor', source) end)

friskkydev_lib.CreateUsableItem(Config.Cooking.item, function(source)
    if sessions[source] then return notify(source, 'Put your rod away first', 'error') end
    grilling[source] = friskkydev_lib.getPlayerCoords(source)
    sendGrill(source)
end)

for item, meal in pairs(Config.Meals) do
    friskkydev_lib.CreateUsableItem(item, function(source)
        if not takeItem(source, item, 1) then return end
        foodBuff[source] = { luck = meal.luck, label = meal.label, expiresAt = os.time() + meal.minutes * 60 }
        TriggerClientEvent('FD_Fishing:client:eat', source)
        onMealEaten(source, meal)
        notify(source, ('%s: better fishing luck for %d minutes'):format(meal.label, meal.minutes), 'success')
    end)
end

for item in pairs(Config.Rods) do
    friskkydev_lib.CreateUsableItem(item, function(source) useRod(source, item) end)
end

for item, bait in pairs(Config.Baits) do
    friskkydev_lib.CreateUsableItem(item, function(source)
        local profile = getProfile(source)
        if not profile then return end
        if Logic.levelFor(profile.xp) < bait.level then
            return notify(source, ('You need fishing level %d to use %s'):format(bait.level, bait.label), 'error')
        end
        activeBait[source] = item
        notify(source, ('%s on the hook'):format(bait.label), 'success')
    end)
end

friskkydev_lib.CreateUsableItem(Config.SonarItem, sendSonar)

friskkydev_lib.CreateUsableItem(Config.ChestItem, function(source)
    if not takeItem(source, Config.ChestItem, 1) then return end
    local found = {}
    for _, loot in ipairs(Config.ChestLoot) do
        if math.random() * 100 < loot.chance then
            local amount = math.random(loot.min, loot.max)
            if loot.type == 'cash' then
                friskkydev_lib.AddMoney(source, 'cash', amount)
                found[#found + 1] = '$' .. amount
            elseif friskkydev_lib.DoesItemExist(loot.item) and giveItem(source, loot.item, amount) then
                found[#found + 1] = ('%dx %s'):format(amount, loot.item)
            end
        end
    end
    notify(source, #found > 0 and 'The chest held ' .. table.concat(found, ', ') or 'The chest was empty', 'success')
end)

-- ---------- hotspot and demand timers ----------

CreateThread(function()
    local legal = {}
    for _, fish in ipairs(Config.Fish) do
        if not fish.illegal then legal[#legal + 1] = fish.item end
    end
    while #legal > 0 do
        demandItem = legal[math.random(#legal)]
        Wait(Config.Market.demandMinutes * 60000)
    end
end)

-- ---------- cleanup ----------

AddEventHandler('playerDropped', function()
    local source = source
    removeRental(source)
    sessions[source], profiles[source], activeBait[source], lastRequest[source], busy[source] = nil, nil, nil, nil, nil
    grilling[source], foodBuff[source] = nil, nil
    if tournament then tournament.entries[source] = nil end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for source in pairs(rentals) do removeRental(source) end
end)
