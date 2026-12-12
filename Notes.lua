local _, ns = ...
local M = ns.M

-- A short note per pen pal, set from a game popup on the right-click menu like a friend note, and
-- shown at the bottom of the pen pal's tooltip.

-- Short, like a friend note. The popup's edit box holds notes to this many letters.
local NOTE_MAX = 48

-- Adds the note to a tooltip that's being built, if the pen pal has a note. Call it last: like the
-- flavor text on an item, it's free text in quotes and gold, so it reads as yours and not the game's,
-- and it wraps so a long note sits under the rest instead of stretching the tooltip.
function M.AddNoteLine(tooltip, note)
    if note then
        local c = NORMAL_FONT_COLOR
        tooltip:AddLine('"' .. note .. '"', c.r, c.g, c.b, true)
    end
end

local function EditBoxOf(dialog)
    return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
end

local function Save(dialog, name)
    M.SetNote(name, EditBoxOf(dialog):GetText())
end

StaticPopupDialogs.PENPALS_SET_NOTE = {
    text = "Set a note for %s",
    button1 = ACCEPT,
    button2 = CANCEL,
    hasEditBox = 1,
    maxLetters = NOTE_MAX,
    editBoxWidth = 260,
    OnShow = function(self, name)
        local info = M.GetContact(name)
        local box = EditBoxOf(self)
        box:SetText(info and info.note or "")
        box:HighlightText()
        box:SetFocus()
    end,
    OnAccept = function(self, name) Save(self, name) end,
    EditBoxOnEnterPressed = function(self, name)
        local dialog = self:GetParent()
        Save(dialog, name)
        dialog:Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

function M.ShowNotePopup(name)
    local info = M.GetContact(name)
    if info then StaticPopup_Show("PENPALS_SET_NOTE", info.name, nil, info.name) end
end
