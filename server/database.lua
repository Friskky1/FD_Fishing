-- Every database query used by FD_Fishing lives here.
-- Change table/column names or swap oxmysql for your own DB layer; keep the function names and return shapes.
-- Table setup: sql/install.sql (also run automatically on start)

Database = {}

local tablesReady, readyCallback = false, nil

-- Runs callback once, as soon as the tables exist.
function Database.OnReady(callback)
    if tablesReady then return callback() end
    readyCallback = callback
end

MySQL.ready(function()
    -- one query per statement: oxmysql may not allow several in one call
    for statement in LoadResourceFile(GetCurrentResourceName(), 'sql/install.sql'):gmatch('[^;]+') do
        if statement:find('%S') then MySQL.query.await(statement) end
    end
    tablesReady = true
    if readyCallback then readyCallback() end
end)

-- Returns { citizenid, name, xp, catches }, creating the player's row the first time.
function Database.GetProfile(citizenid, name)
    MySQL.insert.await('INSERT INTO fd_fishing_profiles (citizenid, name) VALUES (?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name)', { citizenid, name })
    return MySQL.single.await('SELECT citizenid, name, xp, catches FROM fd_fishing_profiles WHERE citizenid = ?', { citizenid })
end

-- Adds XP and catches in one atomic query.
function Database.AddExperience(citizenid, experience, catches)
    MySQL.update.await('UPDATE fd_fishing_profiles SET xp = xp + ?, catches = catches + ? WHERE citizenid = ?', { experience, catches, citizenid })
end

function Database.SetExperience(citizenid, experience)
    MySQL.update.await('UPDATE fd_fishing_profiles SET xp = ? WHERE citizenid = ?', { experience, citizenid })
end

-- Records a landed fish. weight is in grams.
function Database.AddCatch(citizenid, fish, weight)
    MySQL.insert.await([[
        INSERT INTO fd_fishing_log (citizenid, fish, amount, best_weight) VALUES (?, ?, 1, ?)
        ON DUPLICATE KEY UPDATE amount = amount + 1, best_weight = GREATEST(best_weight, VALUES(best_weight))
    ]], { citizenid, fish, weight })
end

-- The player's log: { { fish, amount, best_weight }, ... }
function Database.GetLog(citizenid)
    return MySQL.query.await('SELECT fish, amount, best_weight FROM fd_fishing_log WHERE citizenid = ?', { citizenid }) or {}
end

-- The heaviest catch of one species on the server in grams, or nil.
function Database.GetRecordWeight(fish)
    return tonumber(MySQL.scalar.await('SELECT MAX(best_weight) FROM fd_fishing_log WHERE fish = ?', { fish }))
end

-- Heaviest catch of every species: { { fish, weight, name }, ... } (a tie can return the species twice)
function Database.GetRecords()
    return MySQL.query.await([[
        SELECT log.fish, log.best_weight AS weight, profile.name
        FROM fd_fishing_log log
        JOIN (SELECT fish, MAX(best_weight) AS best FROM fd_fishing_log GROUP BY fish) top ON top.fish = log.fish AND top.best = log.best_weight
        JOIN fd_fishing_profiles profile ON profile.citizenid = log.citizenid
    ]]) or {}
end

-- Top players by XP: { { citizenid, name, xp, catches }, ... }
function Database.GetLeaderboard(limit)
    return MySQL.query.await('SELECT citizenid, name, xp, catches FROM fd_fishing_profiles WHERE xp > 0 ORDER BY xp DESC LIMIT ?', { limit }) or {}
end

-- Tackle upgrade levels: { reel, line }, 0 = none
function Database.GetUpgrades(citizenid)
    return MySQL.single.await('SELECT reel, line FROM fd_fishing_upgrades WHERE citizenid = ?', { citizenid }) or { reel = 0, line = 0 }
end

function Database.SaveUpgrades(citizenid, reel, line)
    MySQL.insert.await('INSERT INTO fd_fishing_upgrades (citizenid, reel, line) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE reel = VALUES(reel), line = VALUES(line)', { citizenid, reel, line })
end

-- Saved market prices: { { fish, factor, updated_at }, ... }
function Database.GetMarket()
    return MySQL.query.await('SELECT fish, factor, updated_at FROM fd_fishing_market') or {}
end

function Database.SaveMarketPrice(fish, factor, updatedAt)
    MySQL.insert.await('INSERT INTO fd_fishing_market (fish, factor, updated_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE factor = VALUES(factor), updated_at = VALUES(updated_at)', { fish, factor, updatedAt })
end

-- Finished contract slots of one day: { { slot }, ... }
function Database.GetFinishedContracts(citizenid, day)
    return MySQL.query.await('SELECT slot FROM fd_fishing_contracts WHERE citizenid = ? AND day = ?', { citizenid, day }) or {}
end

-- true when this call finished it, false when it was already finished
function Database.FinishContract(citizenid, day, slot)
    return MySQL.update.await('INSERT IGNORE INTO fd_fishing_contracts (citizenid, day, slot) VALUES (?, ?, ?)', { citizenid, day, slot }) == 1
end

function Database.DeleteOldContracts(today)
    MySQL.update.await('DELETE FROM fd_fishing_contracts WHERE day < ?', { today })
end

-- The player's nets: { { id, x, y, z, placed_at }, ... }
function Database.GetNets(citizenid)
    return MySQL.query.await('SELECT id, x, y, z, placed_at FROM fd_fishing_nets WHERE citizenid = ?', { citizenid }) or {}
end

-- Returns the new net's id.
function Database.AddNet(citizenid, x, y, z, placedAt)
    return MySQL.insert.await('INSERT INTO fd_fishing_nets (citizenid, x, y, z, placed_at) VALUES (?, ?, ?, ?, ?)', { citizenid, x, y, z, placedAt })
end

-- true when the net was still there
function Database.RemoveNet(id, citizenid)
    return MySQL.update.await('DELETE FROM fd_fishing_nets WHERE id = ? AND citizenid = ?', { id, citizenid }) == 1
end
