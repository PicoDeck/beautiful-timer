local T = require("tests.t")
local Chime = require("src.chime")

local function seq(...) local v, i = { ... }, 0 return function() i = i % #v + 1 return v[i] end end
local function in_scale(r) for _, s in ipairs(Chime.SCALE) do if s == r then return true end end return false end
local function fake()
  local f = { calls = {} }
  function f:playAt(when, vol, rightvol, rate) self.calls[#self.calls + 1] = { when, vol, rightvol, rate } end
  return f
end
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
    local s = fake(); local c = Chime.new(s, seq(0.1, 0.7, 0.3))
    local p = c:play("short", 1000)
    c:update(1000)
    T.eq(#s.calls, 1); T.eq(s.calls[1][1], 0); T.eq(s.calls[1][3], 0); T.eq(s.calls[1][4], p[1].rate)
    T.eq(s.calls[1][2], p[1].vol)
    c:update(1000 + p[2].at_ms); T.eq(#s.calls, 2)
    c:update(1000 + p[2].at_ms); T.eq(#s.calls, 2)
  end,
  test_play_replaces_phrase = function()
    local s = fake(); local c = Chime.new(s, seq(0.1, 0.7, 0.3))
    c:play("long", 0); c:update(0)
    local p = c:play("short", 100); c:update(100)
    T.eq(#s.calls, 2); T.eq(s.calls[2][4], p[1].rate)
    c:update(100 + 99999); T.eq(#s.calls, 4)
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
}
