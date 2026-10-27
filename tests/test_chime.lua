local T = require("tests.t")
local Chime = require("src.chime")

local function seq(...) local v, i = { ... }, 0 return function() i = i % #v + 1 return v[i] end end
local function in_scale(r) for _, s in ipairs(Chime.SCALE) do if s == r then return true end end return false end
-- A sample-player factory. f.made counts the players made; f.log records
-- each strike as { id, vol, rate, repeat }. opts.limit: players after that
-- many come back nil (the mixer's voices are taken); opts.raise[id]: that
-- player's play raises.
local function players(opts)
  opts = opts or {}
  local f = { made = 0, log = {} }
  function f.make()
    f.made = f.made + 1
    if opts.limit and f.made > opts.limit then return nil, "at most 8 sampleplayers" end
    local id, p = f.made, {}
    function p:setVolume(v) self.vol = v end
    function p:setRate(r) self.rate = r end
    function p:play(n)
      if opts.raise and opts.raise[id] then error("failed to play") end
      f.log[#f.log + 1] = { id = id, vol = self.vol, rate = self.rate, n = n }
      return true
    end
    return p
  end
  return f
end
local function ids(f) local o = {} for i, s in ipairs(f.log) do o[i] = s.id end return table.concat(o, ",") end
-- Updates at each strike's own time, so none is late.
local function ring(c, p, start) for _, k in ipairs(p) do c:update(start + k.at_ms) end end
local function gaps_ok(p)
  for i = 2, #p do
    local g = p[i].at_ms - p[i - 1].at_ms
    T.ok(g >= 250 and g <= 700, "gap " .. g)
  end
end

return {
  test_long_phrase_shape = function()
    local p = Chime.phrase("long", seq(0.1, 0.7, 0.3, 0.9, 0.5))
    T.eq(#p, 6); T.eq(p[1].at_ms, 0); T.ok(p[#p].at_ms <= 2600); gaps_ok(p)
  end,
  test_short_phrase_is_about_half = function()
    local p = Chime.phrase("short", seq(0.1, 0.7, 0.3, 0.9, 0.5))
    T.eq(#p, 3); T.ok(p[#p].at_ms <= 1300)
  end,
  test_bounds_hold_for_worst_case_rnd = function()
    local top = function() return 0.999 end
    local l, s = Chime.phrase("long", top), Chime.phrase("short", top)
    T.ok(l[#l].at_ms <= 2600, "long " .. l[#l].at_ms)
    T.ok(s[#s].at_ms <= 1300, "short " .. s[#s].at_ms)
    gaps_ok(l); gaps_ok(s)
  end,
  test_rates_from_scale_no_repeats = function()
    for _, rnd in ipairs({ seq(0.1, 0.7, 0.3, 0.9, 0.5), function() return 0 end, function() return 0.999 end }) do
      local p = Chime.phrase("long", rnd)
      for i, k in ipairs(p) do
        T.ok(in_scale(k.rate), "rate in scale")
        if i > 1 then T.ok(k.rate ~= p[i - 1].rate, "repeat at " .. i) end
      end
    end
  end,
  test_volumes_gentle = function()
    local p = Chime.phrase("long", seq(0, 0.999, 0.5, 0.2))
    for _, k in ipairs(p) do T.ok(k.vol >= Chime.VOL_MIN and k.vol <= Chime.VOL_MAX, "vol " .. k.vol) end
  end,
  test_update_plays_due_strikes_once = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    local p = c:play("short", 1000)
    c:update(1000)
    T.eq(#f.log, 1); T.eq(f.log[1].rate, p[1].rate); T.eq(f.log[1].vol, p[1].vol); T.eq(f.log[1].n, 1)
    c:update(1000 + p[2].at_ms); T.eq(#f.log, 2)
    c:update(1000 + p[2].at_ms); T.eq(#f.log, 2)
  end,
  test_play_replaces_phrase = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    c:play("long", 0); c:update(0)
    local p = c:play("short", 100); c:update(100)
    T.eq(#f.log, 2); T.eq(f.log[2].rate, p[1].rate)
    ring(c, p, 100); T.eq(#f.log, 4)
  end,
  -- A player that is collected stops its sound, and the mixer has 8 voices:
  -- the chime makes its players once and keeps them.
  test_the_pool_is_made_once = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    T.eq(f.made, Chime.POOL); T.eq(Chime.POOL, 6)
    ring(c, c:play("long", 0), 0)
    ring(c, c:play("short", 5000), 5000)
    T.eq(#f.log, 9)
    T.eq(f.made, Chime.POOL, "no player made per strike")
  end,
  test_strikes_cycle_through_the_pool = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    local p = c:play("long", 0); ring(c, p, 0)
    T.eq(ids(f), "1,2,3,4,5,6")
    for i, k in ipairs(p) do T.eq(f.log[i].vol, k.vol); T.eq(f.log[i].rate, k.rate) end
    ring(c, c:play("short", 5000), 5000)
    T.eq(ids(f), "1,2,3,4,5,6,1,2,3")
  end,
  test_a_raising_player_does_not_propagate = function()
    local f = players({ raise = { [2] = true } }); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    local p = c:play("short", 0)
    ring(c, p, 0)
    T.eq(ids(f), "1,3")
    T.eq(c.strikes, nil, "the phrase ran out")
  end,
  test_a_short_pool_still_chimes = function()
    local f = players({ limit = 2 }); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    ring(c, c:play("long", 0), 0)
    T.eq(ids(f), "1,2,1,2,1,2")
  end,
  test_no_player_no_chime = function()
    local c, err = Chime.new(players({ limit = 0 }).make)
    T.eq(c, nil); T.ok(err:find("sampleplayers", 1, true), err)
    c, err = Chime.new(function() error("no sound api") end)
    T.eq(c, nil); T.ok(err:find("no sound api", 1, true), err)
  end,
  -- After the system menu closes mid-phrase, the overdue strikes would all
  -- ring in one frame: those more than 250 ms late are dropped.
  test_late_strikes_are_dropped = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    local p = c:play("long", 0)
    c:update(0)
    c:update(p[6].at_ms + 100)          -- 2-5 are over 250 ms late, 6 is 100
    T.eq(#f.log, 2); T.eq(f.log[2].rate, p[6].rate)
    T.eq(c.strikes, nil)
  end,
  test_a_strike_250_ms_late_still_rings = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    local p = c:play("short", 0)
    c:update(250)
    T.eq(#f.log, 1, "strike 1 at 250 ms late")
    c:update(p[2].at_ms + 251)
    T.eq(#f.log, 1, "strike 2 at 251 ms late")
  end,
  test_a_phrase_all_late_is_silent = function()
    local f = players(); local c = Chime.new(f.make, seq(0.1, 0.7, 0.3))
    c:play("long", 0)
    c:update(10000)
    T.eq(#f.log, 0); T.eq(c.strikes, nil)
  end,
  test_bell_wav_header = function()
    local f = assert(io.open("assets/bell.wav", "rb")); local d = f:read("a"); f:close()
    T.eq(d:sub(1, 4), "RIFF"); T.eq(d:sub(9, 12), "WAVE"); T.eq(d:sub(13, 16), "fmt ")
    local fmt, ch, rate, _, _, bits = string.unpack("<I2I2I4I4I2I2", d, 21)
    T.eq(fmt, 1); T.eq(ch, 1); T.eq(rate, 16000); T.eq(bits, 16)
    T.eq(d:sub(37, 40), "data")
    local size = string.unpack("<I4", d, 41)
    T.ok(size <= 65536); T.eq(size, #d - 44)
  end,
  -- The last 50 ms (800 samples) fade linearly to silence: no click.
  test_bell_wav_tail_fades_out = function()
    local f = assert(io.open("assets/bell.wav", "rb")); local d = f:read("a"); f:close()
    local n = (#d - 44) // 2
    local function sample(i) return (string.unpack("<i2", d, 45 + 2 * i)) end
    T.eq(sample(n - 1), 0, "the last sample")
    for k = 0, 800 do
      local v = sample(n - 1 - k)
      T.ok(math.abs(v) <= 32767 * k / 800 + 1, string.format("%d at %d from the end", v, k))
    end
    local loud = 0
    for k = 801, 1600 do loud = math.max(loud, math.abs(sample(n - 1 - k))) end
    T.ok(loud > 100, "still ringing before the fade: " .. loud)
  end,
}
