-- Key events to actions, and the press-twice confirmation.

local Keys = {}

Keys.HINT = {
    skip = "press S again to skip",
    restart = "press R again to restart",
    exit = "press ESC again to end the session",
}

function Keys.action_for(ev, btn)
    if ev.type ~= "down" or ev["repeat"] then return nil end
    if ev.button ~= nil then
        if ev.button == btn.ENTER then return "enter" end
        if ev.button == btn.ESC then return "exit" end
    end
    if ev.key == 115 or ev.key == 83 then return "skip" end
    if ev.key == 114 or ev.key == 82 then return "restart" end
    return nil
end

local Confirm = {}
Confirm.__index = Confirm

function Keys.new(window_ms)
    return setmetatable({ window = window_ms }, Confirm)
end

-- True: act now. False: this press armed the action.
function Confirm:press(action, now, needs_confirm)
    if not needs_confirm then
        self.action = nil
        return true
    end
    if self.action == action and now - self.at <= self.window then
        self.action = nil
        return true
    end
    self.action, self.at = action, now
    return false
end

function Confirm:armed(now)
    if self.action and now - self.at <= self.window then return self.action end
    return nil
end

function Confirm:cancel()
    self.action = nil
end

return Keys
