Config = Config or {}

-- Framework, inventory, target and vehicle keys are picked by FD-bridge (see FD-bridge/config.lua)

Config.Debug = false

Config.DiscordWebhook = "ADD_DISCORD_WEBHOOK_HERE" -- Make sure the discord webhook stays in the quotes

-- Inventory item that opens the sonar (catch log, market, hotspot and records). It is never used up.
Config.SonarItem = 'fd_sonar'
Config.SonarPrice = 350

-- Rods: using one starts fishing. maxCast = metres, power = how well it handles strong fish.
Config.Rods = {
    fd_rod_willow = { label = 'Willow rod', level = 1, price = 150, maxCast = 22.0, power = 1.0 },
    fd_rod_carbon = { label = 'Carbon rod', level = 3, price = 900, maxCast = 30.0, power = 1.35 },
    fd_rod_titan = { label = 'Titan rod', level = 6, price = 3800, maxCast = 38.0, power = 1.8 },
    fd_rod_abyss = { label = 'Abyss rod', level = 9, price = 12500, maxCast = 45.0, power = 2.4 },
}

-- Bait: one is used up per cast. Using a bait item from the inventory puts that bait on the hook.
-- luck = better odds of rare fish, speed = faster bites, illegal = also attracts protected species.
-- order = which bait is picked when the player has not chosen one (illegal bait is never picked by itself).
Config.Baits = {
    fd_bait_worm = { label = 'Worms', level = 1, price = 4, luck = 1.0, speed = 1.0, order = 1 },
    fd_bait_shrimp = { label = 'Shrimp', level = 2, price = 11, luck = 1.25, speed = 1.2, order = 2 },
    fd_bait_lure = { label = 'Flash lure', level = 5, price = 32, luck = 1.6, speed = 1.35, order = 3 },
    fd_bait_chum = { label = 'Blood chum', level = 6, price = 120, luck = 1.3, speed = 1.5, illegal = true },
}

-- Total XP needed for each level (level 1 = 0). Add rows for more levels.
Config.Levels = { 0, 150, 450, 950, 1700, 2800, 4300, 6300, 9000, 12500 }

-- Other things traders can sell.
Config.Gear = {
    fd_grill = { label = 'Camp grill', level = 1, price = 450, about = 'Cook your catch anywhere' },
    fd_anchor = { label = 'Anchor', level = 2, price = 200, about = 'Holds a boat still while you fish' },
    fd_net = { label = 'Fishing net', level = 3, price = 600, about = 'Catches fish while you are away' },
}

-- Tackle upgrades. They belong to the player and work with every rod. Each row is one step.
-- reel: bonus = faster reeling. line: bonus = handles stronger fish.
Config.Upgrades = {
    reel = {
        label = 'Reel',
        steps = {
            { price = 1200, level = 2, bonus = 1.12 },
            { price = 4000, level = 5, bonus = 1.25 },
            { price = 11000, level = 8, bonus = 1.4 },
        },
    },
    line = {
        label = 'Line',
        steps = {
            { price = 1000, level = 2, bonus = 1.1 },
            { price = 3500, level = 5, bonus = 1.2 },
            { price = 9500, level = 8, bonus = 1.32 },
        },
    },
}

-- Weather: speed = faster bites, luck = better odds of rare fish, storm = brings out storm fish.
-- The keys are GTA weather types. Types that are not listed count as CLEAR.
Config.Weather = {
    CLEAR = { label = 'Clear', speed = 1.0, luck = 1.0 },
    EXTRASUNNY = { label = 'Hot and sunny', speed = 0.85, luck = 1.0 },
    CLOUDS = { label = 'Cloudy', speed = 1.1, luck = 1.0 },
    OVERCAST = { label = 'Overcast', speed = 1.15, luck = 1.05 },
    FOGGY = { label = 'Foggy', speed = 1.0, luck = 1.2 },
    SMOG = { label = 'Hazy', speed = 0.95, luck = 1.0 },
    CLEARING = { label = 'Light rain', speed = 1.2, luck = 1.1 },
    RAIN = { label = 'Rain', speed = 1.3, luck = 1.15 },
    THUNDER = { label = 'Thunderstorm', speed = 1.15, luck = 1.35, storm = true },
}

-- Time of day, in game hours. Hours that are not listed are normal.
Config.DayParts = {
    { label = 'Dawn', from = 5, to = 8, speed = 1.3, luck = 1.1 },
    { label = 'Midday', from = 12, to = 15, speed = 0.85, luck = 1.0 },
    { label = 'Dusk', from = 18, to = 21, speed = 1.3, luck = 1.1 },
    { label = 'Night', from = 21, to = 5, speed = 0.95, luck = 1.15 },
}

