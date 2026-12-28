-- Rules without natives or database calls, so they can be tested outside the game.
Logic = {}

function Logic.levelFor(experience)
    local level = 1
    for index, needed in ipairs(Config.Levels) do
        if experience >= needed then level = index end
    end
    return level
end

function Logic.zoneAt(x, y)
    for _, circle in ipairs(Config.Zones.fresh.circles) do
        if (x - circle.x) ^ 2 + (y - circle.y) ^ 2 <= circle.radius ^ 2 then return 'fresh' end
    end
    local mainland = Config.Zones.deep.mainland
    if x < mainland.minX or x > mainland.maxX or y < mainland.minY or y > mainland.maxY then return 'deep' end
    return 'coast'
end

function Logic.inHotspot(x, y, hotspot)
    return hotspot ~= nil and (x - hotspot.x) ^ 2 + (y - hotspot.y) ^ 2 <= hotspot.radius ^ 2
end

function Logic.isNight(hour)
    return hour >= 20 or hour < 6
end

local rarityIndex = {}
for index, name in ipairs(Config.RarityOrder) do rarityIndex[name] = index end

-- Every species that can bite, with its share of the odds. A rarity's weight is split between its species,
-- so adding fish to a rarity does not make that rarity more common.
function Logic.catchOdds(zone, bait, hour, extraLuck, storm)
    local candidates, perRarity = {}, {}
    for _, fish in ipairs(Config.Fish) do
        local inZone = false
        for _, name in ipairs(fish.zones) do inZone = inZone or name == zone end
        if inZone and (not fish.night or Logic.isNight(hour)) and (not fish.storm or storm) and (not fish.illegal or bait.illegal) then
            candidates[#candidates + 1] = { fish = fish }
            perRarity[fish.rarity] = (perRarity[fish.rarity] or 0) + 1
        end
    end
    local luck, total = bait.luck * (extraLuck or 1.0), 0
    for _, candidate in ipairs(candidates) do
        local rarity = candidate.fish.rarity
        candidate.weight = Config.Rarities[rarity].weight * luck ^ (rarityIndex[rarity] - 1) / perRarity[rarity]
        total = total + candidate.weight
    end
    return candidates, total
end

-- Decides what is on the hook: { kind = 'fish' | 'junk' | 'chest', item, label, strength, behaviour, fish?, weight?, trophy? }
-- extraLuck = hotspot, weather, time of day and food together. random() returns 0 up to 1.
function Logic.rollCatch(zone, bait, hour, extraLuck, random, storm)
    local roll = random() * 100
    if roll < Config.ChestChance then
        return { kind = 'chest', item = Config.ChestItem, label = 'Sunken chest', strength = 1.2, behaviour = 'steady' }
    end
    if roll < Config.ChestChance + Config.JunkChance / bait.luck then
        return { kind = 'junk', item = Config.Junk[math.floor(random() * #Config.Junk) + 1], label = 'Junk', strength = 0.4, behaviour = 'steady' }
    end

    return Logic.rollFish(zone, bait, hour, extraLuck, random, storm)
end

-- The same, but always a fish. Nets use this directly.
function Logic.rollFish(zone, bait, hour, extraLuck, random, storm)
    local candidates, total = Logic.catchOdds(zone, bait, hour, extraLuck, storm)
    local pick, chosen = random() * total, candidates[#candidates]
    for _, candidate in ipairs(candidates) do
        pick = pick - candidate.weight
        if pick < 0 then chosen = candidate break end
    end
    local fish = chosen.fish
    local size = random() ^ 2.5 -- small fish are common, big ones are not
    return {
        kind = 'fish', item = fish.item, label = fish.label, fish = fish, behaviour = fish.behaviour,
        weight = math.floor(fish.minWeight + (fish.maxWeight - fish.minWeight) * size),
        trophy = size >= Config.Trophy.fraction,
        strength = Config.Rarities[fish.rarity].strength * (0.85 + 0.3 * size),
    }
end

function Logic.experienceFor(caught)
    if caught.kind ~= 'fish' then return Config.JunkExperience end
    local experience = Config.Rarities[caught.fish.rarity].experience
    return math.floor(caught.trophy and experience * Config.Trophy.experience or experience)
end

-- ---------- market ----------

-- state = { factor, updatedAt } or nil, now in seconds
function Logic.marketFactor(state, now)
    if not state then return 1.0 end
    return math.min(1.0, state.factor + (now - state.updatedAt) / 60 * Config.Market.recoverPerMinute)
end

-- Total for selling amount fish one after another, and the price factor afterwards.
function Logic.quote(price, amount, factor, demandBonus)
    local total = 0
    for _ = 1, amount do
        total = total + math.max(1, math.floor(price * factor * demandBonus))
        factor = math.max(Config.Market.lowest, factor - Config.Market.dropPerFish)
    end
    return total, factor
end

-- ---------- contracts, nets and upgrades ----------

-- The day's orders: { { slot, item, label, amount, reward, experience }, ... }. The same day always gives the same orders.
function Logic.contractsFor(day)
    local contracts, seed = {}, day
    for slot, order in ipairs(Config.Contracts) do
        local choices = {}
        for _, fish in ipairs(Config.Fish) do
            if fish.rarity == order.rarity and not fish.illegal and not fish.storm then choices[#choices + 1] = fish end
        end
        seed = (seed * 1103515245 + 12345) % 2147483648
        local fish = choices[seed // 65536 % math.max(1, #choices) + 1]
        if fish then
            contracts[#contracts + 1] = {
                slot = slot, item = fish.item, label = fish.label, amount = order.amount,
                reward = math.floor(fish.price * order.amount * order.payMultiplier), experience = order.experience,
            }
        end
    end
    return contracts
end

function Logic.fishInNet(placedAt, now)
    return math.max(0, math.min(Config.Nets.maxFish, (now - placedAt) // (Config.Nets.minutesPerFish * 60)))
end

-- kind = 'reel' or 'line', step 0 = no upgrade yet
function Logic.upgradeBonus(kind, step)
    local entry = Config.Upgrades[kind].steps[step]
    return entry and entry.bonus or 1.0
end
