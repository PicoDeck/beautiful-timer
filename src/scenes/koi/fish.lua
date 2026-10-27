-- The koi, the sprint clock: a classic ASCII fish, <o)))><, orange with
-- cream patches, on a clockwise elliptical lap round the middle that starts
-- at 12 o'clock and takes one focus sprint. Its true spot is always the
-- progress. It moves only a cell every ~13 s, so it lives around that spot:
-- the body wiggles, it drifts a little, the tail flicks and now and then a
-- bubble rises. A wake marks the part of the lap already swum. Ported from
-- the approved mockup's koi and wake.
--
-- Positions are cells of the 64x40 grid (5x8 px). All motion is a function
-- of t_s, so a clock that stops holds the koi still.

local hash = require("src.scenes.koi.hash")

local floor, sin, cos, abs, pi = math.floor, math.sin, math.cos, math.abs, math.pi
local TAU = 2 * pi

local Fish = {}
Fish.CX, Fish.CY, Fish.RX, Fish.RY = 32, 19.5, 23, 13.2
local CX, CY, RX, RY = Fish.CX, Fish.CY, Fish.RX, Fish.RY
local CW, CH = 5, 8                     -- a cell, px
local RADPX = 0.5 * (RX * CW + RY * CH) -- px of lap per radian, roughly
local BODY_PX = 34                     -- px of lap from the nose to the last scale

-- Glyphs by the way it swims: nose, scale, then the two tail cells.
local LOOK = {
    left = { "<", ")", ">", "<" },
    right = { ">", "(", "<", ">" },
    down = { "v", "n", "^", "v" },
    up = { "^", "u", "v", "^" },
}

-- Motion by mood: the most it drifts (cells, x and y) and over how long,
-- how far the wiggle swings its hind part (cells; it moves a cell where the
-- swing passes half of one) and the wave's period, and how often the tail
-- flicks (s). Swimming, the head stays within a cell of its spot.
local SWIM = { dx = 0.8, dy = 0.4, drift_s = 9, wig = 0.9, wave_s = 2, flick_s = 0.4 }
local IDLE = { dx = 0.4, dy = 0.15, drift_s = 11, wig = 0.75, wave_s = 2.4, flick_s = 0.8 }
local DIVE = { dx = 1.5, dy = 0.6, drift_s = 30, wig = 0.7, wave_s = 3.2, flick_s = 1.3 }

-- Bubble k rises at k * 6.5 s, give or take 1.25 s (so 4-9 s apart), and
-- fades out as it rises over 1.5 s.
local BUBBLE_EVERY_S, BUBBLE_JITTER_S, BUBBLE_S, BUBBLE_RISE = 6.5, 2.5, 1.5, 3

