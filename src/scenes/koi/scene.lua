-- The koi pond scene: draws the whole screen each frame from the timer's
-- view. The pond fills the screen, a lotus sits on each corner pad (sprint 1
-- top-left, then clockwise), frogs hop between the other pads, the koi swims
-- its lap (or rests, or dives) and the breaks bring weather; the time shows
-- in LCD digits over the middle with a label above and a hint below.
--
-- Every scene in src/scenes/<name>/scene.lua has this interface:
--   Scene.new(pc, app_dir) -> scene
--   scene:frame(view, t_s, dt_s, dt_ms)  draws the screen (no flush); dt_ms
--                                        is the step as integer ms
--   scene:event(ev, view)                a timer event, for transitions

local Pond = require("src.scenes.koi.pond")
local Lotus = require("src.scenes.koi.lotus")
local Frogs = require("src.scenes.koi.frogs")
local Fish = require("src.scenes.koi.fish")
local Weather = require("src.scenes.koi.weather")
local Lcd = require("src.lcd")
local Timer = require("src.timer")

local floor, cos = math.floor, math.cos

local Scene = {}
Scene.__index = Scene

local COLS, ROWS = 64, 40
local LABEL_ROW, HINT_ROW = 13, 23
local DIGITS_X, DIGITS_Y = 160, 124
local BLINK_S = 1.6 -- the paused digits' blink period
local REST = 0.22   -- the short break's resting spot on the lap, by the pad nearest 3 o'clock
local DIM = { short = 0.04, long = 0.09 } -- the pond darkens for the weather
local WEATHER = { short = "drizzle", long = "rain" }
-- The koi's clock is integer ms, wrapped hourly so its seconds stay exact
-- in single-precision floats. Its swimming moves repeat exactly every
-- 3600 s; at the wrap a resting koi may step a cell, and a bubble may come
-- early or go.
Scene.KOI_WRAP_MS = 3600 * 1000

-- Per phase: the digits' colour, and the ramp and levels of label and hint.
local LOOK = {
    waiting = { rgb = { 242, 226, 122 }, ramp = "EYE", label = 0.55, hint = 0.8 },
    focus = { rgb = { 242, 226, 122 }, ramp = "EYE", label = 0.55, hint = 0.8 },
    short = { rgb = { 140, 226, 228 }, ramp = "TEAL", label = 0.6, hint = 0.85 },
    long = { rgb = { 176, 206, 222 }, ramp = "RAIN", label = 0.7, hint = 0.9 },
}
local LABEL = { focus = "FOCUS", short = "BREAK", long = "LONG BREAK" }
local WAITING_HINT = "press ENTER to begin"

function Scene.new(pc, app_dir)
    local disp = pc.display
    local font = assert(disp.loadFont(app_dir .. "/spleen-5x8.pfn"))
    local grid = pc.chargrid.new(COLS, ROWS, font)
    local pond = Pond.new(grid, pc)
    local self = setmetatable({ disp = disp, grid = grid, pond = pond, col = pond.col }, Scene)
    -- the koi's clock (integer ms), which stops while paused; its options, reused
    self.swim_ms, self.koi = 0, {}
    self.blooms = Lotus.transitions()
    self.frogs = Frogs.new(pond)
    self.shadow = disp.rgb(2, 8, 12)
    self.digits = {}
    for phase, look in pairs(LOOK) do
        self.digits[phase] = disp.rgb(look.rgb[1], look.rgb[2], look.rgb[3])
    end
    return self
end

local function centred(grid, row, text, fg)
    grid:print(COLS // 2 - #text // 2, row, text, fg)
end

local function label(view)
    if view.paused then return "PAUSED" end
    if view.phase == "waiting" then return string.format("SPRINT %d OF 4", view.sprint) end
    return LABEL[view.phase]
end

-- Paused: the phase colour at about half, fading down and back up slowly.
function Scene:digit_colour(view, t_s)
    if not view.paused then return self.digits[view.phase] end
    local rgb = LOOK[view.phase].rgb
    local f = 0.3 + 0.2 * cos(2 * math.pi * t_s / BLINK_S)
    return self.disp.rgb(floor(rgb[1] * f), floor(rgb[2] * f), floor(rgb[3] * f))
end

-- The corner lotuses, with their transitions.
function Scene:lotuses(view, dt_s)
    local blooms = self.blooms
    blooms:update(dt_s)
    for i, c in ipairs(self.pond.corners) do
        local stage = blooms:stage(Lotus.corner_stage(view, i))
        Lotus.draw(self.grid, self.col, c.x, c.y, stage, blooms:glow(i))
    end
end

-- The koi: swimming its lap in focus, resting by a pad on the short break,
-- dived on the long one, waiting at 12 o'clock. Paused, it holds still.
function Scene:draw_koi(view, dt_ms)
    local phase, koi = view.phase, self.koi
    if not view.paused then self.swim_ms = (self.swim_ms + dt_ms) % Scene.KOI_WRAP_MS end
    koi.still, koi.resting, koi.dived = view.paused, phase ~= "focus", phase == "long"
    local progress = phase == "focus" and view.progress or phase == "short" and REST or 0
    Fish.draw(self.grid, self.col, progress, self.swim_ms / 1000, koi)
end

function Scene:frame(view, t_s, dt_s, dt_ms)
    local g, col, phase = self.grid, self.col, view.phase
    local look = LOOK[phase]
    self.pond:draw(t_s, DIM[phase] or 0)
    if phase == "focus" then Fish.wake(g, col, view.progress) end
    self:lotuses(view, dt_s)
    self.frogs:update(dt_s)
    if phase == "long" then
        -- the frogs shelter from the rain, which falls over the dived koi
        self:draw_koi(view, dt_ms)
        Weather.draw(g, col, WEATHER[phase], t_s)
    else
        self.frogs:draw(g, col)
        if WEATHER[phase] then Weather.draw(g, col, WEATHER[phase], t_s) end
        self:draw_koi(view, dt_ms)
    end
    centred(g, LABEL_ROW, label(view), col(look.ramp, look.label))
    local hint = view.hint or (phase == "waiting" and WAITING_HINT or nil)
    if hint then centred(g, HINT_ROW, hint, col(look.ramp, look.hint)) end
    g:draw(0, 0)
    Lcd.draw(self.disp, Timer.clock_text(view.remaining_ms), DIGITS_X, DIGITS_Y,
        self:digit_colour(view, t_s), self.shadow)
end

-- Transitions (lotus.lua): a finished sprint's lotus snaps into bloom with
-- a flash; the long break's end closes all four over a second; a restart
-- closes them at once.
function Scene:event(ev, view) self.blooms:event(ev) end

return Scene
