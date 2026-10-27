-- The pond: the palette's colour ramps, the water built once into a base
-- grid (depth, ripple marks, duckweed, lily pads), and one shader that stirs
-- the water's colour each frame while leaving pads and weed alone (the `veg`
-- layer). Ported from the approved mockup and ascii-scene's pond piece.
--
-- Positions are cells of the 64x40 grid; pad centres are cell indices.

local floor, pi = math.floor, math.pi
local TAU = 2 * pi

local Pond = {}
Pond.__index = Pond

-- Ramps of hex stops, each spread over n palette entries from index 1 (0 is
-- black). KOI, CREAM, MOSS and RAIN are the koi's and the weather's.
local RAMPS = {
    { "WATER", 32, { "#04121b", "#082331", "#0d3444", "#144a5b", "#1e6473", "#2c8290" } },
    { "RIPPLE", 8, { "#24505f", "#356d7e", "#4b8fa0", "#6ab4c3", "#98dae4", "#cef6f8" } },
    { "PAD", 16, { "#0a2013", "#0f2e1a", "#174022", "#20562c", "#2d7038", "#4a924b" } },
    { "FROG", 12, { "#1c2410", "#2a3514", "#3c4a1a", "#526322", "#6e822c", "#96a83c" } },
    { "EYE", 8, { "#4a4420", "#8a7c2c", "#c9b23a", "#f0dc6a", "#fff6b0" } },
    { "FLOWER", 12, { "#5c2438", "#a04060", "#d06a8c", "#f0a0bc", "#ffe0ec" } },
    { "DUCK", 8, { "#0c2412", "#15381a", "#235424" } },
    { "KOI", 10, { "#5a1c08", "#a8380e", "#e0581a", "#f8873a", "#ffb070" } },
    { "CREAM", 6, { "#8a7e6a", "#d8ccb0", "#fff4e0" } },
    { "RAIN", 8, { "#2a4656", "#4c7286", "#7ea4b8", "#b8d4e2", "#e4f2f8" } },
    { "MOSS", 8, { "#0e1e12", "#1a3220", "#2a4a2c", "#3e6238" } },
    { "TEAL", 8, { "#123c40", "#2a7a80", "#5cc4c8", "#a8f0f0" } },
}

-- Pads: centre cell and radius in pixels. The corners hold the sprints'
-- lotuses, in sprint order: top-left, then clockwise.
local CORNERS = { { 7, 5, 36 }, { 57, 5, 36 }, { 57, 35, 36 }, { 7, 35, 36 } }
local PADS = {
    { 20, 9, 14 }, { 44, 10, 16 }, { 4, 20, 15 }, { 60, 21, 14 }, { 19, 30, 15 },
    { 45, 31, 14 }, { 32, 3, 12 }, { 32, 37, 12 }, { 13, 16, 9 }, { 52, 25, 10 },
}
local VEIN = { "-", "\\", "|", "/" }

-- The koi's lap (fish.lua): an ellipse round the middle.
local LAP_CX, LAP_CY, LAP_RX, LAP_RY = 32, 19.5, 23, 13.2

-- The water's depth and caustics shimmer; `dim` darkens it (the long break),
-- and the middle sits a little darker under the digits.
local SHADER = [[
uniform t, dim
layer veg
keep = veg.glyph
m = fbm(x * 0.08 + t * 0.03, y * 0.13 - t * 0.02, 2, 5)
w = sin(x * 0.55 + t * 0.8 + sin(y * 0.3 - t * 0.45) * 2)
cd = (u - 0.5) * (u - 0.5) * 1.3 + (v - 0.5) * (v - 0.5) * 2
cdark = clamp(0.1 - cd, 0, 0.1)
bgtone = clamp(0.17 + (0.55 - v) * 0.22 + (m - 0.5) * 0.4 + w * 0.06 - dim - cdark, 0, 0.999)
]]

-- The middle, kept clear for the timer.
function Pond.middle(x, y)
    local cx, cy = (x - 32) / 18, (y - 19.5) / 6
    return cx * cx + cy * cy < 1
end

