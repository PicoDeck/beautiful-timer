-- The koi pond scene: draws the whole screen each frame from the timer's
-- view. The pond fills the screen, a lotus sits on each corner pad (sprint 1
-- top-left, then clockwise), frogs hop between the other pads, and the time
-- shows in LCD digits over the middle with a label above and a hint below.
--
-- Every scene in src/scenes/<name>/scene.lua has this interface:
--   Scene.new(pc, app_dir) -> scene
--   scene:frame(view, t_s, dt_s)  draws the screen (no flush)
--   scene:event(ev, view)         a timer event, for transitions

local Pond = require("src.scenes.koi.pond")
local Lotus = require("src.scenes.koi.lotus")
local Frogs = require("src.scenes.koi.frogs")
local Lcd = require("src.lcd")
local Timer = require("src.timer")

local floor, cos = math.floor, math.cos

local Scene = {}
Scene.__index = Scene

local COLS, ROWS = 64, 40
local LABEL_ROW, HINT_ROW = 13, 23
local DIGITS_X, DIGITS_Y = 160, 124
local BLINK_S = 1.6 -- the paused digits' blink period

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

function Scene:frame(view, t_s, dt_s)
    local g, col, look = self.grid, self.col, LOOK[view.phase]
    self.pond:draw(t_s, 0)
    for i, c in ipairs(self.pond.corners) do
        Lotus.draw(g, col, c.x, c.y, Lotus.corner_stage(view, i))
    end
    self.frogs:update(dt_s)
    self.frogs:draw(g, col)
    centred(g, LABEL_ROW, label(view), col(look.ramp, look.label))
    local hint = view.hint or (view.phase == "waiting" and WAITING_HINT or nil)
    if hint then centred(g, HINT_ROW, hint, col(look.ramp, look.hint)) end
    g:draw(0, 0)
    Lcd.draw(self.disp, Timer.clock_text(view.remaining_ms), DIGITS_X, DIGITS_Y,
        self:digit_colour(view, t_s), self.shadow)
end

-- Transitions (a lotus snapping into bloom, the koi diving) come with the koi.
function Scene:event(ev, view) end

return Scene
