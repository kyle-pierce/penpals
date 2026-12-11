local _, ns = ...
local M = ns.M

-- A short note per pen pal, set and shown the way the Friends list does it: a game popup from
-- the right-click menu, and one line with the note icon in the pen pal's tooltip.

local NOTE_ICON = "|TInterface\\FriendsFrame\\UI-FriendsFrame-Note:14:12:0:0|t "

-- Adds the note line to a tooltip that's being built, if the pen pal has a note.
function M.AddNoteLine(tooltip, note)
    if note then tooltip:AddLine(NOTE_ICON .. note, 1, 1, 1, true) end
end

local function EditBoxOf(dialog)
    return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
end

local function Save(dialog, name)
    M.SetNote(name, EditBoxOf(dialog):GetText())
end

StaticPopupDialogs.PENPALS_SET_NOTE = {
    text = "Set a note for %s",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL or "Cancel",
    hasEditBox = 1,
    maxLetters = M.NOTE_MAX,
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
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

function M.ShowNotePopup(name)
    local info = M.GetContact(name)
    if info then StaticPopup_Show("PENPALS_SET_NOTE", info.name, nil, info.name) end
end

---------------------------------------------------------------------------
-- The game's player tooltip: mouse over a pen pal anywhere and their note is there
---------------------------------------------------------------------------

local function AddToUnitTooltip(tooltip)
    if tooltip ~= GameTooltip or not M.db then return end
    local _, unit = tooltip:GetUnit()
    if not (unit and UnitIsPlayer(unit)) then return end
    local info = M.GetContact(M.UnitFullName(unit))
    if info and info.note then
        M.AddNoteLine(tooltip, info.note)
        tooltip:Show() -- resize to fit the new line
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AddToUnitTooltip)
elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetUnit", AddToUnitTooltip)
end