-- The palette, and each ramp's first index and length.
local function palette(rgb)
    local pal, at = { 0 }, {}
    for _, r in ipairs(RAMPS) do
        local n, stops = r[2], r[3]
        at[r[1]] = { #pal, n }
        for i = 0, n - 1 do
            local f = i / (n - 1) * (#stops - 1)
            local k = math.min(floor(f), #stops - 2)
            local a, b, c = stops[k + 1], stops[k + 2], {}
            for j = 2, 6, 2 do
                local ca, cb = tonumber(a:sub(j, j + 1), 16), tonumber(b:sub(j, j + 1), 16)
                c[#c + 1] = floor(ca + (cb - ca) * (f - k) + 0.5)
            end
            pal[#pal + 1] = rgb(c[1], c[2], c[3])
        end
    end
    return pal, at
end

local function pad(p, cw, ch)
    return { x = p[1], y = p[2], rx = p[3] / cw, ry = p[3] / ch }
end

-- Glyph, fg, bg and veg planes of the still pond.
local function build(W, H, pads, col, N)
    local G, F, B, V = {}, {}, {}, {}
    for i = 1, W * H do G[i], F[i], B[i], V[i] = 0, 0, 0, 0 end
    -- one cell: a nil fg or bg keeps what is there; veg marks it static
    local function put(x, y, gl, fg, bg, veg)
        if x < 0 or x >= W or y < 0 or y >= H then return end
        local i = y * W + x + 1
        if gl then G[i] = type(gl) == "string" and gl:byte() or gl end
        if fg then F[i] = fg end
        if bg then B[i] = bg end
        if veg then V[i] = 1 end
    end

    -- the water: depth, ripple marks and duckweed, none in the middle or
    -- on the koi's lap
    for y = 0, H - 1 do
        for x = 0, W - 1 do
            put(x, y, 0, nil, col("WATER", 0.25 + 0.5 * N.fbm(x * 0.07, y * 0.11, 3, 3)))
            local tu, tv = (x + 0.5 - LAP_CX) / LAP_RX, (y + 0.5 - LAP_CY) / LAP_RY
            local tr = tu * tu + tv * tv
            local clear = Pond.middle(x, y) or (tr > 0.8 and tr < 1.25)
            if not clear and N.hash(x, y, 11) > 0.9 then
                local q = N.hash(y, x, 12)
                local gl = q < 0.45 and "." or q < 0.72 and "'" or q < 0.9 and "`" or "~"
                put(x, y, gl, col("RIPPLE", 0.3 + 0.4 * N.hash(x, y, 13)))
            end
            local a = N.fbm(x * 0.42, y * 0.5, 2, 17)
            if not clear and (a > 0.74 or N.hash(x, y, 19) > 0.995) then
                local l = 0.25 + 0.55 * math.min(1, math.max(0, a - 0.74) / 0.26)
                put(x, y, N.hash(x, y, 18) > 0.8 and "." or 0, col("DUCK", l + 0.22), col("DUCK", l), 1)
            end
        end
    end

    -- the pads: an ellipse open at a notch, with veins and a bright rim
    for i, p in ipairs(pads) do
        local notch = N.hash(i, 5, 41) * TAU
        for y = math.max(0, math.ceil(p.y - p.ry)), math.min(H - 1, floor(p.y + p.ry)) do
            for x = math.max(0, math.ceil(p.x - p.rx)), math.min(W - 1, floor(p.x + p.rx)) do
                local u, v = (x - p.x) / p.rx, (y - p.y) / p.ry
                local r2 = u * u + v * v
                local ang = math.atan(v, u)
                local da = math.abs((ang - notch + pi) % TAU - pi)
                if r2 <= 1 and not (r2 > 0.1 and da < 0.34) then
                    local rim = r2 > 0.76
                    local sh = (rim and 0.92 or 0.32 + 0.3 * (1 - r2)) - 0.14 * v
                        + 0.04 * (N.hash(x, y, 31) - 0.5)
                    local gl, fg
                    local m = ang % (pi / 3)
                    if not rim and r2 > 0.1 and math.min(m, pi / 3 - m) < 0.1 then
                        gl, fg = VEIN[floor(ang / (pi / 4) + 0.5) % 4 + 1], col("PAD", 0.95)
                    end
                    put(x, y, gl or 0, fg, col("PAD", sh), 1)
                end
            end
        end
    end
    return G, F, B, V
end

-- Sets the grid's palette and colour ramp and builds the still pond.
function Pond.new(grid, pc)
    local CG = pc.chargrid
    local self = setmetatable({ grid = grid }, Pond)
    local W, H = grid:getSize()
    local cw, ch = grid:getCellSize()
    self.W, self.H, self.aspect = W, H, cw / ch

    local pal, at = palette(pc.display.rgb)
    grid:setPalette(pal)
    -- a ramp's colour at level 0-1, as a palette index
    function self.col(name, level)
        local r = at[name]
        level = level < 0 and 0 or level > 1 and 1 or level
        return r[1] + floor(level * (r[2] - 1) + 0.5)
    end
    local water = {}
    for i = 0, at.WATER[2] - 1 do water[i + 1] = at.WATER[1] + i end
    grid:setColorRamp(water)

    local all = {}
    self.corners, self.pads = {}, {}
    for i, p in ipairs(CORNERS) do
        self.corners[i] = { x = p[1], y = p[2] }
        all[#all + 1] = pad(p, cw, ch)
    end
    for i, p in ipairs(PADS) do
        self.pads[i] = pad(p, cw, ch)
        all[#all + 1] = self.pads[i]
    end

    local G, F, B, V = build(W, H, all, self.col, pc.noise)
    self.base, self.veg = CG.new(W, H, nil, cw, ch), CG.new(W, H, nil, cw, ch)
    self.base:setRect(0, 0, W, H, G, F, B)
    self.veg:setRect(0, 0, W, H, V)
    self.shader = assert(CG.shader(SHADER))
    return self
end

-- The still pond, with the water stirred for time t_s; dim 0 is the full
-- brightness (the long break's darker pond is about 0.09).
function Pond:draw(t_s, dim)
    local g, W, H = self.grid, self.W, self.H
    g:blit(self.base, 0, 0, W, H, 0, 0)
    self.shader:set("t", t_s)
    self.shader:set("dim", dim or 0)
    self.shader:run(g, 0, 0, W, H, self.veg)
end

return Pond
