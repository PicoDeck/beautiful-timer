-- The breaks' weather over the pond: a light drizzle (sparse ' and , with
-- small splash rings) on the short break, heavy rain (/ | ' streaks and many
-- splashes) on the long break. The approved mockup's rain, set falling.
-- Every drop and splash is a function of t_s: no state, and the same at any
-- frame rate.
--
-- Positions are cells of the 64x40 grid.

local hash = require("src.scenes.koi.hash")

local floor = math.floor

local Weather = {}

local W, H = 64, 40
local STRIDE = 0.618034 * W -- how far a drop moves across each time it comes round

-- Each kind: how many drops, their speed (cells/s, give or take a fifth),
-- glyph and streak length; how many splashes, how often each one comes
-- back somewhere new, and how long it shows (s).
local KINDS = {
    drizzle = {
        drops = 26, speed = 9, len = function() return 1 end,
        glyph = function(h) return h < 0.6 and "'" or "," end,
        splashes = 14, every_s = 2.2, splash_s = 0.9, seed = 3,
    },
    rain = {
        drops = 120, speed = 22, len = function(h) return 2 + floor(h * 3) end,
        glyph = function(h) return h < 0.6 and "/" or h < 0.85 and "|" or "'" end,
        splashes = 64, every_s = 0.8, splash_s = 0.6, seed = 9,
    },
}

-- Fixes each drop's column, start, speed, length, glyph and brightness, and
-- each splash's period and offset, from the hash.
for _, k in pairs(KINDS) do
    local s = k.seed * 1000
    k.x0, k.y0, k.v, k.n, k.gl, k.lv = {}, {}, {}, {}, {}, {}
    for i = 1, k.drops do
        k.x0[i] = hash(i, s + 1) * W
        k.y0[i] = hash(i, s + 2) * H
        k.v[i] = k.speed * (0.8 + 0.4 * hash(i, s + 3))
        k.n[i] = k.len(hash(i, s + 4))
        k.gl[i] = k.glyph(hash(i, s + 5))
        k.lv[i] = 0.35 + 0.6 * hash(i, s + 6)
    end
    k.period, k.offset = {}, {}
    for j = 1, k.splashes do
        k.period[j] = k.every_s * (0.7 + 0.6 * hash(j, s + 7))
        k.offset[j] = k.period[j] * hash(j, s + 8)
    end
end

-- The drops: each falls from above the top to below the bottom, comes
-- round further across, and so on. A "/" streak falls down-left; the head
-- (lowest) is the brightest.
local function drops(grid, col, k, t)
    for i = 1, k.drops do
        local n, gl = k.n[i], k.gl[i]
        local span = H + n
        local fallen = k.y0[i] + k.v[i] * t
        local round = floor(fallen / span)
        local y = floor(fallen - round * span) - n + 1
        local x = floor(k.x0[i] + round * STRIDE)
        if gl == "/" then x = x - y end
        for c = 0, n - 1 do
            grid:set((gl == "/" and x + c or x) % W, y - c, gl, col("RAIN", k.lv[i] * (1 - c * 0.18)))
        end
    end
end

-- The splashes: a drop lands (o), rings out ((o)) and fades (( )).
local function splashes(grid, col, k, t)
    for j = 1, k.splashes do
        local p = k.period[j]
        local tt = t + k.offset[j]
        local round = floor(tt / p)
        local q = (tt - round * p) / k.splash_s
        if q < 1 then
            local x, y = floor(hash(j, round) * W), floor(hash(round, j + 50) * H)
            if q < 0.2 then
                grid:set(x, y, "o", col("RIPPLE", 0.6))
            else
                local l = q < 0.75 and 0.5 or 0.3
                grid:set(x - 1, y, "(", col("RIPPLE", l))
                grid:set(x + 1, y, ")", col("RIPPLE", l))
                if q < 0.75 then grid:set(x, y, "o", col("RIPPLE", 0.4)) end
            end
        end
    end
end

-- Draws the weather of `kind` ("drizzle" or "rain") as at time t_s.
function Weather.draw(grid, col, kind, t_s)
    local k = KINDS[kind]
    splashes(grid, col, k, t_s)
    drops(grid, col, k, t_s)
end

return Weather
