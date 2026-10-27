local T = require("tests.t")
local Lcd = require("src.lcd")

return {
  test_constants = function()
    T.eq(Lcd.DIGIT_W, 26)
    T.eq(Lcd.DIGIT_H, 44)
    T.eq(Lcd.SEG, 5)
    T.eq(Lcd.GAP, 6)
    T.eq(Lcd.COLON_W, 10)
  end,
  test_width = function()
    T.eq(Lcd.width("25:00"), 132)
    T.eq(Lcd.width("1"), 26)
  end,
  test_eight_has_seven_segments = function()
    T.eq(#Lcd.rects("8", 0, 0), 7)
  end,
  test_one_is_centred = function()
    local r = Lcd.rects("1", 0, 0)
    T.eq(#r, 2)
    T.eq(r[1][1], 10)
    T.eq(r[2][1], 10)
  end,
  test_colon = function()
    local r = Lcd.rects(":", 0, 0)
    T.eq(#r, 2)
    for i, y in ipairs({ 12, 28 }) do
      T.eq(r[i][1], 2)
      T.eq(r[i][2], y)
      T.eq(r[i][3], 5)
      T.eq(r[i][4], 5)
    end
  end,
  test_advance = function()
    local r = Lcd.rects("88", 0, 0)
    local minx = math.huge
    for i = 8, #r do minx = math.min(minx, r[i][1]) end
    T.eq(minx, 32)
  end,
  test_draw_calls_shadow_then_colour = function()
    local calls = {}
    local fake = { fillRect = function(x, y, w, h, c) calls[#calls + 1] = { x, y, w, h, c } end }
    Lcd.draw(fake, "1", 160, 0, 7, 9)
    T.eq(#calls, 4)
    T.eq(calls[1][5], 9)
    T.eq(calls[2][5], 7)
    T.eq(calls[3][5], 9)
    T.eq(calls[4][5], 7)
    T.eq(calls[2][1], 157)
    T.eq(calls[1][1], 158)
    T.eq(calls[1][2], calls[2][2] + 2)
  end,
  test_probe_pixels_are_lit = function()
    local function lit(text, px, py)
      for _, r in ipairs(Lcd.rects(text, 160 - Lcd.width(text) // 2, 124)) do
        if px >= r[1] and px < r[1] + r[3] and py >= r[2] and py < r[2] + r[4] then return true end
      end
      return false
    end
    T.ok(lit("11:24", 106, 133))
    T.ok(lit("03:12", 106, 126))
    T.ok(lit("25:00", 96, 155))
  end,
}
