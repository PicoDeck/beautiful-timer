local T = require("tests.t")
local Timer = require("src.timer")
local MIN = 60000
local L = { focus = 25, short = 5, long = 15 }
local function types(evs) local o = {} for i, e in ipairs(evs) do o[i] = e.type end return table.concat(o, ",") end

return {
  test_starts_waiting_for_sprint_1 = function()
    local t = Timer.new(L); local v = t:view(0)
    T.eq(v.phase, "waiting"); T.eq(v.sprint, 1); T.eq(v.bloomed, 0); T.eq(v.remaining_ms, 25 * MIN); T.eq(t:in_progress(), false)
  end,
  test_enter_begins_then_pauses_then_resumes = function()
    local t = Timer.new(L)
    T.eq(types(t:enter(1000)), "began")
    T.eq(t:view(1000 + 60000).remaining_ms, 24 * MIN)
    T.eq(types(t:enter(61000)), "paused")
    T.eq(t:view(999999).remaining_ms, 24 * MIN, "paused time does not run")
    T.eq(types(t:enter(999999)), "resumed")
    T.eq(t:view(999999 + MIN).remaining_ms, 23 * MIN)
  end,
  test_full_cycle = function()
    local t, now = Timer.new(L), 0
    for k = 1, 4 do
      t:enter(now); now = now + 25 * MIN
      local evs = t:update(now)
      T.eq(evs[1].type, "focus_done"); T.eq(evs[1].sprint, k); T.eq(evs[1].skipped, false)
      local v = t:view(now); T.eq(v.bloomed, k)
      T.eq(v.phase, k < 4 and "short" or "long")
      now = now + (k < 4 and 5 or 15) * MIN
      evs = t:update(now)
      T.eq(evs[1].type, "break_done"); T.eq(evs[1].long, k == 4)
      v = t:view(now); T.eq(v.phase, "waiting")
      T.eq(v.sprint, k < 4 and k + 1 or 1); T.eq(v.bloomed, k < 4 and k or 0)
    end
    T.eq(t:in_progress(), false)
  end,
  test_gap_crosses_focus_and_break = function()
    local t = Timer.new(L); t:enter(0)
    local evs = t:update(40 * MIN)              -- focus ended at 25, break at 30
    T.eq(types(evs), "focus_done,break_done")
    local v = t:view(40 * MIN); T.eq(v.phase, "waiting"); T.eq(v.sprint, 2)
  end,
  test_break_starts_when_focus_ended_not_now = function()
    local t = Timer.new(L); t:enter(0); t:update(27 * MIN)
    T.eq(t:view(27 * MIN).remaining_ms, 3 * MIN)
  end,
  test_skip = function()
    local t = Timer.new(L)
    T.eq(#t:skip(0), 0, "nothing to skip while waiting")
    t:enter(0)
    local evs = t:skip(MIN); T.eq(evs[1].type, "focus_done"); T.eq(evs[1].skipped, true)
    local v = t:view(MIN); T.eq(v.phase, "short"); T.eq(v.bloomed, 1); T.eq(v.remaining_ms, 5 * MIN)
    evs = t:skip(2 * MIN); T.eq(evs[1].type, "break_done"); T.eq(evs[1].skipped, true)
    T.eq(t:view(2 * MIN).phase, "waiting")
  end,
  test_skip_while_paused_runs_the_break = function()
    local t = Timer.new(L); t:enter(0); t:enter(MIN); t:skip(2 * MIN)
    local v = t:view(3 * MIN); T.eq(v.paused, false); T.eq(v.remaining_ms, 4 * MIN)
  end,
  test_restart = function()
    local t = Timer.new(L); t:enter(0); t:update(30 * MIN); t:enter(30 * MIN)
    T.eq(types(t:restart(31 * MIN)), "restarted")
    local v = t:view(31 * MIN); T.eq(v.phase, "waiting"); T.eq(v.sprint, 1); T.eq(v.bloomed, 0)
  end,
  test_lengths_apply_from_the_next_phase = function()
    local t = Timer.new(L); t:enter(0)
    t:set_lengths({ focus = 50, short = 10, long = 30 })
    T.eq(t:view(0).remaining_ms, 25 * MIN, "running focus unchanged")
    t:update(25 * MIN); T.eq(t:view(25 * MIN).remaining_ms, 10 * MIN, "break uses the new length")
  end,
  test_waiting_shows_new_focus_length_at_once = function()
    local t = Timer.new(L); t:set_lengths({ focus = 50, short = 5, long = 15 })
    T.eq(t:view(0).remaining_ms, 50 * MIN)
  end,
  test_in_progress = function()
    local t = Timer.new(L); t:enter(0); T.eq(t:in_progress(), true)
    t:update(30 * MIN); T.eq(t:in_progress(), true, "waiting for sprint 2 is still a session")
  end,
  test_snapshot_restore_comes_back_paused = function()
    local t = Timer.new(L); t:enter(0); t:update(30 * MIN); t:enter(30 * MIN); t:update(40 * MIN)
    local snap = t:snapshot(40 * MIN)
    local r = assert(Timer.restore(snap, L)); local v = r:view(123)
    T.eq(v.phase, "focus"); T.eq(v.sprint, 2); T.eq(v.bloomed, 1); T.eq(v.paused, true); T.eq(v.remaining_ms, 15 * MIN)
    T.eq(types(r:enter(5000)), "resumed"); T.eq(r:view(5000 + MIN).remaining_ms, 14 * MIN)
  end,
  test_restore_rejects_bad_snapshots = function()
    for _, bad in ipairs({ {}, { v = 2 }, { v = 1, phase = "nap", sprint = 1, bloomed = 0, elapsed_ms = 0, length_ms = 1 },
        { v = 1, phase = "focus", sprint = 5, bloomed = 4, elapsed_ms = 0, length_ms = MIN },
        { v = 1, phase = "focus", sprint = 2, bloomed = 0, elapsed_ms = 0, length_ms = MIN },
        { v = 1, phase = "short", sprint = 1, bloomed = 1, elapsed_ms = 2 * MIN, length_ms = MIN },
        { v = 1, phase = "long", sprint = 3, bloomed = 3, elapsed_ms = 0, length_ms = MIN } }) do
      T.eq(Timer.restore(bad, L), nil)
    end
  end,
  test_exact_after_float_range = function()
    local t, s = Timer.new(L), (1 << 25) + 7     -- beyond 2^24 ms
    t:enter(s); T.eq(t:view(s + 1).remaining_ms, 25 * MIN - 1)
  end,
  test_crosses_the_32bit_wrap = function()
    local t, s = Timer.new(L), 2147483647 - 1000  -- getTimeMs wraps negative on the device
    t:enter(s)
    local now = s + 61000                          -- wraps under lua32
    if math.maxinteger == 2147483647 then T.ok(now < 0) end
    T.eq(t:view(now).remaining_ms, 25 * MIN - 61000)
  end,
  -- Entered 100 s before getTimeMs wraps, focus runs its full length across
  -- the wrap: no event part-way, focus_done exactly at the true end.
  test_update_across_the_32bit_wrap = function()
    local s = 2147483647 - 100000
    local t, wrapped = Timer.new(L), false
    t:enter(s)
    for d = 0, 25 * MIN - 1, 997 do
      local now = s + d
      if now < 0 then wrapped = true end
      T.eq(#t:update(now), 0, "event at +" .. d)
    end
    for _, d in ipairs({ 100000, 100001, 25 * MIN - 1 }) do  -- the wrap, and 1 ms short
      T.eq(#t:update(s + d), 0, "event at +" .. d)
    end
    if math.maxinteger == 2147483647 then T.ok(wrapped, "the clock wrapped") end
    local evs = t:update(s + 25 * MIN)
    T.eq(types(evs), "focus_done"); T.eq(evs[1].skipped, false)
    local v = t:view(s + 25 * MIN)
    T.eq(v.phase, "short"); T.eq(v.remaining_ms, 5 * MIN)
    T.eq(#t:update(s + 30 * MIN - 1), 0)
    T.eq(types(t:update(s + 30 * MIN)), "break_done")
  end,
  test_restore_rejects_a_non_integer_field = function()
    local good = { v = 1, phase = "focus", sprint = 2, bloomed = 1, elapsed_ms = 1000, length_ms = 25 * MIN }
    T.ok(Timer.restore(good, L), "the good one restores")
    for _, f in ipairs({ "elapsed_ms", "length_ms", "sprint", "bloomed" }) do
      local bad = {}
      for k, v in pairs(good) do bad[k] = v end
      bad[f] = f == "elapsed_ms" and 1.5 or bad[f] + 0.5
      local r, err = Timer.restore(bad, L)
      T.eq(r, nil, f); T.eq(err, "fields must be integers", f)
    end
  end,
  test_restore_rejects_a_short_break_after_sprint_4 = function()
    local r, err = Timer.restore({ v = 1, phase = "short", sprint = 4, bloomed = 4,
      elapsed_ms = 0, length_ms = 5 * MIN }, L)
    T.eq(r, nil); T.eq(err, "inconsistent bloomed")
    T.ok(Timer.restore({ v = 1, phase = "short", sprint = 3, bloomed = 3,
      elapsed_ms = 0, length_ms = 5 * MIN }, L), "sprint 3's break restores")
  end,
  test_clock_text = function()
    T.eq(Timer.clock_text(25 * MIN), "25:00"); T.eq(Timer.clock_text(25 * MIN - 1), "25:00")
    T.eq(Timer.clock_text(25 * MIN - 1000), "24:59"); T.eq(Timer.clock_text(1), "00:01")
    T.eq(Timer.clock_text(0), "00:00"); T.eq(Timer.clock_text(90 * MIN), "90:00")
  end,
}
