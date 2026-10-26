-- REFERENCE ONLY: the throwaway mockup that rendered the approved screenshots (mockup-*.png).
-- Right/Left: next/previous state. Esc: quit.
local pc = picocalc
local CG, disp, input, sys, N = pc.chargrid, pc.display, pc.input, pc.sys, pc.noise
local floor, sin, cos, random, pi = math.floor, math.sin, math.cos, math.random, math.pi
local TAU = 2 * pi

local FONT = disp.loadFont(APP_DIR .. "/spleen-5x8.pfn") or 0
local W, H = 64, 40

local PRAMPS = {
    { "WATER", 32, { "#04121b", "#082331", "#0d3444", "#144a5b", "#1e6473", "#2c8290" } },
    { "RIPPLE", 8, { "#24505f", "#356d7e", "#4b8fa0", "#6ab4c3", "#98dae4", "#cef6f8" } },
    { "PAD", 16, { "#0a2013", "#0f2e1a", "#174022", "#20562c", "#2d7038", "#4a924b" } },
    { "FROG", 12, { "#1c2410", "#2a3514", "#3c4a1a", "#526322", "#6e822c", "#96a83c" } },
    { "EYE", 8, { "#4a4420", "#8a7c2c", "#c9b23a", "#f0dc6a", "#fff6b0" } },
    { "FLOWER", 12, { "#5c2438", "#a04060", "#d06a8c", "#f0a0bc", "#ffe0ec" } },
    { "DUCK", 8, { "#0c2412", "#15381a", "#235424" } },
    { "KOI", 10, { "#5a1c08", "#a8380e", "#e0581a", "#f8873a", "#ffb070" } },
    { "CREAM", 6, { "#8a7e6a", "#d8ccb0", "#fff4e0" } },
    { "DIGIT", 8, { "#3a3410", "#a89a30", "#f2e27a", "#fff8c0" } },
    { "RAIN", 8, { "#2a4656", "#4c7286", "#7ea4b8", "#b8d4e2", "#e4f2f8" } },
    { "MOSS", 8, { "#0e1e12", "#1a3220", "#2a4a2c", "#3e6238" } },
    { "TEAL", 8, { "#123c40", "#2a7a80", "#5cc4c8", "#a8f0f0" } },
}