-- Seconds between the cast and the bite, before bait, hotspot, weather and time of day.
Config.BiteTime = { min = 8, max = 20 }
Config.HookWindow = 2.0 -- seconds to strike when a fish bites

-- The fight. Higher strength fish pull harder; the rod's power divides it.
Config.Fight = {
    reelSpeed = 3.0,   -- metres of line per second while reeling. Also the server's anti-cheat minimum fight time.
    slackSeconds = 2.5, -- a slack line this long throws the hook
}

-- Chances in % for anything that is not a fish. Good bait lowers the junk chance (divided by its luck).
Config.JunkChance = 12.0
Config.Junk = { 'fd_junk_boot', 'fd_junk_can', 'fd_junk_seaweed' }
Config.JunkPrice = 3
Config.JunkExperience = 2
Config.ChestChance = 1.5
Config.ChestItem = 'fd_sunken_chest'

-- What a sunken chest holds: every row rolls once. type 'cash' pays cash. Items your server does not have are skipped.
Config.ChestLoot = {
    { type = 'cash', min = 250, max = 900, chance = 100 },
    { item = 'fd_bait_lure', min = 2, max = 6, chance = 60 },
    { item = 'goldchain', min = 1, max = 2, chance = 25 },
    { item = 'rolex', min = 1, max = 1, chance = 15 },
    { item = 'diamond', min = 1, max = 1, chance = 4 },
}

-- Feeding hotspot: one patch of water where fish bite faster and rare fish are more likely. It moves by itself.
-- The places it can move to are in shared/locations.lua.
Config.Hotspot = { minutes = 25, luck = 1.6, speed = 1.8 }

-- Trophy fish: the top part of a species' weight range. They give extra XP.
Config.Trophy = { fraction = 0.8, experience = 1.5 }

-- Fish market: every fish sold lowers that species' price for everyone, and it climbs back over time.
Config.Market = {
    dropPerFish = 0.02,     -- 2% cheaper per fish sold
    lowest = 0.45,          -- never below 45% of the normal price
    recoverPerMinute = 0.01, -- climbs back 1% per minute
    demandMinutes = 45,     -- how often a new species is in demand
    demandBonus = 1.5,      -- price multiplier of the species in demand
}

-- Daily contracts: every row is one order a day, for a random legal fish of that rarity. They are the same for everyone.
-- payMultiplier = pay compared to the normal price
Config.Contracts = {
    { rarity = 'common', amount = 6, payMultiplier = 2.0, experience = 40 },
    { rarity = 'uncommon', amount = 4, payMultiplier = 2.2, experience = 90 },
    { rarity = 'rare', amount = 2, payMultiplier = 2.5, experience = 180 },
}

-- Tournaments start by themselves. The best catch wins, scored by how big it is for its species,
-- so shore anglers can beat boats. Start one by hand with the console command: fishtournament
Config.Tournament = {
    enabled = true,
    everyMinutes = 120,
    minutes = 15,
    minPlayers = 2,                 -- players online needed for one to start by itself
    prizes = { 5000, 2500, 1000 },  -- cash for first, second, third
}

-- Nets: use one near water and come back later. Only its owner sees it. Nets stay after a restart.
Config.Nets = {
    item = 'fd_net',
    max = 2,             -- per player
    minutesPerFish = 8,
    maxFish = 6,
    luck = 0.7,          -- below 1.0 = mostly common fish
    experience = 4,      -- XP per fish
}

-- Use it on or next to a boat to drop the anchor, and again to raise it. It is not used up.
Config.AnchorItem = 'fd_anchor'

-- Cooking: use the grill to turn fish into meals. Every meal fills hunger and gives fishing luck for a while.
Config.Cooking = {
    item = 'fd_grill',
    secondsPerFish = 4,
    maxPerBatch = 10,
    mealFor = { common = 'fd_meal_skewer', uncommon = 'fd_meal_skewer', rare = 'fd_meal_fillet', epic = 'fd_meal_feast', legendary = 'fd_meal_feast' },
}
Config.Meals = {
    fd_meal_skewer = { label = 'Fish skewer', hunger = 25, luck = 1.1, minutes = 10 },
    fd_meal_fillet = { label = 'Grilled fillet', hunger = 45, luck = 1.2, minutes = 15 },
    fd_meal_feast = { label = 'Seafood feast', hunger = 80, luck = 1.35, minutes = 20 },
}

-- Protected species only bite on illegal bait and only sell to the smuggler.
Config.Poaching = {
    alertChance = 35,  -- % chance that landing one tips off the police
    policeJobs = { 'police' },
    blipSeconds = 60,
}

