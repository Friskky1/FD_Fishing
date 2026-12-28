CREATE TABLE IF NOT EXISTS `fd_fishing_profiles` (
    `citizenid` VARCHAR(50) NOT NULL,
    `name` VARCHAR(50) NOT NULL DEFAULT '',
    `xp` INT NOT NULL DEFAULT 0,
    `catches` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`citizenid`),
    KEY `xp` (`xp`)
);

-- one row per player and species, weights in grams (no semicolons in comments: database.lua splits this file on them)
CREATE TABLE IF NOT EXISTS `fd_fishing_log` (
    `citizenid` VARCHAR(50) NOT NULL,
    `fish` VARCHAR(50) NOT NULL,
    `amount` INT NOT NULL DEFAULT 0,
    `best_weight` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`citizenid`, `fish`),
    KEY `fish_weight` (`fish`, `best_weight`)
);

CREATE TABLE IF NOT EXISTS `fd_fishing_upgrades` (
    `citizenid` VARCHAR(50) NOT NULL,
    `reel` INT NOT NULL DEFAULT 0,
    `line` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`citizenid`)
);

CREATE TABLE IF NOT EXISTS `fd_fishing_market` (
    `fish` VARCHAR(50) NOT NULL,
    `factor` DOUBLE NOT NULL,
    `updated_at` INT NOT NULL,
    PRIMARY KEY (`fish`)
);

-- one row per finished contract, day is the date as YYYYMMDD
CREATE TABLE IF NOT EXISTS `fd_fishing_contracts` (
    `citizenid` VARCHAR(50) NOT NULL,
    `day` INT NOT NULL,
    `slot` INT NOT NULL,
    PRIMARY KEY (`citizenid`, `day`, `slot`)
);

CREATE TABLE IF NOT EXISTS `fd_fishing_nets` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `citizenid` VARCHAR(50) NOT NULL,
    `x` DOUBLE NOT NULL,
    `y` DOUBLE NOT NULL,
    `z` DOUBLE NOT NULL,
    `placed_at` INT NOT NULL,
    PRIMARY KEY (`id`),
    KEY `citizenid` (`citizenid`)
);
