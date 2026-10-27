-- Key events to actions, and the press-twice confirmation.

local Keys = {}

Keys.HINT = {
    skip = "press S again to skip",
    restart = "press R again to restart",
    exit = "press ESC again to end the session",
}

-- The action a key stands for, whatever the event: S and s are one key,
-- R and r one, Enter and Esc go by their button.
local function key_action(ev, btn)
    if ev.button ~= nil then
        if ev.button == btn.ENTER then return "enter" end
        if ev.button == btn.ESC then return "exit" end
    end
    if ev.key == 115 or ev.key == 83 then return "skip" end
    if ev.key == 114 or ev.key == 82 then return "restart" end
    return nil
end

-- One event on its own: a fresh down is a press. Repeats the event flags
-- are ignored; the keyboard's unflagged ones need a Keys.new_filter().
function Keys.action_for(ev, btn)
    if ev.type ~= "down" or ev["repeat"] then return nil end
    return key_action(ev, btn)
end

-- The real keyboard repeats a held letter or Enter as plain downs every
-- 100 ms (no repeat flag, no up between); only its release sends an up. A
-- filter tracks which keys are held, so a held key is one press.
local Filter = {}
Filter.__index = Filter

function Keys.new_filter()
    return setmetatable({ held = {} }, Filter)
end

function Filter:action_for(ev, btn)
    local action = key_action(ev, btn)
    if not action then return nil end
    if ev.type == "up" then
        self.held[action] = nil
        return nil
    end
    if ev.type ~= "down" or ev["repeat"] or self.held[action] then return nil end
    self.held[action] = true
    return action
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
