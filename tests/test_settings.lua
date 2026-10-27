local T = require("tests.t")
local Settings = require("src.settings")

local function fake(init)
    local c = { store = init or {}, saved = 0 }
    function c.get(k) return c.store[k] end
    function c.set(k, v) c.store[k] = v end
    function c.save() c.saved = c.saved + 1 end
    return c
end

local function fake_sys()
    local s = { calls = {} }
    function s.addMenuOption(label, options, current, cb)
        s.calls[#s.calls + 1] = { label = label, options = options, current = current, cb = cb }
    end
    return s
end

local function same(a, b)
    for _, k in ipairs({ "focus", "short", "long", "on_exit" }) do T.eq(a[k], b[k], k) end
end

return {
  test_config_holds_strings = function()
    local c = fake{}
    Settings.save(c, { focus = 30, short = 5, long = 15, on_exit = "pause" })
    T.eq(c.store.focus_min, "30")
    same(Settings.load(c), { focus = 30, short = 5, long = 15, on_exit = "pause" })
  end,
  test_defaults_when_empty = function()
    same(Settings.load(fake{}), { focus = 25, short = 5, long = 15, on_exit = "end" })
  end,
  test_bad_values_fall_back_per_key = function()
    same(Settings.load(fake{ focus_min = 26, short_min = "x", long_min = 60, on_exit = "nap" }),
      { focus = 25, short = 5, long = 60, on_exit = "end" })
  end,
  test_save_round_trip = function()
    local c = fake{}
    local s = { focus = 50, short = 10, long = 30, on_exit = "pause" }
    Settings.save(c, s)
    T.eq(c.saved, 1)
    same(Settings.load(c), s)
  end,
  test_lengths = function()
    local l = Settings.lengths({ focus = 50, short = 10, long = 30, on_exit = "pause" })
    T.eq(l.focus, 50); T.eq(l.short, 10); T.eq(l.long, 30)
  end,
  test_register_rows_in_order = function()
    local sys = fake_sys()
    T.eq(Settings.register(sys, Settings.load(fake{}), function() end), true)
    local labels = {}
    for i, c in ipairs(sys.calls) do labels[i] = c.label end
    T.eq(table.concat(labels, ","), "Focus,Short break,Long break,On exit")
    T.eq(sys.calls[1].options[1], "10 min"); T.eq(#sys.calls[1].options, 13)
    T.eq(sys.calls[1].current, "25 min")
    T.eq(sys.calls[4].options[1], "End session"); T.eq(sys.calls[4].options[2], "Pause")
    T.eq(#sys.calls[4].options, 2); T.eq(sys.calls[4].current, "End session")
  end,
  test_register_callback_parses = function()
    local sys, got = fake_sys(), {}
    Settings.register(sys, Settings.load(fake{}), function(k, v) got[#got + 1] = { k, v } end)
    sys.calls[1].cb("30 min", 5)
    sys.calls[4].cb("Pause", 2)
    T.eq(got[1][1], "focus"); T.eq(got[1][2], 30)
    T.eq(got[2][1], "on_exit"); T.eq(got[2][2], "pause")
  end,
  test_register_without_addMenuOption = function()
    T.eq(Settings.register({}, Settings.load(fake{}), function() end), false)
  end,
  test_short_break_options = function()
    local sys = fake_sys()
    Settings.register(sys, Settings.load(fake{}), function() end)
    local o = sys.calls[2].options
    T.eq(#o, 8)
    T.eq(table.concat(o, ","), "3 min,4 min,5 min,6 min,7 min,8 min,10 min,15 min")
    T.eq(sys.calls[2].current, "5 min")
  end,
  -- A hand-edited "30.0" is 30 minutes, kept as the list's integer 30: a
  -- float length would break the integer timer.
  test_loaded_lengths_are_the_lists_integers = function()
    local s = Settings.load(fake{ focus_min = "30.0", short_min = "5.0", long_min = "1.5e1" })
    T.eq(s.focus, 30); T.eq(math.type(s.focus), "integer")
    T.eq(s.short, 5); T.eq(math.type(s.short), "integer")
    T.eq(s.long, 15); T.eq(math.type(s.long), "integer")
    T.eq(math.type(Settings.load(fake{}).focus), "integer", "the default too")
  end,
  test_short_break_4_is_valid = function()
    T.eq(Settings.load(fake{ short_min = 4 }).short, 4)
  end,
}
