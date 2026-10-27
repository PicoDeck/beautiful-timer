-- Pomodoro state machine. Pure logic: no picocalc, no drawing.
--
-- Times are integer milliseconds. The device has 32-bit integers, so `now`
-- (getTimeMs) wraps negative; `now - start_ms` still comes out right in
-- integer arithmetic. Only progress is a float.

local MS_PER_MIN = 60000

local Timer = {}
Timer.__index = Timer

local function to_ms(lengths)
    return {
        focus = lengths.focus * MS_PER_MIN,
        short = lengths.short * MS_PER_MIN,
        long = lengths.long * MS_PER_MIN,
    }
end

function Timer.new(lengths)
    local self = setmetatable({}, Timer)
    self.lengths = to_ms(lengths)
    self.phase = "waiting"
    self.paused = false
    self.sprint = 1
    self.bloomed = 0
    self.start_ms = 0
    self.elapsed_ms = 0
    self.length_ms = self.lengths.focus
    return self
end

function Timer:set_lengths(lengths)
    self.lengths = to_ms(lengths)
    if self.phase == "waiting" then self.length_ms = self.lengths.focus end
end

-- Elapsed milliseconds in the current phase, clamped to [0, length_ms].
function Timer:_elapsed(now)
    local e
    if self.phase == "waiting" then
        e = 0
    elseif self.paused then
        e = self.elapsed_ms
    else
        e = now - self.start_ms
    end
    if e < 0 then e = 0 end
    if e > self.length_ms then e = self.length_ms end
    return e
end

function Timer:_start(phase, length_ms, start_ms)
    self.phase = phase
    self.length_ms = length_ms
    self.paused = false
    self.start_ms = start_ms
    self.elapsed_ms = 0
end

function Timer:_wait()
    self.phase = "waiting"
    self.paused = false
    self.elapsed_ms = 0
    self.length_ms = self.lengths.focus
end

-- Ends the current (focus or break) phase; the next one starts at next_start.
function Timer:_end_phase(skipped, next_start, evs)
    if self.phase == "focus" then
        self.bloomed = self.sprint
        evs[#evs + 1] = { type = "focus_done", sprint = self.sprint, skipped = skipped }
        if self.sprint == 4 then
            self:_start("long", self.lengths.long, next_start)
        else
            self:_start("short", self.lengths.short, next_start)
        end
    else
        local long = self.phase == "long"
        evs[#evs + 1] = { type = "break_done", long = long, skipped = skipped }
        if long then
            self.sprint, self.bloomed = 1, 0
        else
            self.sprint = self.sprint + 1
        end
        self:_wait()
    end
end

function Timer:enter(now)
    local evs = {}
    if self.phase == "waiting" then
        self:_start("focus", self.lengths.focus, now)
        evs[1] = { type = "began" }
    elseif self.paused then
        self.paused = false
        self.start_ms = now - self.elapsed_ms
        evs[1] = { type = "resumed" }
    else
        self.elapsed_ms = self:_elapsed(now)
        self.paused = true
        evs[1] = { type = "paused" }
    end
    return evs
end

function Timer:skip(now)
    local evs = {}
    if self.phase ~= "waiting" then self:_end_phase(true, now, evs) end
    return evs
end

function Timer:restart()
    self.sprint, self.bloomed = 1, 0
    self:_wait()
    return { { type = "restarted" } }
end

function Timer:update(now)
    local evs = {}
    while self.phase ~= "waiting" and not self.paused
        and now - self.start_ms >= self.length_ms do
        self:_end_phase(false, self.start_ms + self.length_ms, evs)
    end
    return evs
end

function Timer:view(now)
    local e = self:_elapsed(now)
    return {
        phase = self.phase,
        paused = self.paused,
        sprint = self.sprint,
        bloomed = self.bloomed,
        progress = e / self.length_ms,
        remaining_ms = self.length_ms - e,
        length_ms = self.length_ms,
    }
end

function Timer:in_progress()
    return not (self.phase == "waiting" and self.sprint == 1 and self.bloomed == 0)
end

function Timer:snapshot(now)
    return {
        v = 1,
        phase = self.phase,
        sprint = self.sprint,
        bloomed = self.bloomed,
        elapsed_ms = self:_elapsed(now),
        length_ms = self.length_ms,
    }
end

local function is_int(x) return math.type(x) == "integer" end

function Timer.restore(snap, lengths)
    if type(snap) ~= "table" then return nil, "not a table" end
    if snap.v ~= 1 then return nil, "unknown version" end
    local phase, sprint, bloomed = snap.phase, snap.sprint, snap.bloomed
    if not (is_int(sprint) and is_int(bloomed) and is_int(snap.elapsed_ms) and is_int(snap.length_ms)) then
        return nil, "fields must be integers"
    end
    if sprint < 1 or sprint > 4 then return nil, "bad sprint" end
    if phase == "focus" or phase == "waiting" then
        if bloomed ~= sprint - 1 then return nil, "inconsistent bloomed" end
    elseif phase == "short" then
        if bloomed ~= sprint or sprint > 3 then return nil, "inconsistent bloomed" end
    elseif phase == "long" then
        if sprint ~= 4 or bloomed ~= 4 then return nil, "inconsistent bloomed" end
    else
        return nil, "bad phase"
    end
    if snap.length_ms <= 0 or snap.elapsed_ms < 0 or snap.elapsed_ms > snap.length_ms then
        return nil, "bad times"
    end
    local self = Timer.new(lengths)
    self.phase, self.sprint, self.bloomed = phase, sprint, bloomed
    if phase == "waiting" then
        self.length_ms = self.lengths.focus
    else
        self.length_ms = snap.length_ms
        self.elapsed_ms = snap.elapsed_ms
        self.paused = true
    end
    return self
end

function Timer.clock_text(remaining_ms)
    local s = (remaining_ms + 999) // 1000
    return string.format("%02d:%02d", s // 60, s % 60)
end

return Timer
