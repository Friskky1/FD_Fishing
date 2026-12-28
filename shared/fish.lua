-- Species and rarities.

-- weight = how common, experience = XP per catch, strength = how hard the fight is
Config.RarityOrder = { 'common', 'uncommon', 'rare', 'epic', 'legendary' }
Config.Rarities = {
    common = { label = 'Common', weight = 60.0, experience = 10, strength = 0.8 },
    uncommon = { label = 'Uncommon', weight = 26.0, experience = 20, strength = 1.15 },
    rare = { label = 'Rare', weight = 10.0, experience = 45, strength = 1.6 },
    epic = { label = 'Epic', weight = 3.4, experience = 110, strength = 2.2 },
    legendary = { label = 'Legendary', weight = 0.6, experience = 300, strength = 2.8 },
}

-- item = inventory item, minWeight / maxWeight in grams, price in cash (black money for illegal species)
-- behaviour = how it fights: 'steady', 'runner' (long runs), 'jerker' (short sharp pulls), 'brawler' (rarely rests)
-- night = only bites between 20:00 and 06:00, storm = only bites in a thunderstorm, illegal = needs illegal bait
Config.Fish = {
    -- fresh water
    { item = 'fd_fish_bluegill', label = 'Bluegill', rarity = 'common', zones = { 'fresh' }, minWeight = 80, maxWeight = 900, price = 14, behaviour = 'jerker' },
    { item = 'fd_fish_carp', label = 'Carp', rarity = 'common', zones = { 'fresh' }, minWeight = 1000, maxWeight = 14000, price = 18, behaviour = 'steady' },
    { item = 'fd_fish_trout', label = 'Rainbow trout', rarity = 'uncommon', zones = { 'fresh' }, minWeight = 400, maxWeight = 7500, price = 34, behaviour = 'jerker' },
    { item = 'fd_fish_bass', label = 'Largemouth bass', rarity = 'uncommon', zones = { 'fresh' }, minWeight = 500, maxWeight = 6500, price = 38, behaviour = 'runner' },
    { item = 'fd_fish_catfish', label = 'Channel catfish', rarity = 'rare', zones = { 'fresh' }, minWeight = 1500, maxWeight = 22000, price = 85, behaviour = 'steady', night = true },
    { item = 'fd_fish_pike', label = 'Northern pike', rarity = 'rare', zones = { 'fresh' }, minWeight = 1200, maxWeight = 16000, price = 80, behaviour = 'runner' },
    { item = 'fd_fish_sturgeon', label = 'White sturgeon', rarity = 'epic', zones = { 'fresh' }, minWeight = 15000, maxWeight = 180000, price = 260, behaviour = 'brawler' },
    { item = 'fd_fish_burbot', label = 'Burbot', rarity = 'rare', zones = { 'fresh' }, minWeight = 800, maxWeight = 9000, price = 150, behaviour = 'brawler', storm = true },
    -- coast
    { item = 'fd_fish_mackerel', label = 'Mackerel', rarity = 'common', zones = { 'coast', 'deep' }, minWeight = 200, maxWeight = 1800, price = 16, behaviour = 'jerker' },
    { item = 'fd_fish_bream', label = 'Sea bream', rarity = 'common', zones = { 'coast' }, minWeight = 300, maxWeight = 4000, price = 19, behaviour = 'steady' },
    { item = 'fd_fish_flounder', label = 'Flounder', rarity = 'uncommon', zones = { 'coast' }, minWeight = 400, maxWeight = 6000, price = 36, behaviour = 'steady' },
    { item = 'fd_fish_snapper', label = 'Red snapper', rarity = 'uncommon', zones = { 'coast', 'deep' }, minWeight = 800, maxWeight = 12000, price = 44, behaviour = 'runner' },
    { item = 'fd_fish_barracuda', label = 'Barracuda', rarity = 'rare', zones = { 'coast' }, minWeight = 2000, maxWeight = 25000, price = 95, behaviour = 'runner' },
    { item = 'fd_fish_moray', label = 'Moray eel', rarity = 'rare', zones = { 'coast' }, minWeight = 1000, maxWeight = 15000, price = 105, behaviour = 'brawler', night = true },
    { item = 'fd_fish_halibut', label = 'Giant halibut', rarity = 'epic', zones = { 'coast' }, minWeight = 12000, maxWeight = 190000, price = 285, behaviour = 'steady' },
    { item = 'fd_fish_tarpon', label = 'Silver tarpon', rarity = 'epic', zones = { 'coast' }, minWeight = 15000, maxWeight = 130000, price = 480, behaviour = 'jerker', storm = true },
    -- deep sea
    { item = 'fd_fish_tuna', label = 'Yellowfin tuna', rarity = 'uncommon', zones = { 'deep' }, minWeight = 8000, maxWeight = 120000, price = 75, behaviour = 'runner' },
    { item = 'fd_fish_mahi', label = 'Mahi-mahi', rarity = 'uncommon', zones = { 'deep' }, minWeight = 4000, maxWeight = 32000, price = 70, behaviour = 'jerker' },
    { item = 'fd_fish_swordfish', label = 'Swordfish', rarity = 'rare', zones = { 'deep' }, minWeight = 30000, maxWeight = 400000, price = 190, behaviour = 'runner' },
    { item = 'fd_fish_marlin', label = 'Blue marlin', rarity = 'epic', zones = { 'deep' }, minWeight = 60000, maxWeight = 600000, price = 420, behaviour = 'brawler' },
    { item = 'fd_fish_coelacanth', label = 'Coelacanth', rarity = 'legendary', zones = { 'deep' }, minWeight = 20000, maxWeight = 90000, price = 1500, behaviour = 'brawler', night = true },
    { item = 'fd_fish_oarfish', label = 'Oarfish', rarity = 'legendary', zones = { 'deep' }, minWeight = 30000, maxWeight = 270000, price = 2100, behaviour = 'runner', storm = true },
    -- protected species
    { item = 'fd_fish_ray', label = 'Manta ray', rarity = 'rare', zones = { 'coast', 'deep' }, minWeight = 40000, maxWeight = 900000, price = 450, behaviour = 'steady', illegal = true },
    { item = 'fd_fish_turtle', label = 'Sea turtle', rarity = 'rare', zones = { 'coast', 'deep' }, minWeight = 30000, maxWeight = 180000, price = 520, behaviour = 'steady', illegal = true },
    { item = 'fd_fish_hammerhead', label = 'Hammerhead shark', rarity = 'epic', zones = { 'deep' }, minWeight = 60000, maxWeight = 450000, price = 1100, behaviour = 'brawler', illegal = true },
}
