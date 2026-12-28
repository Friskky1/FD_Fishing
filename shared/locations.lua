-- Waters and hotspots. Traders are in config.lua.

-- Which water a cast lands in. Fresh water is every circle below, deep sea is everything outside the
-- mainland box, and all other water is coast. level = fishing level needed there.
Config.Zones = {
    fresh = {
        label = 'Fresh water', level = 1,
        circles = {
            { x = 150.0, y = 4050.0, radius = 650.0 },    -- Alamo Sea, west
            { x = 1050.0, y = 4100.0, radius = 700.0 },   -- Alamo Sea, middle
            { x = 1950.0, y = 4300.0, radius = 700.0 },   -- Alamo Sea, east
            { x = -900.0, y = 4400.0, radius = 700.0 },   -- Cassidy Creek
            { x = -1500.0, y = 2650.0, radius = 700.0 },  -- Zancudo River
            { x = 1900.0, y = 150.0, radius = 400.0 },    -- Land Act Reservoir
            { x = 20.0, y = 830.0, radius = 350.0 },      -- Vinewood Lake
            { x = 1080.0, y = -640.0, radius = 180.0 },   -- Mirror Park
        },
    },
    coast = { label = 'Coastal waters', level = 1 },
    deep = {
        label = 'Deep sea', level = 4,
        mainland = { minX = -3700.0, maxX = 4300.0, minY = -3900.0, maxY = 7700.0 },
    },
}

-- Places the feeding hotspot can move to. Put them on open water.
Config.HotspotLocations = {
    { label = 'Alamo Sea', x = 1050.0, y = 4050.0, radius = 220.0 },
    { label = 'Pacific Bluffs reef', x = -2838.8, y = -376.1, radius = 180.0 },
    { label = 'Chumash shelf', x = -3367.2, y = 1617.9, radius = 180.0 },
    { label = 'Palomino drop-off', x = 3002.5, y = -1538.3, radius = 180.0 },
    { label = 'San Chianski trench', x = 4550.0, y = 3400.0, radius = 350.0 },
    { label = 'Western deep', x = -4100.0, y = -900.0, radius = 350.0 },
    { label = 'Northern deep', x = 300.0, y = 8050.0, radius = 350.0 },
}
