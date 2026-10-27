-- A few frogs for life: they sit on the scattered pads, blink, croak now and
-- then, and hop to a neighbouring pad with a ring where they land; now and
-- then a ring spreads on open water (an insect, a drip). Adapted from
-- ascii-scene's pond piece (pond_hop, pond_ring and its frog sprites).
--
-- Positions are cells; a frog's (x, y) is the cell under its body's middle.

local floor, sin, cos, sqrt, random = math.floor, math.sin, math.cos, math.sqrt, math.random
local TAU = 2 * math.pi

local Frogs = {}
Frogs.__index = Frogs

local SIT = { "o   o", "(@@@)", "/   \\" }
local BLINK = { "-   -", "(@@@)", "/   \\" }
local LEAP = { "o   o", "\\@@@/", "/   \\" }

local START = { 1, 6, 4 } -- pads the frogs start on (pond.pads)
local REACH_PX = 125      -- the longest hop
local SIT_S, SIT_RAND_S = 4, 8
local CROAK_PER_S, AMBIENT_PER_S = 0.12, 0.5

-- For each pad, the pads in reach whose straight hop stays out of the middle.
local function neighbours(pads, cw, ch, middle)
    local out = {}
    for i, a in ipairs(pads) do
        out[i] = {}
        for j, b in ipairs(pads) do
            local dx, dy = b.x - a.x, b.y - a.y
            local ok = i ~= j and sqrt((dx * cw) ^ 2 + (dy * ch) ^ 2) <= REACH_PX
            for k = 0, 10 do
                if ok and middle(a.x + dx * k / 10, a.y + dy * k / 10) then ok = false end
            end
            if ok then out[i][#out[i] + 1] = j end
        end
    end
    return out
end

-- A spot on pad p, near its centre.
local function spot(p)
    local a, d = random() * TAU, random() * 0.45
    return p.x + cos(a) * d * p.rx, p.y + sin(a) * d * p.ry
end

function Frogs.new(pond)
    local cw, ch = pond.grid:getCellSize()
    local self = setmetatable({ pond = pond, frogs = {}, rings = {}, ambient = 0 }, Frogs)
    self.next = neighbours(pond.pads, cw, ch, pond.middle)
    for i, p in ipairs(START) do
        local x, y = spot(pond.pads[p])
        self.frogs[i] = { pad = p, x = x, y = y, state = "sit", blink = 0,
            next_blink = 1 + random() * 2.5, timer = 1 + random() * SIT_RAND_S }
    end
    return self
end

-- A ring on the water that spreads and fades over `life` seconds.
function Frogs:ring(x, y, r, life, bright)
    self.rings[#self.rings + 1] = { x = x, y = y, r = r, age = 0, life = life, b = bright }
end

-- Leap to a free neighbouring pad, or sit a while longer if none is free.
function Frogs:hop(f)
    local free = {}
    for _, j in ipairs(self.next[f.pad]) do
        local taken = false
        for _, o in ipairs(self.frogs) do if o.pad == j then taken = true end end
        if not taken then free[#free + 1] = j end
    end
    if #free == 0 then
        f.timer = SIT_S
        return
    end
    f.pad = free[random(#free)]
    local tx, ty = spot(self.pond.pads[f.pad])
    local d = sqrt((tx - f.x) ^ 2 + (ty - f.y) ^ 2)
    f.sx, f.sy, f.tx, f.ty = f.x, f.y, tx, ty
    f.dur, f.t, f.z, f.state = math.min(1.3, 0.34 + 0.05 * d), 0, 0, "leap"
end

function Frogs:update(dt)
    dt = math.max(0, math.min(dt or 0, 0.1))
    for _, f in ipairs(self.frogs) do
        if f.state == "leap" then
            f.t = f.t + dt
            local p = math.min(1, f.t / f.dur)
            f.x, f.y = f.sx + (f.tx - f.sx) * p, f.sy + (f.ty - f.sy) * p
            f.z = sin(p * math.pi)
            if p >= 1 then
                f.state, f.z, f.timer = "sit", 0, SIT_S + random() * SIT_RAND_S
                self:ring(f.x, f.y, 3.5 + random() * 2.5, 1.1, 1)
            end
        else
            f.timer, f.next_blink = f.timer - dt, f.next_blink - dt
            if f.next_blink <= 0 then f.blink, f.next_blink = 0.14, 1 + random() * 3 end
            if f.blink > 0 then f.blink = f.blink - dt end
            if random() < dt * CROAK_PER_S then
                self:ring(f.x, f.y - 1.2, 0.8 + random(), 0.5, 0.5)
            end
            if f.timer <= 0 then self:hop(f) end
        end
    end
    -- open water only: not on a pad or weed, not in the middle
    local pond = self.pond
    self.ambient = self.ambient + dt * AMBIENT_PER_S
    while self.ambient >= 1 do
        self.ambient = self.ambient - 1
        local x, y = random() * pond.W, random() * pond.H
        if pond.veg:get(floor(x), floor(y)) == 0 and not pond.middle(x, y) then
            self:ring(x, y, 1.4 + random() * 2.2, 0.6 + random() * 0.5, 0.55)
        end
    end
    local rings, i = self.rings, 1
    while i <= #rings do
        local r = rings[i]
        r.age = r.age + dt
        if r.age >= r.life then
            rings[i] = rings[#rings]
            rings[#rings] = nil
        else
            i = i + 1
        end
    end
end

local function sprite(grid, x, y, art, body, bg, eye)
    for r = 1, #art do
        local line = art[r]
        for c = 1, #line do
            local chr = line:sub(c, c)
            if chr ~= " " then
                grid:set(x + c - 1, y + r - 1, chr, (chr == "o" or chr == "-") and eye or body, bg)
            end
        end
    end
end

-- The rings, then the frogs (with a shadow while one is in the air).
function Frogs:draw(grid, col)
    local asp = self.pond.aspect
    for _, r in ipairs(self.rings) do
        local q = r.age / r.life
        local rad, fade = 0.4 + r.r * sqrt(q), (1 - q) * r.b
        local gl = q < 0.3 and "o" or q < 0.68 and "." or ","
        local c = col("RIPPLE", 0.15 + 0.85 * fade)
        local n = rad < 1.2 and 6 or rad < 2.5 and 10 or 14
        for k = 0, n - 1 do
            local a = k * TAU / n
            grid:set(r.x + cos(a) * rad, r.y + sin(a) * rad * asp, gl, c)
        end
    end
    local body, bg, eye, shadow = col("FROG", 0.75), col("FROG", 0.08), col("EYE", 0.92), col("WATER", 0)
    for _, f in ipairs(self.frogs) do
        local cx, cy = floor(f.x + 0.5), floor(f.y + 0.5)
        if f.state == "leap" then
            local lift = floor(f.z * 2.2 + 0.5)
            if lift > 0 then
                grid:set(cx, cy + 1, ".", shadow)
                grid:set(cx - 1, cy + 1, ",", shadow)
                grid:set(cx + 1, cy + 1, ",", shadow)
            end
            sprite(grid, cx - 2, cy - 1 - lift, LEAP, body, bg, eye)
        else
            sprite(grid, cx - 2, cy - 1, f.blink > 0 and BLINK or SIT, body, bg, eye)
        end
    end
end

return Frogs
