-- The corner lotuses, the session clock: a closed bud on each corner pad,
-- the current sprint's opening in stages as the sprint runs, and a pink star
-- of petals with a yellow centre once that sprint is done.

local Lotus = {}

-- The bud's stage while its sprint runs: 0 (closed), 1 from a third of the
-- way, 2 from two thirds. Stage 3 is the bloom.
function Lotus.stage(progress)
    if progress >= 2 / 3 then return 2 end
    if progress >= 1 / 3 then return 1 end
    return 0
end

-- Corner i's stage for the view: bloomed sprints are in bloom, the running
-- sprint's bud opens with its progress, the rest are closed.
function Lotus.corner_stage(view, i)
    if i <= view.bloomed then return 3 end
    if i == view.sprint and view.phase == "focus" then return Lotus.stage(view.progress) end
    return 0
end

-- Art for each stage; the "@" sits on the pad's centre cell.
local ART = {
    [0] = { "", "   ^", "  (@)" },
    [1] = { "", "  \\^/", "  (@)" },
    [2] = { "   .", " \\\\|//", " -(@)-" },
    [3] = { "   ^", "  \\|/", "<=*@*=>", "  /|\\", "   v" },
}
-- The petals' brightness for each bud stage: dark rose while closed.
local BUD = { [0] = 0.25, 0.45, 0.62 }

-- A level lifted toward 1 by glow (0-1).
local function lift(level, glow) return level + (1 - level) * glow end

local function colours(col, stage, chr, r, c, glow)
    local bloom = stage == 3
    if chr == "@" then
        if bloom then return col("EYE", 1), col("FLOWER", lift(0.55, glow)) end
        return col("EYE", 0.55), nil
    end
    if bloom then
        local dr, dc = math.abs(r - 3), math.abs(c - 4)
        local fg = col("FLOWER", lift(chr == "*" and 0.98 or 0.85, glow))
        if dr + dc > 2 then return fg, nil end
        return fg, col("FLOWER", lift((dr == 0 and dc <= 1) and 0.5 or 0.36, glow))
    end
    if chr == "(" or chr == ")" then return col("PAD", 0.98), nil end
    return col("FLOWER", BUD[stage]), nil
end

-- Draws the lotus at `stage` (0-3) on the pad centred on cell (x, y). A
-- bloom's `glow` (0-1, default 0) brightens it toward white-pink.
function Lotus.draw(grid, col, x, y, stage, glow)
    glow = glow or 0
    local art = ART[stage]
    for r = 1, #art do
        local line = art[r]
        for c = 1, #line do
            local chr = line:sub(c, c)
            if chr ~= " " then
                local fg, bg = colours(col, stage, chr, r, c, glow)
                grid:set(x + c - 4, y + r - 3, chr, fg, bg)
            end
        end
    end
end

return Lotus
