local _, ns = ...
local M = ns.M

-- A small dialog in the style of the game's own popups: a name, an optional class, Add and Cancel.
-- The same dialog edits a saved pen pal, so adding and editing look and work the same.
-- It's our own frame rather than a StaticPopup, because a StaticPopup has no room for the class row.

local WIDTH = 320
local HEIGHT = 172
local NOTE_ROW = 30 -- extra height for the note, when editing
local LOOK_ROW = 28 -- extra height while the Look online button shows
local ICON_SIZE = 24
local ICON_GAP = 4

local popup, title, nameBox, picker, statusText, noteBox, addButton, lookButton
local onAdded
local editingName -- the saved name being edited, or nil when adding someone new
local owner -- the frame the popup was opened from; it closes with it
local hookedOwners = {}
-- A class chosen by clicking isn't replaced while typing. Once Penpals sees the character, the game's class wins.
local pickedByHand = false
-- Looking someone up with /who, for a pen pal who wasn't seen yet when the popup opened. The button
-- stays until the popup closes, so nothing moves under the mouse or the controller's cursor.
local canLook = false
local seen = false -- whether the pen pal being edited has been seen, as of the last check
local look -- nil, "looking", "online", "offline" or "none"
local detectedSource -- where the shown class came from, e.g. "Guildmate"

local function Gray(text) return "|cff808080" .. text .. "|r" end

-- When editing, a saved pen pal other than the one being edited, which the new name would collide with.
local function RenameConflict(name)
    if not (editingName and name) or name:lower() == editingName:lower() then return nil end
    return M.GetContact(name)
end

local function EditingSeen()
    local info = editingName and M.GetContact(editingName)
    return info ~= nil and M.GetState(info) == "verified"
end

local function IsEditingName(name)
    return editingName ~= nil and name ~= nil and name:lower() == editingName:lower()
end

local LOOK_STATUS = {
    looking = "Looking...",
    offline = "Not online right now",
    none = "No answer. Try again in a moment.",
}

local function UpdateStatus()
    local name = M.NormalizeName(nameBox:GetText())
    local token = picker:GetSelected()
    local conflict = RenameConflict(name)
    local gameToken, source
    if name and pickedByHand then gameToken, source = M.FindClass(name) end
    local status
    if not name then
        status = Gray("First name and surname")
    elseif LOOK_STATUS[look] and IsEditingName(name) then
        status = Gray(LOOK_STATUS[look])
    elseif conflict then
        status = Gray(conflict.name .. " is already a pen pal")
    elseif not editingName and M.HasContact(name) then
        status = Gray("Already a pen pal")
    elseif gameToken and pickedByHand and gameToken ~= token then
        -- Saving keeps the game's class, so say so instead of letting the pick look like it stuck.
        status = Gray("Saved as ") .. M.Colorize(M.ClassName(gameToken) or gameToken, gameToken)
            .. " " .. Gray("(" .. source .. ")")
    elseif token then
        status = M.Colorize(M.ClassName(token) or token, token)
        if look == "online" and IsEditingName(name) then
            status = status .. " " .. Gray("(online now)")
        elseif detectedSource then
            status = status .. " " .. Gray("(" .. detectedSource .. ")")
        end
    else
        status = Gray("Not seen yet. Penpals checks when they're online.")
    end
    statusText:SetText(status)
    addButton:SetEnabled(name ~= nil and conflict == nil)
    lookButton:SetEnabled(canLook and look ~= "looking" and not EditingSeen() and IsEditingName(name))
end

-- By the name they're saved under. It's a button and not a menu item because the game only allows
-- /who straight from a click.
local function LookOnline()
    local name = editingName
    look = "looking"
    UpdateStatus()
    M.LookOnline(name, function(answer)
        if not popup:IsShown() or editingName ~= name then return false end
        look = answer
        UpdateStatus()
        return true
    end)
end

-- Fills in the class Penpals already knows for the typed name, unless one was picked by hand.
local function DetectClass()
    if not pickedByHand then
        local name = M.NormalizeName(nameBox:GetText())
        local existing = name and (M.GetContact(name) or (editingName and M.GetContact(editingName)))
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
    if not name or RenameConflict(name) then return end
    local existing = M.GetContact(name)
    if editingName then
        -- A rename keeps the class unless one is picked. A change of case keeps the same entry.
        existing = existing or M.GetContact(editingName)
        local token = picker:GetSelected() or (existing and existing.class)
        if existing and existing.name:lower() ~= name:lower() then
            M.RenameContact(existing.name, name, token)
        else
            M.SetContact(name, token)
        end
        M.SetNote(name, noteBox:GetText())
        M.VerifyIfKnown(name)
        popup:Hide()
        return
    end
    if existing then name = existing.name end
    -- Clearing the class here never wipes one that's already saved.
    local token = picker:GetSelected() or (existing and existing.class)
    if not existing or existing.class ~= token then
        -- With no class, it's filled in later once Penpals sees them (target, group, guild or friends).
        M.SetContact(name, token)
    end
    -- Someone the game already knows (target, group, guild, friends) is saved verified.
    M.VerifyIfKnown(name)
    local callback = onAdded
    popup:Hide()
    if callback then callback(name) end
end

