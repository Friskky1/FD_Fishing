-- Turns the hour and the weather into fishing conditions, for the server's rolls and the sonar screen.
Conditions = {}

-- weather = a key of Config.Weather, anything else counts as normal weather
function Conditions.at(hour, weather)
    local sky = Config.Weather[weather] or Config.Weather.CLEAR
    local part = { label = 'Day', speed = 1.0, luck = 1.0 }
    for _, entry in ipairs(Config.DayParts) do
        local inside = hour >= entry.from and hour < entry.to
        if entry.from > entry.to then inside = hour >= entry.from or hour < entry.to end -- runs past midnight
        if inside then part = entry break end
    end
    return {
        weather = sky.label, time = part.label, storm = sky.storm or false,
        speed = sky.speed * part.speed, luck = sky.luck * part.luck,
    }
end
