local T = require("tests.t")
local Lotus = require("src.scenes.koi.lotus")
local Scene = require("src.scenes.koi.scene")

-- Runs the transitions frame by frame for `secs` at `dt`; returns each
-- frame's shown stage (for a view stage of 0) and corner `i`'s glow.
local function run(tr, secs, dt, i)
    local stages, glows = {}, {}
    for _ = 1, math.floor(secs / dt + 0.5) do
        tr:update(dt)
        stages[#stages + 1], glows[#glows + 1] = tr:stage(0), tr:glow(i or 1)
    end
    return stages, glows
end

-- The first frame (counting from 1) whose value is v, or nil.
local function first(list, v)
    for k, x in ipairs(list) do if x == v then return k end end
end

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
  test_glow_fades_over_half_a_second = function()
    T.eq(Lotus.glow(0), 1)
    T.near(Lotus.glow(0.25), 0.5, 1e-6)
    T.eq(Lotus.glow(0.5), 0)
    T.eq(Lotus.glow(2), 0)
  end,
  test_closing_stage_steps_down_over_a_second = function()
    T.eq(Lotus.closing_stage(0), 3)
    T.eq(Lotus.closing_stage(0.24), 3)
    T.eq(Lotus.closing_stage(0.26), 2)
    T.eq(Lotus.closing_stage(0.51), 1)
    T.eq(Lotus.closing_stage(0.76), 0)
    T.eq(Lotus.closing_stage(5), 0)
  end,
  -- focus_done flashes the finished sprint's corner only, for about 0.5 s,
  -- at any frame rate.
  test_flash_lands_on_the_finished_corner = function()
    for _, dt in ipairs({ 1 / 30, 1 / 10 }) do
        local tr = Lotus.transitions()
        tr:event({ type = "focus_done", sprint = 2, skipped = false })
        T.eq(tr:glow(2), 1, "at once")
        for _, i in ipairs({ 1, 3, 4 }) do T.eq(tr:glow(i), 0, "corner " .. i) end
        local _, glows = run(tr, 1, dt, 2)
        T.ok(glows[1] > 0.7, "bright at first: " .. glows[1])
        local over = first(glows, 0)
        T.near(over * dt, 0.5, dt + 1e-6, "the flash's length")
        T.eq(tr.flash, nil, "the flash has ended")
        T.eq(tr:stage(3), 3, "the bloom itself is the view's")
    end
  end,
  -- A long break's end closes the lotuses from bloom to bud a stage at a
  -- time over about 1 s, then the view's stages show again.
  test_long_break_end_closes_all_four_over_a_second = function()
    for _, dt in ipairs({ 1 / 30, 1 / 10 }) do
        local tr = Lotus.transitions()
        tr:event({ type = "break_done", long = true, skipped = false })
        T.eq(tr:stage(0), 3, "still in bloom at first")
        local stages = run(tr, 1.5, dt)
        for k = 2, #stages do T.ok(stages[k] <= stages[k - 1], "never reopens") end
        for st = 2, 0, -1 do T.ok(first(stages, st), "passes stage " .. st) end
        T.near(first(stages, 0) * dt, 0.75, dt + 1e-6, "a bud by three quarters of a second")
        T.eq(tr.closing_age, nil, "the closing has ended")
        T.eq(tr:stage(0), 0)
        T.eq(tr:stage(2), 2, "a newly opening bud shows its own stage")
    end
  end,
  test_short_break_end_closes_nothing = function()
    local tr = Lotus.transitions()
    tr:event({ type = "break_done", long = false, skipped = false })
    T.eq(tr:stage(0), 0)
    T.eq(tr:stage(3), 3)
  end,
  test_restart_closes_at_once_and_cancels_both = function()
    local tr = Lotus.transitions()
    tr:event({ type = "focus_done", sprint = 3, skipped = false })
    tr:event({ type = "break_done", long = true, skipped = false })
    tr:update(0.1)
    tr:event({ type = "focus_done", sprint = 1, skipped = true })
    tr:event({ type = "restarted" })
    T.eq(tr:stage(0), 0, "closed at once")
    for i = 1, 4 do T.eq(tr:glow(i), 0, "no flash on corner " .. i) end
    T.eq(tr.flash, nil)
    T.eq(tr.closing_age, nil)
  end,
  -- Both events in one go (sprint 4 ends and the long break has passed):
  -- the lotuses close, with no flash.
  test_burst_of_focus_and_long_break_end_leaves_the_closing = function()
    local tr = Lotus.transitions()
    tr:event({ type = "focus_done", sprint = 4, skipped = false })
    tr:event({ type = "break_done", long = true, skipped = false })
    T.eq(tr:glow(4), 0)
    T.eq(tr:stage(0), 3)
    run(tr, 1.1, 1 / 30)
    T.eq(tr:stage(0), 0)
  end,
  -- The scene hands timer events to its transitions.
  test_scene_event_drives_the_transitions = function()
    local scene = setmetatable({ blooms = Lotus.transitions() }, Scene)
    scene:event({ type = "focus_done", sprint = 3, skipped = false }, {})
    T.eq(scene.blooms:glow(3), 1)
    scene:event({ type = "break_done", long = true, skipped = false }, {})
    T.eq(scene.blooms:stage(0), 3)
    scene:event({ type = "restarted" }, {})
    T.eq(scene.blooms:stage(0), 0)
  end,
}
