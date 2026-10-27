local T = require("tests.t")
local App = require("src.app")
local Timer = require("src.timer")

local LEN = { focus = 25, short = 5, long = 15 }

return {
  test_chime_for = function()
    T.eq(App.chime_for({ { type = "focus_done", skipped = false } }), "long")
    T.eq(App.chime_for({ { type = "break_done", skipped = false } }), "short")
    T.eq(App.chime_for({ { type = "focus_done", skipped = false },
                         { type = "break_done", skipped = false } }), "short")
    T.eq(App.chime_for({ { type = "focus_done", skipped = true } }), nil)
    T.eq(App.chime_for({ { type = "began" } }), nil)
    T.eq(App.chime_for({}), nil)
  end,
  test_chime_for_ignores_a_skipped_last_event = function()
    T.eq(App.chime_for({ { type = "focus_done", skipped = false },
                         { type = "break_done", skipped = true } }), "long")
  end,
  test_needs_confirm = function()
    local idle = Timer.new(LEN)
    local busy = Timer.new(LEN)
    busy:enter(0)
    T.eq(App.needs_confirm("skip", idle, { on_exit = "pause" }), true)
    T.eq(App.needs_confirm("restart", idle, { on_exit = "pause" }), true)
    T.eq(App.needs_confirm("enter", busy, { on_exit = "end" }), false)
    T.eq(App.needs_confirm("exit", busy, { on_exit = "end" }), true)
    T.eq(App.needs_confirm("exit", idle, { on_exit = "end" }), false)
    T.eq(App.needs_confirm("exit", busy, { on_exit = "pause" }), false)
  end,
}
