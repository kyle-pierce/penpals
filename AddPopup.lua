local _, ns = ...
local M = ns.M

-- A small dialog in the style of the game's own popups: a name, an optional class, Add and Cancel.
-- It's our own frame rather than a StaticPopup, because a StaticPopup has no room for the class row.

local WIDTH = 320
local ICON_SIZE = 24
local ICON_GAP = 4

local popup, nameBox, picker, statusText, addButton
local onAdded
local pickedByHand = false -- a class chosen by clicking is never replaced by detection
local detectedSource -- where the shown class came from, e.g. "Guildmate"

local function Gray(text) return "|cff808080" .. text .. "|r" end

local function UpdateStatus()
    local name = M.NormalizeName(nameBox:GetText())
    local token = picker:GetSelected()
    local status
    if not name then
        status = Gray("First name and surname")
    elseif M.HasContact(name) then
        status = Gray("Already a pen pal")
    elseif token then
        status = M.Colorize(M.ClassName(token) or token, token)
        if detectedSource then status = status .. " " .. Gray("(" .. detectedSource .. ")") end
    else
        status = Gray("Not found nearby. Pick a class if you know it.")
    end
    statusText:SetText(status)
    addButton:SetEnabled(name ~= nil)
end

-- Fills in the class Penpals already knows for the typed name, unless one was picked by hand.
local function DetectClass()
    if not pickedByHand then
        local name = M.NormalizeName(nameBox:GetText())
        local existing = name and M.GetContact(name)
        local token, source
        if existing and existing.class then
            token = existing.class
        elseif name then
            token, source = M.FindClass(name)
        end
        detectedSource = source
        picker:SetSelected(token)
    end
    UpdateStatus()
end

local function Accept()
    local name = M.NormalizeName(nameBox:GetText())
    if not name then return end
    local existing = M.GetContact(name)
    if existing then name = existing.name end
    -- Clearing the class here never wipes one that's already saved.
    local token = picker:GetSelected() or (existing and existing.class)
    if not existing or existing.class ~= token then
        -- With no class, it's filled in later once Penpals sees them (target, group, guild or friends).
        M.SetContact(name, token)
    end
    local callback = onAdded
    popup:Hide()
    if callback then callback(name) end
end

local function Create()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    popup = CreateFrame("Frame", "PenpalsAddPopup", UIParent, template)
    popup:SetSize(WIDTH, 172)
    popup:SetPoint("TOP", UIParent, "TOP", 0, -135)
    popup:SetFrameStrata("DIALOG")
    popup:SetToplevel(true)
    popup:EnableMouse(true)
    popup:Hide()
    if popup.SetBackdrop then
        popup:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
    end
    tinsert(UISpecialFrames, "PenpalsAddPopup")

    local title = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOP", 0, -20)
    title:SetText("Add a pen pal")

    nameBox = CreateFrame("EditBox", nil, popup, "InputBoxTemplate")
    nameBox:SetSize(200, 22)
    nameBox:SetPoint("TOP", title, "BOTTOM", 0, -10)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(48)
    nameBox:SetScript("OnTextChanged", function(_, userInput) if userInput then DetectClass() end end)
    nameBox:SetScript("OnEnterPressed", Accept)
    nameBox:SetScript("OnEscapePressed", function() popup:Hide() end)

    picker = M.CreateClassPicker(popup, {
        size = ICON_SIZE, gap = ICON_GAP, perRow = 10,
        onPick = function(token)
            pickedByHand = token ~= nil
            detectedSource = nil
            -- Clearing a pick hands the choice back to detection.
            if not pickedByHand then DetectClass() else UpdateStatus() end
            nameBox:SetFocus()
        end,
    })
    picker:SetPoint("TOP", nameBox, "BOTTOM", 0, -10)

    statusText = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("TOP", picker, "BOTTOM", 0, -8)
    statusText:SetWidth(WIDTH - 40)
    statusText:SetWordWrap(false)

    addButton = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    addButton:SetSize(110, 22)
    addButton:SetPoint("BOTTOMRIGHT", popup, "BOTTOM", -4, 18)
    addButton:SetText(ADD or "Add")
    addButton:SetScript("OnClick", Accept)

    local cancel = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    cancel:SetSize(110, 22)
    cancel:SetPoint("BOTTOMLEFT", popup, "BOTTOM", 4, 18)
    cancel:SetText(CANCEL or "Cancel")
    cancel:SetScript("OnClick", function() popup:Hide() end)

    popup:SetScript("OnHide", function() onAdded = nil end)

    -- The popup belongs to the mailbox, so it goes away with it, like the full window does.
    popup:RegisterEvent("MAIL_CLOSED")
    popup:SetScript("OnEvent", function() popup:Hide() end)
end

-- onAdded(fullName) runs after the name is saved, or when it was already saved.
function M.ShowAddPopup(prefill, callback)
    if not popup then Create() end
    onAdded = callback
    pickedByHand = false
    nameBox:SetText(prefill or "")
    DetectClass()
    popup:Show()
    popup:Raise()
    nameBox:HighlightText()
    nameBox:SetFocus()
end
