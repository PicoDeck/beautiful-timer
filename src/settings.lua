-- Settings rows, persistence and the system-menu registration.

local Settings = {}

local function minutes_row(key, label, mins, default)
    local choices = {}
    for i, n in ipairs(mins) do choices[i] = n .. " min" end
    return { key = key, label = label, choices = choices, values = mins, default = default }
end

Settings.ROWS = {
    minutes_row("focus", "Focus", { 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 75, 90 }, 25),
    minutes_row("short", "Short break", { 3, 4, 5, 6, 7, 8, 10, 15 }, 5),
    minutes_row("long", "Long break", { 10, 15, 20, 25, 30, 45, 60 }, 15),
    { key = "on_exit", label = "On exit", choices = { "End session", "Pause" },
      values = { "end", "pause" }, default = "end" },
}

local CONFIG_KEY = { focus = "focus_min", short = "short_min", long = "long_min", on_exit = "on_exit" }

local function index_of(row, value)
    for i, v in ipairs(row.values) do
        if v == value then return i end
    end
end

function Settings.load(config)
    local s = {}
    for _, row in ipairs(Settings.ROWS) do
        local v = config.get(CONFIG_KEY[row.key])
        -- picocalc.config holds strings only: "30" is 30 minutes.
        if row.key ~= "on_exit" then v = tonumber(v) end
        -- Keep the list's own value: a hand-edited "30.0" is the integer 30.
        local i = index_of(row, v)
        s[row.key] = i and row.values[i] or row.default
    end
    return s
end

function Settings.save(config, s)
    for _, row in ipairs(Settings.ROWS) do
        config.set(CONFIG_KEY[row.key], tostring(s[row.key]))
    end
    config.save()
end

function Settings.lengths(s)
    return { focus = s.focus, short = s.short, long = s.long }
end

function Settings.register(sys, s, on_change)
    if not sys.addMenuOption then return false end
    for _, row in ipairs(Settings.ROWS) do
        local current = row.choices[index_of(row, s[row.key]) or index_of(row, row.default)]
        sys.addMenuOption(row.label, row.choices, current, function(_, index)
            on_change(row.key, row.values[index])
        end)
    end
    return true
end

return Settings
