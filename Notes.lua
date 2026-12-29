local _, ns = ...
local M = ns.M

-- A short note per pen pal, set in the edit popup and shown at the bottom of the pen pal's tooltip.

-- Short, like a friend note.
M.NOTE_MAX = 48

-- Adds the note to a tooltip that's being built, if the pen pal has a note. Call it last: like the
-- flavor text on an item, it's free text in quotes and gold, so it reads as yours and not the game's,
-- and it wraps so a long note sits under the rest instead of stretching the tooltip.
function M.AddNoteLine(tooltip, note)
    if note then
        local c = NORMAL_FONT_COLOR
        tooltip:AddLine('"' .. note .. '"', c.r, c.g, c.b, true)
    end
end
