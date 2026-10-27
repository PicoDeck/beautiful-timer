-- Wind chime: schedules a phrase of bell strikes. Pure logic: the sample
-- players come from an injected factory (each needs :setVolume, :setRate
-- and :play), so there is no picocalc here.
--
-- The chime makes a pool of players once and keeps them: a player that is
-- collected stops its sound, and the mixer has only 8 voices.
--
-- Times are integer milliseconds; `now - start` is wrap-safe on 32-bit ints.

local Chime = {}
Chime.__index = Chime

Chime.SCALE = { 1, 9 / 8, 5 / 4, 3 / 2, 5 / 3, 2 }
Chime.VOL_MIN, Chime.VOL_MAX = 28, 45
Chime.POOL = 6      -- players, taken in turn; a strike rings about 2 s
Chime.LATE_MS = 250 -- a strike later than this is dropped

local STRIKES = { long = 6, short = 3 }

-- Gap is 250..520 ms, so 5 gaps end by 2600 ms and 2 gaps by 1040 ms.
function Chime.phrase(kind, rnd)
    local n = assert(STRIKES[kind], "unknown phrase kind")
    local scale, p, at, prev = Chime.SCALE, {}, 0, nil
    for i = 1, n do
        -- Draw from the scale without the previous note: no repeats and
        -- no retry loop, whatever rnd returns.
        local pool = {}
        for _, r in ipairs(scale) do if r ~= prev then pool[#pool + 1] = r end end
        prev = pool[math.floor(rnd() * #pool) + 1]
        if i > 1 then at = at + math.floor(250 + rnd() * 270) end
        p[i] = {
            at_ms = at,
            rate = prev,
            vol = Chime.VOL_MIN + math.floor(rnd() * (Chime.VOL_MAX - Chime.VOL_MIN + 1)),
        }
    end
    return p
end

-- make_player() returns a player, or nil and an error. Returns nil and the
-- error when it gives none at all.
function Chime.new(make_player, rnd)
    local players, err = {}, nil
    for i = 1, Chime.POOL do
        local ok, p, e = pcall(make_player)
        if not (ok and p) then
            err = ok and e or p
            break
        end
        players[i] = p
    end
    if #players == 0 then return nil, tostring(err or "no sample player") end
    return setmetatable({ players = players, turn = 1, rnd = rnd or math.random }, Chime)
end

function Chime:play(kind, now)
    local p = Chime.phrase(kind, self.rnd)
    self.strikes, self.start, self.next = p, now, 1
    return p
end

local function strike(player, k)
    player:setVolume(k.vol)
    player:setRate(k.rate)
    player:play(1)
end

-- Rings the strikes now due on the next players in turn. One that is over
-- LATE_MS late (the app was held up, say by the system menu) is dropped,
-- so overdue bells never ring together. A player that fails is skipped.
function Chime:update(now)
    local p = self.strikes
    if not p then return end
    while p[self.next] and now - self.start >= p[self.next].at_ms do
        local k = p[self.next]
        self.next = self.next + 1
        if now - self.start - k.at_ms <= Chime.LATE_MS then
            local players = self.players
            local player = players[self.turn]
            self.turn = self.turn % #players + 1
            pcall(strike, player, k)
        end
    end
    if not p[self.next] then self.strikes = nil end
end

return Chime