-- The wake: a mark every 0.09 rad of lap, stopping 0.45 rad (about the
-- koi's length) behind its nose.
local WAKE_STEP, WAKE_GAP = 0.09, 0.45

function Fish.angle(progress) return -pi / 2 + TAU * progress end

function Fish.at(progress)
    local a = Fish.angle(progress)
    return CX + RX * cos(a), CY + RY * sin(a)
end

-- The way clockwise travel heads at lap angle a.
local function facing(a)
    local dx, dy = -RX * CW * sin(a), RY * CH * cos(a)
    if abs(dx) > abs(dy) then return dx < 0 and "left" or "right" end
    return dy > 0 and "down" or "up"
end

function Fish.facing(progress) return facing(Fish.angle(progress)) end

-- Dived (the long break): the mockup's shape at 0.62 of the lap, moved so
-- its middle lies at (28, 30), low in the water.
local DIVE_A = Fish.angle(0.62)
local DIVE_DX = 28 - (CX + RX * cos(DIVE_A - BODY_PX / 2 / RADPX))
local DIVE_DY = 30 - (CY + RY * sin(DIVE_A - BODY_PX / 2 / RADPX))

-- How far the koi has drifted from its spot at time t, in cells.
local function drift(m, t)
    local f = TAU * t / m.drift_s
    return m.dx * (0.75 * sin(f) + 0.25 * sin(f * 2.7 + 1.1)),
        m.dy * (0.7 * sin(f * 1.3 + 0.4) + 0.3 * sin(f * 3.1 + 2.3))
end

-- The spine's cells, nose first, reused every frame.
local xs, ys = {}, {}

-- Cell n of the spine at `major` along the way it swims and `minor` across.
local function put(n, vert, major, minor)
    if vert then xs[n], ys[n] = minor, major else xs[n], ys[n] = major, minor end
end

-- Walks the lap back from angle a0 a px at a time, moved by (ox, oy) cells,
-- taking a cell per column (a koi swimming across) or per row (up or down),
-- then two for the tail. A wave running nose to tail swings the hind part
-- up to `wig` cells across; where the cells slant by two, a step fills the
-- gap. Returns how many of the cells are body.
local function spine(a0, ox, oy, wig, phase, vert)
    local n, nbody, last = 0, 0, nil
    local across, along = abs(RY * cos(a0)), abs(RX * sin(a0)) -- the lap's run, cells
    if vert then across, along = along, across end
    local straight = across < 0.5 * along
    for k = 0, 3 * BODY_PX do
        local a = a0 - k / RADPX
        local px, py = CX + RX * cos(a) + ox, CY + RY * sin(a) + oy
        local major = floor(vert and py or px)
        if major ~= last then
            last = major
            local s = k / BODY_PX
            local f = s < 0.6 and 0 or s < 1 and (s - 0.6) / 0.4 or 1
            local minor = floor(vert and px or py) + floor(wig * f * sin(s * 5 - phase) + 0.5)
            -- the nose keeps in line with the eye, unless the lap slants
            if n == 1 and straight then
                if vert then xs[1] = minor else ys[1] = minor end
            end
            if n > 0 then
                local prev = vert and xs[n] or ys[n]
                local step = minor > prev and 1 or -1
                for m = prev + step, minor - step, step do
                    n = n + 1
                    put(n, vert, major, m)
                end
            end
            n = n + 1
            put(n, vert, major, minor)
            if k <= BODY_PX then nbody = n end
            if n >= nbody + 2 then break end
        end
    end
    return nbody
end

-- The age (s) of the bubble rising at time t, if any.
local function bubble(t)
    local k = floor(t / BUBBLE_EVERY_S)
    for j = k, k + 1 do
        local start = j * BUBBLE_EVERY_S + (hash(j, 77) - 0.5) * BUBBLE_JITTER_S
        if t >= start and t < start + BUBBLE_S then return t - start end
    end
end

-- Where a bubble starts, from the nose (cells): above and ahead of a koi
-- swimming across, beside one swimming up or down on the side away from its
-- body, so it rises clear of the koi.
local function bubble_side(face, a0)
    if face == "left" then return -1, -1 end
    if face == "right" then return 1, -1 end
    return cos(a0 - BODY_PX / RADPX) > cos(a0) and -1 or 1, 0
end

local NO_OPTS = {}

-- Draws the koi at `progress` of its lap as at time t_s. opts: resting
-- (idle motion), dived (a dim moss shape low in the water; progress is
-- ignored), still (paused: no bubble; stop t_s too to hold it still).
function Fish.draw(grid, col, progress, t_s, opts)
    opts = opts or NO_OPTS
    local dived = opts.dived
    local m = dived and DIVE or opts.resting and IDLE or SWIM
    local a0 = dived and DIVE_A or Fish.angle(progress)
    local ox, oy = drift(m, t_s)
    if dived then ox, oy = ox + DIVE_DX, oy + DIVE_DY end
    local face = facing(a0)
    local nbody = spine(a0, ox, oy, m.wig, TAU * t_s / m.wave_s, face == "up" or face == "down")
    local look = LOOK[face]
    if not dived then
        -- the fins, either side just behind the head (under the body)
        local fx, fy, fin = xs[3], ys[3], col("KOI", 0.9)
        if face == "left" or face == "right" then
            grid:set(fx, fy - 1, face == "left" and "\\" or "/", fin)
            grid:set(fx, fy + 1, face == "left" and "/" or "\\", fin)
        else
            grid:set(fx - 1, fy, "(", fin)
            grid:set(fx + 1, fy, ")", fin)
        end
    end
    -- the tail flicks: its two glyphs swap
    local flick = floor(t_s / m.flick_s) % 2 == 1
    for i = 1, nbody + 2 do
        local gl, fg, bg
        if i == 1 then
            gl = look[1]
            fg, bg = dived and col("MOSS", 0.8) or col("CREAM", 1), dived and col("MOSS", 0.4) or col("KOI", 0.62)
        elseif i == 2 then
            gl = "o"
            fg, bg = dived and col("MOSS", 0.1) or col("WATER", 0), dived and col("MOSS", 0.45) or col("KOI", 0.66)
        elseif i <= nbody then
            gl = look[2]
            if dived then
                fg, bg = col("MOSS", 0.7), col("MOSS", 0.38)
            elseif i == 4 or i == nbody - 1 then
                fg, bg = col("KOI", 0.55), col("CREAM", 0.9)
            else
                fg, bg = col("KOI", 0.25), col("KOI", 0.62 - 0.2 * i / nbody)
            end
        else
            local first = i == nbody + 1
            gl = look[(first ~= flick) and 3 or 4]
            fg = dived and col("MOSS", first and 0.6 or 0.5) or col("KOI", first and 0.9 or 0.8)
        end
        grid:set(xs[i], ys[i], gl, fg, bg)
    end
    if dived or opts.still then return end
    local age = bubble(t_s)
    if age then
        local sx, sy = bubble_side(face, a0)
        grid:set(xs[1] + sx, ys[1] + sy - floor(age / BUBBLE_S * BUBBLE_RISE), "o",
            col("RIPPLE", 0.95 - 0.7 * age / BUBBLE_S))
    end
end

-- The wake, o ~ . on the lap from 12 o'clock to just behind the koi at
-- `progress`, brighter toward it. The marks sit at fixed angles, so they
-- stay put as the koi swims on.
function Fish.wake(grid, col, progress)
    local a1 = Fish.angle(progress)
    local span = TAU * math.max(progress, 0.05)
    local a, k = Fish.angle(0), 0
    while a < a1 - WAKE_GAP do
        local h = hash(k, 3)
        grid:set(floor(CX + RX * cos(a) + 0.5), floor(CY + RY * sin(a) + 0.5),
            h < 0.4 and "o" or h < 0.7 and "~" or ".", col("RIPPLE", 0.25 + 0.7 * (1 - (a1 - a) / span)))
        a, k = a + WAKE_STEP, k + 1
    end
end

return Fish
