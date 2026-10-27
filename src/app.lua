-- The app: frame loop, input, chime, settings, leaving and resuming.
-- Touches no picocalc at load; everything arrives through App.new.

local Timer = require("src.timer")
local Settings = require("src.settings")
local Session = require("src.session")
local Keys = require("src.keys")
local Chime = require("src.chime")

local App = {}
App.__index = App

App.SCENE = "koi"
local CONFIRM_MS = 2000
local SAVE_EVERY_MS = 60000
local IDLE_EVERY_MS = 5000
local FRAME_MS = 33
local FALLBACK_TOAST = "Update PicoDeck to change timer lengths"

-- The chime for the last unskipped sprint or break that ended, if any.
function App.chime_for(events)
    local kind
    for _, ev in ipairs(events) do
        if not ev.skipped then
            if ev.type == "focus_done" then
                kind = "long"
            elseif ev.type == "break_done" then
                kind = "short"
            end
        end
    end
    return kind
end

function App.needs_confirm(action, timer, settings)
    if action == "skip" or action == "restart" then return true end
    if action == "exit" then return settings.on_exit == "end" and timer:in_progress() end
    return false
end

function App.new(pc, app_id, app_dir)
    local self = setmetatable({ pc = pc, app_dir = app_dir }, App)
    local sys = pc.sys
    self.log = function(s) sys.log(s) end

    self.settings = Settings.load(pc.config)
    self.session = Session.new(pc.fs, pc.json, pc.fs.appPath("session.json"))

    local timer
    if self.settings.on_exit == "pause" then
        local snap = self.session:load()
        if snap then timer = Timer.restore(snap, Settings.lengths(self.settings)) end
    else
        self.session:clear()
    end
    self.timer = timer or Timer.new(Settings.lengths(self.settings))

    local registered = Settings.register(sys, self.settings, function(key, value)
        self:on_change(key, value)
    end)
    if not registered then
        self.log("BT:FALLBACK")
        pc.ui.toast(FALLBACK_TOAST)
    end

    local sample, err
    if pc.sound then
        sample, err = pc.sound.sample(app_dir .. "/assets/bell.wav")
    else
        err = "no audio"
    end
    if sample then
        self.chime, err = Chime.new(function() return pc.sound.sampleplayer(sample) end)
    end
    if not self.chime then self.log("BT:NOSOUND " .. tostring(err)) end

    local Scene = require("src.scenes." .. App.SCENE .. ".scene")
    self.scene = Scene.new(pc, app_dir)
    self.confirm = Keys.new(CONFIRM_MS)
    self.keys = Keys.new_filter()
    self.btn = { ENTER = pc.input.BTN_ENTER, ESC = pc.input.BTN_ESC }
    return self
end

-- Log events, hand them to the scene, save when resuming is on.
function App:handle(events, now)
    for _, ev in ipairs(events) do
        self.log("BT:EVENT " .. ev.type)
        self.scene:event(ev, self.timer:view(now))
    end
    local kind = App.chime_for(events)
    if kind then
        self.log("BT:CHIME " .. kind)
        if self.chime then self.chime:play(kind, now) end
    end
    if #events > 0 and self.settings.on_exit == "pause" then self:save(now) end
end

-- Run the timer to `now` and handle what ended.
function App:advance(now)
    self:handle(self.timer:update(now), now)
end

-- A failed save is logged and tried again by the next event or the next
-- periodic save, not every frame.
function App:save(now)
    self:advance(now)
    self.last_save = now
    local ok, saved = pcall(self.session.save, self.session, self.timer:snapshot(now))
    if not (ok and saved) then self.log("BT:SAVEFAIL") end
end

function App:on_change(key, value)
    local s = self.settings
    s[key] = value
    self.log("BT:SET " .. key .. "=" .. tostring(value))
    Settings.save(self.pc.config, s)
    self.timer:set_lengths(Settings.lengths(s))
    if key == "on_exit" then
        if value == "pause" then
            self:save(self.pc.sys.getTimeMs())
        else
            self.session:clear()
        end
    end
end

-- Apply one action. Returns true when the app should leave.
function App:apply(action, now)
    local needs = App.needs_confirm(action, self.timer, self.settings)
    if not self.confirm:press(action, now, needs) then
        self.log("BT:HINT " .. action)
        return false
    end
    if action == "exit" then return true end
    local evs
    if action == "enter" then
        evs = self.timer:enter(now)
    elseif action == "skip" then
        evs = self.timer:skip(now)
    else
        evs = self.timer:restart(now)
    end
    self:handle(evs, now)
    return false
end

function App:leave(now)
    if self.settings.on_exit == "pause" then
        self:save(now)
    else
        self.session:clear()
    end
    self.log("BT:EXIT " .. self.settings.on_exit)
end

-- One frame at time `now` (without the pacing sleep). Returns true when the
-- app should exit.
function App:step(now)
    local pc = self.pc
    local sys, input = pc.sys, pc.input
    if not self.start then
        self.start, self.last, self.last_idle, self.last_save = now, now, now, now
    end
    input.update()
    self:advance(now)

    local leaving = false
    while true do
        local ev = input.pollEvent()
        if not ev then break end
        local action = self.keys:action_for(ev, self.btn)
        if action and not leaving then
            leaving = self:apply(action, now)
        end
    end
    if leaving then
        self:leave(now)
        return true
    end

    if self.settings.on_exit == "pause" and self.timer.phase ~= "waiting"
        and not self.timer.paused and now - self.last_save >= SAVE_EVERY_MS then
        self:save(now)
    end
    if self.chime then self.chime:update(now) end

    local view = self.timer:view(now)
    view.hint = Keys.HINT[self.confirm:armed(now)]
    local dt_ms = now - self.last
    self.scene:frame(view, (now - self.start) / 1000, dt_ms / 1000, dt_ms)
    self.last = now
    pc.display.flush()

    if not self.ready then
        self.ready = true
        self.log(string.format("BT:READY phase=%s paused=%s remaining=%d",
            view.phase, tostring(view.paused), view.remaining_ms))
    end
    if now - self.last_idle >= IDLE_EVERY_MS then
        sys.resetIdleTimer()
        self.last_idle = now
    end
    return false
end

function App:run()
    local sys = self.pc.sys
    while true do
        local frame_start = sys.getTimeMs()
        if self:step(frame_start) then return end
        sys.sleep(math.max(1, FRAME_MS - (sys.getTimeMs() - frame_start)))
    end
end

return App
