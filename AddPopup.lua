local _, ns = ...
local M = ns.M

local HINT = "|cff808080First name and surname|r"

-- The classic popup exposes its parts as fields; newer clients use getters.
local function EditBoxOf(dialog) return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox()) end
local function TextOf(dialog) return dialog.text or (dialog.GetTextFontString and dialog:GetTextFontString()) end
local function AcceptButtonOf(dialog) return dialog.button1 or (dialog.GetButton1 and dialog:GetButton1()) end

-- Shows the class Penpals found for the typed name, so it's clear one doesn't need picking.
local function UpdateHint(dialog)
    local name = M.NormalizeName(EditBoxOf(dialog):GetText())
    local hint = HINT
    if name and M.HasContact(name) then
        local c = M.GetContact(name)
        hint = M.Colorize(c.name, c.class) .. " |cff808080is already a pen pal|r"
    elseif name then
        local token, source = M.FindClass(name)
        if token then
            hint = M.Colorize(M.ClassName(token) or token, token) .. " |cff808080(" .. source .. ")|r"
        end
    end
    local text = TextOf(dialog)
    if text then text:SetText("Add a pen pal\n" .. hint) end
    local accept = AcceptButtonOf(dialog)
    if accept then accept:SetEnabled(name ~= nil) end
    -- The popup only sizes itself on show, so a long name that wraps the hint would overlap the box.
    if StaticPopup_Resize then StaticPopup_Resize(dialog, dialog.which) end
end

local function Accept(dialog)
    local name = M.NormalizeName(EditBoxOf(dialog):GetText())
    if not name then return end
    local existing = M.GetContact(name)
    if existing then
        name = existing.name
    else
        -- Class is filled in later if nobody nearby knows them.
        M.SetContact(name, M.FindClass(name))
    end
    if dialog.data and dialog.data.onAdded then dialog.data.onAdded(name) end
end

StaticPopupDialogs["PENPALS_ADD"] = {
    text = "Add a pen pal\n" .. HINT,
    button1 = ADD or "Add",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 48,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = function(self, data)
        local box = EditBoxOf(self)
        data = data or self.data
        box:SetText(data and data.prefill or "")
        box:HighlightText()
        box:SetFocus()
        UpdateHint(self)
    end,
    OnAccept = function(self) Accept(self) end,
    EditBoxOnTextChanged = function(self) UpdateHint(self:GetParent()) end,
    EditBoxOnEnterPressed = function(self)
        local dialog = self:GetParent()
        if not M.NormalizeName(self:GetText()) then return end
        Accept(dialog)
        dialog:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

-- onAdded(fullName) runs after the name is saved, or when it was already saved.
function M.ShowAddPopup(prefill, onAdded)
    StaticPopup_Show("PENPALS_ADD", nil, nil, { prefill = prefill, onAdded = onAdded })
end

-- The popup belongs to the mailbox, so it goes away with it, like the full window does.
local mailEvents = CreateFrame("Frame")
mailEvents:RegisterEvent("MAIL_CLOSED")
mailEvents:SetScript("OnEvent", function() StaticPopup_Hide("PENPALS_ADD") end)
