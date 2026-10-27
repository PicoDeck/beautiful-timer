local T = require("tests.t")
local Fish = require("src.scenes.koi.fish")

local EPS = 1e-3

-- A grid that records the last glyph and fg set in each cell (x, y >= 0).
local function fake_grid()
    local g = { cells = {}, fgs = {} }
    function g:set(x, y, glyph, fg)
        local k = math.floor(y + 0.5) * 1000 + math.floor(x + 0.5)
        self.cells[k] = type(glyph) == "number" and string.char(glyph) or glyph
        self.fgs[k] = fg
    end
    function g:find(glyph, fg)
        for k, v in pairs(self.cells) do
            if v == glyph and self.fgs[k] == fg then return k % 1000, k // 1000 end
        end
    end
    return g
end

local function count(g, glyph)
    local n = 0
    for _, v in pairs(g.cells) do if v == glyph then n = n + 1 end end
    return n
end

-- Colours are their ramp and level, so a test can tell the nose by its cream.
local function col(ramp, level) return ramp .. ":" .. level end

return {
  test_lap_starts_at_12 = function()
    local x, y = Fish.at(0)
    T.near(x, 32, EPS, "x")
    T.near(y, 19.5 - 13.2, EPS, "y")
  end,
  test_quarter_is_3_oclock = function()
    local x, y = Fish.at(0.25)
    T.near(x, 55, EPS, "x")
    T.near(y, 19.5, EPS, "y")
  end,
  test_half_is_6_oclock = function()
    local _, y = Fish.at(0.5)
    T.near(y, 32.7, EPS, "y")
  end,
  test_facing = function()
    T.eq(Fish.facing(0), "right")
    T.eq(Fish.facing(0.25), "down")
    T.eq(Fish.facing(0.5), "left")
    T.eq(Fish.facing(0.75), "up")
  end,
  test_angle = function()
    T.near(Fish.angle(0), -math.pi / 2, EPS)
    T.near(Fish.angle(0.5), math.pi / 2, EPS)
  end,
  -- The drawn head (the cream nose) wiggles and drifts, but its cell's
  -- centre is never more than 1.5 cells (plus half a cell, as the spot falls
  -- anywhere in a cell) from the true spot, all round the lap.
  test_drawn_head_stays_near_the_true_spot = function()
    for p = 0, 0.95, 0.05 do
        local x, y = Fish.at(p)
        local seen, moved = nil, false
        for i = 0, 300 do
            local g = fake_grid()
            Fish.draw(g, col, p, i * 0.1, {})
            local nose = ({ left = "<", right = ">", up = "^", down = "v" })[Fish.facing(p)]
            local hx, hy = g:find(nose, col("CREAM", 1))
            T.ok(hx, string.format("no nose at progress %.2f, t %.1f", p, i * 0.1))
            T.ok(math.abs(hx + 0.5 - x) <= 2 and math.abs(hy + 0.5 - y) <= 2, string.format(
                "progress %.2f: nose at (%d, %d), true spot (%.1f, %.1f)", p, hx, hy, x, y))
            moved = moved or (seen and seen ~= hy * 1000 + hx)
            seen = hy * 1000 + hx
        end
        T.ok(moved, string.format("the head never moved at progress %.2f", p))
    end
  end,
  -- A bubble (a second "o" beside the eye) rises every 4-9 s and lasts about 1.5 s.
  test_bubbles_come_every_4_to_9_s = function()
    local starts, last, was = {}, nil, false
    for i = 0, 1200 do
        local g = fake_grid()
        Fish.draw(g, col, 0.5, i * 0.05, {})
        local on = count(g, "o") == 2
        if on and not was then starts[#starts + 1] = i * 0.05 end
        if was and not on then last = i * 0.05 - starts[#starts] end
        was = on
    end
    T.ok(#starts >= 6, "only " .. #starts .. " bubbles in 60 s")
    for k = 2, #starts do
        local gap = starts[k] - starts[k - 1]
        T.ok(gap >= 4 - 0.06 and gap <= 9 + 0.06, "a gap of " .. gap .. " s")
    end
    T.near(last, 1.5, 0.11, "a bubble's life")
  end,
  -- Still (paused): no bubble at any time.
  test_still_koi_has_no_bubble = function()
    for i = 0, 1200 do
        local g = fake_grid()
        Fish.draw(g, col, 0.3, i * 0.05, { still = true })
        T.eq(count(g, "o"), 1, "o glyphs at t " .. i * 0.05)
    end
  end,
  -- The scene's koi clock is integer ms, wrapped hourly, so the seconds the
  -- koi is drawn at stay exact in single-precision floats however long the
  -- app runs (a float clock adding 33 ms steps stalls after ~292 h).
  test_koi_clock_is_integer_ms_and_wraps_hourly = function()
    local Scene = require("src.scenes.koi.scene")
    local real, seen = Fish.draw, {}
    Fish.draw = function(_, _, _, t_s) seen[#seen + 1] = t_s end
    local ok, err = pcall(function()
        local sc = setmetatable({ koi = {}, swim_ms = 0, grid = fake_grid(), col = col }, Scene)
        local run = { phase = "focus", paused = false, progress = 0.3 }
        for _ = 1, 1000 do sc:draw_koi(run, 33) end
        T.eq(sc.swim_ms, 33000); T.eq(math.type(sc.swim_ms), "integer")
        T.near(seen[#seen], 33, 1e-9)
        sc:draw_koi({ phase = "short", paused = true, progress = 1 }, 5000)
        T.eq(sc.swim_ms, 33000, "paused, it holds still")
        T.near(seen[#seen], 33, 1e-9)
        T.eq(Scene.KOI_WRAP_MS, 3600 * 1000)
        sc.swim_ms = Scene.KOI_WRAP_MS - 10
        sc:draw_koi(run, 33)
        T.eq(sc.swim_ms, 23); T.eq(math.type(sc.swim_ms), "integer")
        T.near(seen[#seen], 0.023, 1e-6)
    end)
    Fish.draw = real
    if not ok then error(err, 0) end
  end,
  -- Why an hour: the swimming koi's moves (drift, wiggle, tail) repeat
  -- exactly every 3600 s, so the wrap doesn't show while it swims.
  test_the_swimming_koi_is_the_same_an_hour_on = function()
    for _, t in ipairs({ 0, 1.25, 17.5, 123.4, 2999.9 }) do
        for _, p in ipairs({ 0, 0.13, 0.3, 0.62, 0.9 }) do
            local a, b = fake_grid(), fake_grid()
            Fish.draw(a, col, p, t, { still = true })
            Fish.draw(b, col, p, t + 3600, { still = true })
            local n = 0
            for k, v in pairs(a.cells) do
                n = n + 1
                T.eq(b.cells[k], v, string.format("cell %d at t %s, p %s", k, t, p))
                T.eq(b.fgs[k], a.fgs[k], "fg")
            end
            for _ in pairs(b.cells) do n = n - 1 end
            T.eq(n, 0, "the same cells")
        end
    end
  end,
}