local function Create()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    popup = CreateFrame("Frame", "PenpalsAddPopup", UIParent, template)
    popup:SetSize(WIDTH, HEIGHT)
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

    title = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOP", 0, -20)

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
            if not M.ControllerUI() then nameBox:SetFocus() end
        end,
    })
    picker:SetPoint("TOP", nameBox, "BOTTOM", 0, -10)

    statusText = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("TOP", picker, "BOTTOM", 0, -8)
    statusText:SetWidth(WIDTH - 40)
    statusText:SetWordWrap(false)

    noteBox = CreateFrame("EditBox", nil, popup, "InputBoxTemplate")
    noteBox:SetSize(200, 22)
    noteBox:SetPoint("TOP", statusText, "BOTTOM", 0, -8)
    noteBox:SetAutoFocus(false)
    noteBox:SetMaxLetters(M.NOTE_MAX)
    noteBox:SetScript("OnEnterPressed", Accept)
    noteBox:SetScript("OnEscapePressed", function() popup:Hide() end)
    local noteHint = noteBox:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    noteHint:SetPoint("LEFT", 2, 0)
    noteHint:SetText("Note (optional)")
    noteBox:SetScript("OnTextChanged", function(self) noteHint:SetShown(self:GetText() == "") end)
    nameBox:SetScript("OnTabPressed", function() if editingName then noteBox:SetFocus() end end)
    noteBox:SetScript("OnTabPressed", function() nameBox:SetFocus() end)

    lookButton = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    lookButton:SetSize(110, 22)
    lookButton:SetPoint("TOP", noteBox, "BOTTOM", 0, -6)
    lookButton:SetText("Look online")
    lookButton:SetScript("OnClick", LookOnline)
    lookButton:Hide()

    addButton = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    addButton:SetSize(110, 22)
    addButton:SetPoint("BOTTOMRIGHT", popup, "BOTTOM", -4, 18)
    addButton:SetScript("OnClick", Accept)

    local cancel = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    cancel:SetSize(110, 22)
    cancel:SetPoint("BOTTOMLEFT", popup, "BOTTOM", 4, 18)
    cancel:SetText(CANCEL or "Cancel")
    cancel:SetScript("OnClick", function() popup:Hide() end)

    popup:SetScript("OnHide", function()
        onAdded = nil
        editingName = nil
        owner = nil
    end)

    -- Opened from the mailbox, the popup goes away with it, like the full window does.
    popup:RegisterEvent("MAIL_CLOSED")
    popup:SetScript("OnEvent", function() if not owner then popup:Hide() end end)

    M.AddControllerWindow(popup, {
        popup = true,
        target = function() return nameBox end,
        prepare = function(nav)
            local aboveSave = canLook and lookButton or editingName and noteBox or nil
            local below = editingName and noteBox or addButton
            nav.Link(noteBox, "DOWN", canLook and lookButton or addButton)
            for _, button in ipairs(picker.buttons) do
                nav.Link(button, "UP", nameBox)
                nav.Link(button, "DOWN", below)
            end
            nav.Link(lookButton, "DOWN", addButton)
            nav.Link(addButton, "RIGHT", cancel)
            nav.Link(cancel, "LEFT", addButton)
            nav.Link(addButton, "UP", aboveSave)
            nav.Link(cancel, "UP", aboveSave)
        end,
    })
end

local function Open(name, editing, callback, from)
    if not popup then Create() end
    -- Closing it first lets a controller find it again when it was already open for someone else.
    popup:Hide()
    owner = from
    if from and not hookedOwners[from] then
        hookedOwners[from] = true
        from:HookScript("OnHide", function(self) if owner == self then popup:Hide() end end)
    end
    editingName = editing and name or nil
    onAdded = callback
    pickedByHand = false
    look = nil
    seen = EditingSeen()
    canLook = editing and not seen
    lookButton:SetShown(canLook)
    noteBox:SetShown(editing)
    local info = editing and M.GetContact(name)
    noteBox:SetText(info and info.note or "")
    noteBox:SetCursorPosition(0)
    popup:SetHeight(HEIGHT + (editing and NOTE_ROW or 0) + (canLook and LOOK_ROW or 0))
    title:SetText(editing and "Edit pen pal" or "Add a pen pal")
    addButton:SetText(editing and (SAVE or "Save") or (ADD or "Add"))
    nameBox:SetText(name or "")
    DetectClass()
    popup:Show()
    popup:Raise()
    -- With a controller, the cursor starts on the name and A starts typing.
    if not M.ControllerUI() then
        nameBox:HighlightText()
        nameBox:SetFocus()
    end
end

-- Penpals can see the pen pal being edited while the popup is open. The game's class wins from then on.
M.OnChange(function()
    if not (popup and popup:IsShown()) or seen or not EditingSeen() then return end
    seen = true
    pickedByHand = false
    DetectClass()
end)

-- onAdded(fullName) runs after the name is saved, or when it was already saved.
-- from: the frame it was opened from, so it closes with it. Without one it belongs to the mailbox.
function M.ShowAddPopup(prefill, callback, from)
    Open(prefill, false, callback, from)
end

function M.ShowEditPopup(name, from)
    local existing = M.GetContact(name)
    if existing then Open(existing.name, true, nil, from) end
end
