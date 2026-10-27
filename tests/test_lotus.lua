local T = require("tests.t")
local Lotus = require("src.scenes.koi.lotus")

return {
  test_stage_thresholds = function()
    T.eq(Lotus.stage(0), 0)
    T.eq(Lotus.stage(0.34), 1)
    T.eq(Lotus.stage(0.67), 2)
    T.eq(Lotus.stage(1), 2)
  end,
  test_stage_just_below_thresholds = function()
    T.eq(Lotus.stage(0.33), 0)
    T.eq(Lotus.stage(0.66), 1)
  end,
  test_corner_stage = function()
    -- sprint 3 a little past half way: corners 1-2 bloomed, 3 opening, 4 a bud
    local v = { phase = "focus", sprint = 3, bloomed = 2, progress = 0.544 }
    T.eq(Lotus.corner_stage(v, 1), 3)
    T.eq(Lotus.corner_stage(v, 2), 3)
    T.eq(Lotus.corner_stage(v, 3), 1)
    T.eq(Lotus.corner_stage(v, 4), 0)
  end,
  test_corner_stage_outside_focus = function()
    -- a break's progress opens nothing; waiting shows only the blooms
    local short = { phase = "short", sprint = 3, bloomed = 3, progress = 0.9 }
    T.eq(Lotus.corner_stage(short, 3), 3)
    T.eq(Lotus.corner_stage(short, 4), 0)
    local waiting = { phase = "waiting", sprint = 4, bloomed = 3, progress = 0 }
    T.eq(Lotus.corner_stage(waiting, 4), 0)
    local long = { phase = "long", sprint = 4, bloomed = 4, progress = 0.5 }
    for i = 1, 4 do T.eq(Lotus.corner_stage(long, i), 3) end
  end,
}
