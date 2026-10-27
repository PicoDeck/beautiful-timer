local T = require("tests.t")
local Keys = require("src.keys")
local BTN = { ENTER = 1, ESC = 2 }

return {
  test_action_for = function()
    T.eq(Keys.action_for({ type = "down", button = 1 }, BTN), "enter")
    T.eq(Keys.action_for({ type = "down", button = 2 }, BTN), "exit")
    T.eq(Keys.action_for({ type = "down", key = 115 }, BTN), "skip")
    T.eq(Keys.action_for({ type = "down", key = 83 }, BTN), "skip")
    T.eq(Keys.action_for({ type = "down", key = 114 }, BTN), "restart")
    T.eq(Keys.action_for({ type = "down", key = 82 }, BTN), "restart")
    T.eq(Keys.action_for({ type = "up", button = 1 }, BTN), nil)
    T.eq(Keys.action_for({ type = "up", key = 115 }, BTN), nil)
    T.eq(Keys.action_for({ type = "char", key = 115 }, BTN), nil)
    T.eq(Keys.action_for({ type = "down", key = 120 }, BTN), nil)
  end,
  test_repeat_events_are_ignored = function()
    T.eq(Keys.action_for({ type = "down", key = 115, ["repeat"] = true }, BTN), nil)
    T.eq(Keys.action_for({ type = "down", button = 1, ["repeat"] = true }, BTN), nil)
  end,
  -- The real keyboard repeats a held letter or Enter as plain downs (no
  -- repeat flag, no up between) every 100 ms; only the release sends up.
  test_filter_held_s_is_one_press = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), nil)
  end,
  test_filter_press_release_press_is_two = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
    T.eq(f:action_for({ type = "up", key = 115 }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
  end,
  test_filter_s_and_shifted_s_are_one_key = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "down", key = 83 }, BTN), "skip")
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), nil)
    T.eq(f:action_for({ type = "up", key = 115 }, BTN), nil)   -- Shift came up first
    T.eq(f:action_for({ type = "down", key = 83 }, BTN), "skip")
    T.eq(f:action_for({ type = "down", key = 114 }, BTN), "restart")
    T.eq(f:action_for({ type = "down", key = 82 }, BTN), nil)
    T.eq(f:action_for({ type = "up", key = 82 }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 114 }, BTN), "restart")
  end,
  test_filter_held_enter_is_one_press = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "down", key = 10, button = 1 }, BTN), "enter")
    for _ = 1, 10 do T.eq(f:action_for({ type = "down", key = 10, button = 1 }, BTN), nil) end
    T.eq(f:action_for({ type = "up", key = 10, button = 1 }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 10, button = 1 }, BTN), "enter")
  end,
  test_filter_held_keys_are_separate = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
    T.eq(f:action_for({ type = "down", button = 1 }, BTN), "enter")
    T.eq(f:action_for({ type = "down", button = 2 }, BTN), "exit")
    T.eq(f:action_for({ type = "up", key = 115 }, BTN), nil)
    T.eq(f:action_for({ type = "down", button = 1 }, BTN), nil, "Enter still held")
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
  end,
  test_filter_up_never_seen_down_is_harmless = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "up", key = 115 }, BTN), nil)
    T.eq(f:action_for({ type = "up", button = 2 }, BTN), nil)
    T.eq(f:action_for({ type = "up", key = 120 }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
    T.eq(f:action_for({ type = "down", button = 2 }, BTN), "exit")
  end,
  test_filter_ignores_flagged_repeats_and_other_keys = function()
    local f = Keys.new_filter()
    T.eq(f:action_for({ type = "down", key = 115, ["repeat"] = true }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 115 }, BTN), "skip")
    T.eq(f:action_for({ type = "char", key = 115, char = "s" }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 120 }, BTN), nil)
    T.eq(f:action_for({ type = "down", key = 120 }, BTN), nil)
  end,
  test_confirm_needs_second_press_in_window = function()
    local c = Keys.new(2000)
    T.eq(c:press("skip", 0, true), false)
    T.eq(c:armed(100), "skip")
    T.eq(c:press("skip", 1500, true), true)
    T.eq(c:armed(1600), nil)
  end,
  test_confirm_window_expires = function()
    local c = Keys.new(2000)
    T.eq(c:press("skip", 0, true), false)
    T.eq(c:press("skip", 2500, true), false)
    T.eq(c:armed(2600), "skip")
  end,
  test_other_action_rearms = function()
    local c = Keys.new(2000)
    c:press("skip", 0, true)
    T.eq(c:press("restart", 100, true), false)
    T.eq(c:armed(200), "restart")
  end,
  test_no_confirm_acts_at_once = function()
    T.eq(Keys.new(2000):press("exit", 0, false), true)
  end,
  test_cancel = function()
    local c = Keys.new(2000)
    c:press("skip", 0, true); c:cancel()
    T.eq(c:armed(10), nil)
  end,
  test_hints = function()
    T.eq(Keys.HINT.skip, "press S again to skip")
    T.eq(Keys.HINT.restart, "press R again to restart")
    T.eq(Keys.HINT.exit, "press ESC again to end the session")
  end,
}