-- Boats rented from the dock traders. The deposit comes back when the boat is returned to a dock.
Config.Boats = {
    { model = 'dinghy', label = 'Dinghy', level = 2, price = 250, deposit = 500 },
    { model = 'suntrap', label = 'Suntrap', level = 4, price = 450, deposit = 1000 },
    { model = 'tropic', label = 'Tropic', level = 5, price = 650, deposit = 1500 },
}
Config.BoatReturnDistance = 60.0 -- metres from the dock's boat spawn
Config.FuelResource = 'LegacyFuel' -- fills rented boats. Works with every fuel script that has a SetFuel export (qb-fuel answers to LegacyFuel)

-- What the three docks sell. Items come from Config.Rods, Config.Baits, Config.Gear and Config.SonarItem.
local dockItems = {
    'fd_rod_willow', 'fd_rod_carbon', 'fd_rod_titan', 'fd_rod_abyss',
    'fd_bait_worm', 'fd_bait_shrimp', 'fd_bait_lure',
    'fd_sonar', 'fd_grill', 'fd_anchor', 'fd_net',
}

-- Map icon of the docks. Blips with the same label and sprite are one entry in the map list, to scroll through.
local dockBlip = { label = 'Dock trader', sprite = 68, color = 3, scale = 0.7 }

-- Traders. To add one, copy a block and give it a new name.
-- To switch a part off, remove its line: no blip, no shop, no fish or no boats.
--   ped     who stands there. talk = text on the target option
--   blip    map icon: label, sprite, color, scale
--   shop    what players buy. priceMultiplier 0.9 = 10% cheaper, upgrades = also sells Config.Upgrades
--   fish    what players sell. buys = 'legal' (cash) or 'protected' (black money),
--           priceMultiplier 1.1 = pays 10% more, contracts = has the daily contracts
--   boats   rental. models from Config.Boats, spawn = where they appear and are returned
Config.Traders = {
    marina = {
        enabled = true,
        label = 'Marina dock trader',
        ped = {
            model = 's_m_m_dockwork_01',
            coords = vector4(-785.95, -1497.84, -0.09, 111.0),
            scenario = 'WORLD_HUMAN_CLIPBOARD',
            talk = 'Talk to the dock trader',
        },
        blip = dockBlip,
        shop = { items = dockItems, priceMultiplier = 1.0, upgrades = true },
        fish = { buys = 'legal', priceMultiplier = 1.0, contracts = true },
        boats = {
            models = { 'dinghy', 'suntrap', 'tropic' },
            spawn = vector4(-796.64, -1502.6, -0.09, 111.49),
        },
    },

    millars = {
        enabled = true,
        label = 'Millars dock trader',
        ped = {
            model = 's_m_m_dockwork_01',
            coords = vector4(1298.56, 4212.42, 33.25, 170.0),
            scenario = 'WORLD_HUMAN_CLIPBOARD',
            talk = 'Talk to the dock trader',
        },
        blip = dockBlip,
        shop = { items = dockItems, priceMultiplier = 1.0, upgrades = true },
        fish = { buys = 'legal', priceMultiplier = 1.0, contracts = true },
        boats = {
            models = { 'dinghy', 'suntrap', 'tropic' },
            spawn = vector4(1297.82, 4209.61, 30.12, 253.5),
        },
    },

    paleto = {
        enabled = true,
        label = 'Paleto dock trader',
        ped = {
            model = 's_m_m_dockwork_01',
            coords = vector4(-278.21, 6638.13, 7.55, 45.0),
            scenario = 'WORLD_HUMAN_CLIPBOARD',
            talk = 'Talk to the dock trader',
        },
        blip = dockBlip,
        shop = { items = dockItems, priceMultiplier = 1.0, upgrades = true },
        fish = { buys = 'legal', priceMultiplier = 1.0, contracts = true },
        boats = {
            models = { 'dinghy', 'suntrap', 'tropic' },
            spawn = vector4(-289.2, 6637.96, 1.01, 45.5),
        },
    },

    smuggler = {
        enabled = true,
        label = 'Smuggler',
        blip = { label = 'Fish Smuggler', sprite = 68, color = 3, scale = 0.7 },
        ped = {
            model = 'g_m_m_chigoon_02',
            coords = vector4(3310.97, 5176.25, 19.61, 230.0),
            scenario = 'WORLD_HUMAN_SMOKING',
            talk = 'Talk quietly',
        },
        shop = { items = { 'fd_bait_chum' }, priceMultiplier = 1.0 },
        fish = { buys = 'protected', priceMultiplier = 1.2 },
    },
}

Config.LeaderboardSize = 10
Config.AnnounceRecords = true -- tells everyone when a player beats a server weight record
