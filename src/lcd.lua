-- Seven-segment LCD digits drawn with fillRect. No ghost (unlit) segments.

local Lcd = {}

Lcd.DIGIT_W, Lcd.DIGIT_H, Lcd.SEG, Lcd.GAP, Lcd.COLON_W = 26, 44, 5, 6, 10

local SEGMENTS = { -- a b c d e f g
    ["0"] = "1111110", ["1"] = "0110000", ["2"] = "1101101", ["3"] = "1111001",
    ["4"] = "0110011", ["5"] = "1011011", ["6"] = "1011111", ["7"] = "1110000",
    ["8"] = "1111111", ["9"] = "1111011",
}

function Lcd.width(text)
    local total = 0
    for i = 1, #text do
        total = total + (text:sub(i, i) == ":" and Lcd.COLON_W or Lcd.DIGIT_W + Lcd.GAP)
    end
    return total - Lcd.GAP
end

-- The lit segments as { {x, y, w, h}, ... }, the text's left edge at x.
function Lcd.rects(text, x, y)
    local dw, dh, t, gap = Lcd.DIGIT_W, Lcd.DIGIT_H, Lcd.SEG, Lcd.GAP
    local out = {}
    local function add(x0, y0, w, h) out[#out + 1] = { x0, y0, w, h } end
    local top, mid, bot = y, y + (dh - t) // 2, y + dh - t
    for i = 1, #text do
        local c = text:sub(i, i)
        if c == ":" then
            add(x + 2, y + 12, t, t)
            add(x + 2, y + 28, t, t)
            x = x + Lcd.COLON_W
        else
            local s = SEGMENTS[c]
            if s then
                local function on(n) return s:sub(n, n) == "1" end
                local rx = c == "1" and x + (dw - t) // 2 or x + dw - t
                local lx = c == "1" and rx or x
                if on(1) then add(x + t + 1, top, dw - 2 * t - 2, t) end
                if on(2) then add(rx, top + 1, t, mid - top - 1) end
                if on(3) then add(rx, mid + t, t, bot - mid - t) end
                if on(4) then add(x + t + 1, bot, dw - 2 * t - 2, t) end
                if on(5) then add(lx, mid + t, t, bot - mid - t) end
                if on(6) then add(lx, top + 1, t, mid - top - 1) end
                if on(7) then add(x + t + 1, mid, dw - 2 * t - 2, t) end
            end
            x = x + dw + gap
        end
    end
    return out
end

-- Draw centred on cx; each rect gets a shadow at (+1, +2) first.
function Lcd.draw(display, text, cx, y, color, shadow)
    for _, r in ipairs(Lcd.rects(text, cx - Lcd.width(text) // 2, y)) do
        display.fillRect(r[1] + 1, r[2] + 2, r[3], r[4], shadow)
        display.fillRect(r[1], r[2], r[3], r[4], color)
    end
end

return Lcd