local pal, R = { 0 }, {}
for _, r in ipairs(PRAMPS) do
    local n, stops = r[2], r[3]
    R[r[1]] = { #pal, n }
    for i = 0, n - 1 do
        local f = i / (n - 1) * (#stops - 1)
        local k = math.min(floor(f), #stops - 2)
        local a, b, c = stops[k + 1], stops[k + 2], {}
        for j = 2, 6, 2 do
            local ca, cb = tonumber(a:sub(j, j + 1), 16), tonumber(b:sub(j, j + 1), 16)
            c[#c + 1] = floor(ca + (cb - ca) * (f - k) + 0.5)
        end
        pal[#pal + 1] = disp.rgb(c[1], c[2], c[3])
    end
end
local function col(r, l)
    r = R[r]
    l = l < 0 and 0 or l > 1 and 1 or l
    return r[1] + floor(l * (r[2] - 1) + 0.5)
end

local g = CG.new(W, H, FONT)
local cw, ch = g:getCellSize()
g:setPalette(pal)
local ramp = {}
for i = 0, R.WATER[2] - 1 do ramp[i + 1] = R.WATER[1] + i end
g:setColorRamp(ramp)

local SH = assert(CG.shader([[
uniform t, dim
layer veg
keep = veg.glyph
m = fbm(x * 0.08 + t * 0.03, y * 0.13 - t * 0.02, 2, 5)
w = sin(x * 0.55 + t * 0.8 + sin(y * 0.3 - t * 0.45) * 2)
cd = (u - 0.5) * (u - 0.5) * 1.3 + (v - 0.5) * (v - 0.5) * 2
cdark = clamp(0.1 - cd, 0, 0.1)
bgtone = clamp(0.17 + (0.55 - v) * 0.22 + (m - 0.5) * 0.4 + w * 0.06 - dim - cdark, 0, 0.999)
]]))

-- ── static base: water, duckweed, pads ───────────────────────────────────────
local VEIN = { "-", "\\", "|", "/" }
-- corners first (cells), then the scattered pads; radius in pixels
local CORNERS = { { 7, 5, 36 }, { 57, 5, 36 }, { 57, 35, 36 }, { 7, 35, 36 } }
local PADS = {
    { 20, 9, 14 }, { 44, 10, 16 }, { 4, 20, 15 }, { 60, 21, 14 },
    { 19, 30, 15 }, { 45, 31, 14 }, { 32, 3, 12 }, { 32, 37, 12 }, { 13, 16, 9 }, { 52, 25, 10 },
}

local function build_base()
    local G, F, B, V = {}, {}, {}, {}
    for i = 1, W * H do G[i], F[i], B[i], V[i] = 0, 0, 0, 0 end
    local function put(x, y, gl, fg, bg, veg)
        if x < 0 or x >= W or y < 0 or y >= H then return end
        local i = y * W + x + 1
        if gl then G[i] = type(gl) == "string" and gl:byte() or gl end
        if fg then F[i] = fg end
        if bg then B[i] = bg end
        if veg then V[i] = 1 end
    end
    for y = 0, H - 1 do
        for x = 0, W - 1 do
            local d = N.fbm(x * 0.07, y * 0.11, 3, 3)
            put(x, y, 0, nil, col("WATER", 0.25 + 0.5 * d))
            -- keep the middle (the timer) clear of marks
            local cx, cy = (x - 32) / 18, (y - 19.5) / 6
            local mid = cx * cx + cy * cy < 1
            local tu, tv = (x + 0.5 - 32) / 23, (y + 0.5 - 19.5) / 13.2
            local tr = tu * tu + tv * tv
            if tr > 0.8 and tr < 1.25 then mid = true end
            if not mid and N.hash(x, y, 11) > 0.9 then
                local q = N.hash(y, x, 12)
                local gl = q < 0.45 and "." or q < 0.72 and "'" or q < 0.9 and "`" or "~"
                put(x, y, gl, col("RIPPLE", 0.3 + 0.4 * N.hash(x, y, 13)))
            end
            local a = N.fbm(x * 0.42, y * 0.5, 2, 17)
            if not mid and (a > 0.74 or N.hash(x, y, 19) > 0.995) then
                local l = 0.25 + 0.55 * math.min(1, math.max(0, a - 0.74) / 0.26)
                put(x, y, N.hash(x, y, 18) > 0.8 and "." or 0, col("DUCK", l + 0.22), col("DUCK", l), 1)
            end
        end
    end
    local all = {}
    for _, p in ipairs(CORNERS) do all[#all + 1] = p end
    for _, p in ipairs(PADS) do all[#all + 1] = p end
    for i, p in ipairs(all) do
        local px, py, rx, ry = p[1] + 0.5, p[2] + 0.5, p[3] / cw, p[3] / ch
        local notch = N.hash(i, 5, 41) * TAU
        for y = math.max(0, floor(py - ry - 1)), math.min(H - 1, floor(py + ry + 1)) do
            for x = math.max(0, floor(px - rx - 1)), math.min(W - 1, floor(px + rx + 1)) do
                local u = (x + 0.5 - px) / rx
                local v = (y + 0.5 - py) / ry
                local r2 = u * u + v * v
                local ang = math.atan(v, u)
                local da = math.abs((ang - notch + pi) % TAU - pi)
                if r2 <= 1 and not (r2 > 0.1 and da < 0.34) then
                    local rim = r2 > 0.76
                    local sh = (rim and 0.92 or 0.32 + 0.3 * (1 - r2)) - 0.14 * v
                        + 0.04 * (N.hash(x, y, 31) - 0.5)
                    local gl, fg
                    local m = ang % 1.0471976
                    if not rim and r2 > 0.1 and math.min(m, 1.0471976 - m) < 0.1 then
                        gl, fg = VEIN[floor(ang / 0.7853982 + 0.5) % 4 + 1], col("PAD", 0.95)
                    end
                    put(x, y, gl or 0, fg, col("PAD", sh), 1)
                end
            end
        end
    end
    local base, veg = CG.new(W, H, FONT), CG.new(W, H, nil, cw, ch)
    base:setRect(0, 0, W, H, G, F, B)
    veg:setRect(0, 0, W, H, V)
    return base, veg
end
local BASE, VEG = build_base()

-- ── sprites ──────────────────────────────────────────────────────────────────
local function sprite(x, y, art, colfn)
    for r = 1, #art do
        local line = art[r]
        for c = 1, #line do
            local chr = line:sub(c, c)
            if chr ~= " " then
                local fg, bg = colfn(chr, r, c)
                g:set(x + c - 1, y + r - 1, chr, fg, bg)
            end
        end
    end
end

-- lotus: bud, opening (two stages), bloom; centred on its pad
local LOTUS = {
    [0] = { "       ", "   ^   ", "  (@)  ", "       " },
    [1] = { "       ", "  \\^/  ", "  (@)  ", "       " },
    [2] = { "   .   ", " \\\\|//  ", " -(@)- ", "       " },
    [3] = { "   ^   ", "  \\|/  ", "<=*@*=>", "  /|\\  ", "   v   " },
}
local function lotus(i, stage)
    local p = CORNERS[i]
    local art = LOTUS[stage]
    local bloom = stage == 3
    local oy = bloom and -2 or -2
    sprite(p[1] - 3, p[2] + oy, art, function(chr, r, c)
        if chr == "@" then return col("EYE", bloom and 1 or 0.55), bloom and col("FLOWER", 0.55) or nil end
        if bloom then
            local dr = math.abs(r - 3)
            local inner = math.abs(c - 4) + dr <= 2
            local fg = chr == "*" and col("FLOWER", 0.98) or col("FLOWER", 0.85)
            return fg, inner and col("FLOWER", dr == 0 and math.abs(c - 4) <= 1 and 0.5 or 0.36) or nil
        end
        if chr == "(" or chr == ")" then return col("PAD", 0.98), nil end
        return col("FLOWER", 0.45 + 0.15 * stage), nil
    end)
end

local FROG = { "o   o", "(@@@)", "/   \\" }
local function frog(x, y)
    sprite(x - 2, y - 1, FROG, function(chr)
        if chr == "o" then return col("EYE", 0.92), nil end
        return col("FROG", 0.75), col("FROG", 0.08)
    end)
end

-- the koi's lap: an ellipse round the middle, starting at 12 o'clock, clockwise
local CX, CY, RX, RY = 32, 19.5, 23, 13.2
local function track(a) return CX + RX * cos(a), CY + RY * sin(a) end
local function koi_angle(p) return -pi / 2 + TAU * p end

local function wake(p)
    local a1 = koi_angle(p)
    local a = koi_angle(0)
    local k = 0
    while a < a1 - 0.45 do
        local x, y = track(a)
        local near = 1 - (a1 - a) / (TAU * math.max(p, 0.05))
        local hsh = N.hash(k, 3, 77)
        local gl = hsh < 0.4 and "o" or hsh < 0.7 and "~" or "."
        local cx, cy = floor(x + 0.5), floor(y + 0.5)
        local _, _, bg = g:get(cx, cy)
        g:set(cx, cy, gl, col("RIPPLE", 0.25 + 0.7 * near))
        a = a + 0.09
        k = k + 1
    end
end

local function koi(p, opts)
    opts = opts or {}
    local a0 = koi_angle(p)
    local dim = opts.dim
    local RADPX = 0.5 * (RX * cw + RY * ch)
    -- the spine, head first, one cell per step along the lap
    local cells, seen = {}, {}
    for k = 0, 46 do
        local a = a0 - k / RADPX
        local x, y = track(a)
        local s = k / 34
        local wig = 2.5 * sin(s * 5 + (opts.phase or 0)) * s
        local cx, cy = floor((x * cw + cos(a) * wig) / cw), floor((y * ch + sin(a) * wig) / ch)
        local key = cy * 100 + cx
        if not seen[key] then seen[key] = true; cells[#cells + 1] = { x = cx, y = cy, k = k } end
    end
    local dx, dy = -RX * cw * sin(a0), RY * ch * cos(a0)
    local horiz = math.abs(dx) > math.abs(dy)
    local nose, scale, t1, t2
    if horiz then
        if dx < 0 then nose, scale, t1, t2 = "<", ")", ">", "<" else nose, scale, t1, t2 = ">", "(", "<", ">" end
    else
        if dy > 0 then nose, scale, t1, t2 = "v", "n", "^", "v" else nose, scale, t1, t2 = "^", "u", "v", "^" end
    end
    local nbody = 0
    for _, c in ipairs(cells) do if c.k <= 34 then nbody = nbody + 1 end end
    for i, c in ipairs(cells) do
        local gl, fg, bg
        if i == 1 then
            gl, fg, bg = nose, dim and col("MOSS", 0.8) or col("CREAM", 1), dim and col("MOSS", 0.4) or col("KOI", 0.62)
        elseif i == 2 then
            gl, fg, bg = "o", dim and col("MOSS", 0.1) or col("WATER", 0), dim and col("MOSS", 0.45) or col("KOI", 0.66)
        elseif i <= nbody then
            local white = not dim and (i == 4 or i == nbody - 1)
            gl = scale
            if dim then fg, bg = col("MOSS", 0.7), col("MOSS", 0.38)
            elseif white then fg, bg = col("KOI", 0.55), col("CREAM", 0.9)
            else fg, bg = col("KOI", 0.25), col("KOI", 0.62 - 0.2 * i / nbody) end
        elseif i == nbody + 1 then
            gl, fg = t1, dim and col("MOSS", 0.6) or col("KOI", 0.9)
        elseif i == nbody + 2 then
            gl, fg = t2, dim and col("MOSS", 0.5) or col("KOI", 0.8)
        end
        if gl then g:set(c.x, c.y, gl, fg, bg) end
    end
    if not dim and cells[3] then
        local c = cells[3]
        if horiz then
            g:set(c.x, c.y - 1, dx < 0 and "\\" or "/", col("KOI", 0.9))
            g:set(c.x, c.y + 1, dx < 0 and "/" or "\\", col("KOI", 0.9))
        else
            g:set(c.x - 1, c.y, "(", col("KOI", 0.9))
            g:set(c.x + 1, c.y, ")", col("KOI", 0.9))
        end
    end
end

-- ── the timer, three ways ────────────────────────────────────────────────────
local FONT3x5 = {
    ["0"] = { "###", "# #", "# #", "# #", "###" },
    ["1"] = { " # ", "## ", " # ", " # ", "###" },
    ["2"] = { "###", "  #", "###", "#  ", "###" },
    ["3"] = { "###", "  #", " ##", "  #", "###" },
    ["4"] = { "# #", "# #", "###", "  #", "  #" },
    ["5"] = { "###", "#  ", "###", "  #", "###" },
    ["6"] = { "###", "#  ", "###", "# #", "###" },
    ["7"] = { "###", "  #", "  #", "  #", "  #" },
    ["8"] = { "###", "# #", "###", "# #", "###" },
    ["9"] = { "###", "# #", "###", "  #", "###" },
}
local SEG = { -- a b c d e f g
    ["0"] = "1111110", ["1"] = "0110000", ["2"] = "1101101", ["3"] = "1111001",
    ["4"] = "0110011", ["5"] = "1011011", ["6"] = "1011111", ["7"] = "1110000",
    ["8"] = "1111111", ["9"] = "1111011",
}

local function label(text, ramp_name, l, row)
    g:print(32 - floor(#text / 2), row, text, col(ramp_name, l))
end

-- grid-native: mosaic blocks (each font pixel = 2x1 cells)
local function timer_blocks(text, ramp_name, row)
    local wcells = 0
    for c in text:gmatch(".") do wcells = wcells + (c == ":" and 2 or 7) end
    local x = 32 - floor(wcells / 2)
    for c in text:gmatch(".") do
        if c == ":" then
            g:set(x, row + 1, 0, nil, col(ramp_name, 0.8)); g:set(x, row + 3, 0, nil, col(ramp_name, 0.8))
            x = x + 2
        else
            local f = FONT3x5[c]
            for r = 1, 5 do
                for k = 1, 3 do
                    if f[r]:sub(k, k) == "#" then
                        g:set(x + (k - 1) * 2, row + r - 1, 0, nil, col(ramp_name, 0.8))
                        g:set(x + (k - 1) * 2 + 1, row + r - 1, 0, nil, col(ramp_name, 0.7))
                    end
                end
            end
            x = x + 7
        end
    end
end

-- character-built: same shapes, drawn in glyphs
local function timer_glyphs(text, ramp_name, row)
    local wcells = 0
    for c in text:gmatch(".") do wcells = wcells + (c == ":" and 2 or 7) end
    local x = 32 - floor(wcells / 2)
    for c in text:gmatch(".") do
        if c == ":" then
            g:set(x, row + 1, "o", col(ramp_name, 0.9)); g:set(x, row + 3, "o", col(ramp_name, 0.9))
            x = x + 2
        else
            local f = FONT3x5[c]
            for r = 1, 5 do
                for k = 1, 3 do
                    if f[r]:sub(k, k) == "#" then
                        local up = r > 1 and f[r - 1]:sub(k, k) == "#"
                        local dn = r < 5 and f[r + 1]:sub(k, k) == "#"
                        local gl = (up or dn) and "#" or "="
                        g:set(x + (k - 1) * 2, row + r - 1, gl, col(ramp_name, 0.95))
                        g:set(x + (k - 1) * 2 + 1, row + r - 1, gl, col(ramp_name, 0.8))
                    end
                end
            end
            x = x + 7
        end
    end
end

-- pixel LCD: seven segments drawn over the grid, with ghost segments
local function timer_lcd(text, rgb, ghost, ytop)
    local dw, dh, t, gap, colw = 26, 44, 5, 6, 10
    local total = 0
    for c in text:gmatch(".") do total = total + (c == ":" and colw or dw + gap) end
    total = total - gap
    local x = 160 - floor(total / 2)
    local shadow = disp.rgb(2, 8, 12)
    local function seg(x0, y0, w0, h0, on)
        if on then
            disp.fillRect(x0 + 1, y0 + 2, w0, h0, shadow)
            disp.fillRect(x0, y0, w0, h0, rgb)
        end
    end
    for c in text:gmatch(".") do
        if c == ":" then
            seg(x + 2, ytop + 12, 5, 5, true)
            seg(x + 2, ytop + 28, 5, 5, true)
            x = x + colw
        else
            local s = SEG[c]
            local top, mid, bot = ytop, ytop + floor((dh - t) / 2), ytop + dh - t
            local function on(i) return s:sub(i, i) == "1" end
            seg(x + t + 1, top, dw - 2 * t - 2, t, on(1))          -- a
            seg(x + dw - t, top + 1, t, mid - top - 1, on(2))      -- b
            seg(x + dw - t, mid + t, t, bot - mid - t, on(3))      -- c
            seg(x + t + 1, bot, dw - 2 * t - 2, t, on(4))          -- d
            seg(x, mid + t, t, bot - mid - t, on(5))               -- e
            seg(x, top + 1, t, mid - top - 1, on(6))               -- f
            seg(x + t + 1, mid, dw - 2 * t - 2, t, on(7))          -- g
            x = x + dw + gap
        end
    end
end

-- ── rain ─────────────────────────────────────────────────────────────────────
local function rain(n, heavy, seed)
    for i = 1, n do
        local x = floor(N.hash(i, seed, 1) * W)
        local y = floor(N.hash(i, seed, 2) * H)
        local len = heavy and (2 + floor(N.hash(i, seed, 3) * 3)) or 1
        local kind = N.hash(i, seed, 4)
        local l = 0.35 + 0.6 * N.hash(i, seed, 5)
        for k = 0, len - 1 do
            local gl
            if heavy then gl = kind < 0.6 and "/" or kind < 0.85 and "|" or "'" else gl = kind < 0.6 and "'" or "," end
            local xx = (heavy and kind < 0.6) and x - k or x
            g:set(xx, y + k, gl, col("RAIN", l * (1 - k * 0.18)))
        end
        if N.hash(i, seed, 6) > (heavy and 0.6 or 0.75) then -- splash
            local sx, sy = floor(N.hash(i, seed, 7) * W), floor(N.hash(i, seed, 8) * H)
            g:set(sx - 1, sy, "(", col("RIPPLE", 0.5)); g:set(sx + 1, sy, ")", col("RIPPLE", 0.5))
            g:set(sx, sy, "o", col("RIPPLE", 0.4))
        end
    end
end

-- ── states ───────────────────────────────────────────────────────────────────
local LCD_Y, LCD = disp.rgb(242, 226, 122), disp.rgb(24, 58, 66)
local TEAL_RGB, TEAL_GHOST = disp.rgb(140, 226, 228), disp.rgb(22, 60, 70)
local RAIN_RGB, RAIN_GHOST = disp.rgb(176, 206, 222), disp.rgb(16, 40, 52)

local function frogs()
    frog(20, 8); frog(45, 30); frog(60, 20)
end

local function focus_scene(style)
    local p = 1 - 11.4 / 25
    wake(p)
    lotus(1, 3); lotus(2, 3); lotus(3, 2); lotus(4, 0)
    frogs()
    koi(p)
    label(style == "glyphs" and "focus" or "FOCUS", "EYE", 0.55, 13)
    if style == "blocks" then timer_blocks("11:24", "DIGIT", 16)
    elseif style == "glyphs" then g:print(29, 15, "11:24", col("DIGIT", 0.9)) end
    return function() if style == "lcd" then timer_lcd("11:24", LCD_Y, LCD, 124) end end
end

local STATES = {
    { name = "focus-lcd", dim = 0, draw = function() return focus_scene("lcd") end },
    { name = "focus-blocks", dim = 0, draw = function() return focus_scene("blocks") end },
    { name = "focus-glyphs", dim = 0, draw = function() return focus_scene("glyphs") end },
    { name = "short-break", dim = 0.04, draw = function()
        lotus(1, 3); lotus(2, 3); lotus(3, 3); lotus(4, 0)
        frogs()
        rain(26, false, 3)
        -- koi resting in the shade by the right-hand pad
        koi(0.22, { phase = 1.5 })
        label("BREAK", "TEAL", 0.6, 13)
        label("ENTER pause   S skip", "RIPPLE", 0.35, 23)
        return function() timer_lcd("03:12", TEAL_RGB, TEAL_GHOST, 124) end
    end },
    { name = "long-break", dim = 0.09, draw = function()
        lotus(1, 3); lotus(2, 3); lotus(3, 3); lotus(4, 3)
        koi(0.62, { dim = true, phase = 0.4 })
        rain(120, true, 9)
        label("LONG BREAK", "RAIN", 0.7, 13)
        return function() timer_lcd("12:40", RAIN_RGB, RAIN_GHOST, 124) end
    end },
    { name = "ready", dim = 0, draw = function()
        lotus(1, 3); lotus(2, 3); lotus(3, 3); lotus(4, 0)
        frogs()
        koi(0.0, { phase = 0.8 })
        label("SPRINT 4 OF 4", "EYE", 0.55, 13)
        label("press ENTER to begin", "EYE", 0.8, 23)
        return function() timer_lcd("25:00", LCD_Y, LCD, 124) end
    end },
}

local cur = 1
while true do
    input.update()
    local pr = input.getButtonsPressed()
    if pr & input.BTN_ESC ~= 0 then break end
    if pr & input.BTN_RIGHT ~= 0 then cur = cur % #STATES + 1 end
    if pr & input.BTN_LEFT ~= 0 then cur = (cur - 2) % #STATES + 1 end
    local st = STATES[cur]
    local t = sys.getTimeMs() / 1000
    disp.clear(0)
    g:blit(BASE, 0, 0, W, H, 0, 0)
    SH:set("t", t)
    SH:set("dim", st.dim)
    SH:run(g, 0, 0, W, H, VEG)
    local over = st.draw()
    g:draw(0, 0)
    if over then over() end
    disp.flush()
end
