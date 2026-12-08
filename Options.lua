local _, ns = ...
local M = ns.M

local ROW_HEIGHT = 24
local LIST_WIDTH = 330
local ICON_SIZE = 30
local ICON_GAP = 4
local ICONS_PER_ROW = 10
local FRAME_WIDTH, FRAME_HEIGHT = 400, 440 -- 440 is about the mailbox's height, used when it isn't open
local CONTENT_TOP = 66 -- clears the title bar and the portrait
local PORTRAIT = "Interface\\Icons\\INV_Letter_15"

local frame, nameBox, classNameText, foundText, autoAddCheck, scrollChild, emptyText, saveButton, clearButton
local selectedClass
local editingName -- the saved name being edited, or nil when adding someone new
local pickedByHand = false -- a class chosen by clicking is never replaced by detection
local classButtons = {}
local rows = {}

local function MakeDraggable(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
end

-- The mailbox uses the portrait frame; fall back to the plain one if this client lacks it.
local function HasTemplate(name)
    return C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo(name) ~= nil
end

local function SetPortrait(f, texture)
    if f.SetPortraitToAsset then
        f:SetPortraitToAsset(texture)
    else
        local portrait = f.portrait or (f.PortraitContainer and f.PortraitContainer.portrait)
        if portrait and SetPortraitToTexture then SetPortraitToTexture(portrait, texture) end
    end
end

local function SetTitle(f, text)
    if f.SetTitle then
        f:SetTitle(text)
    else
        local title = f.TitleText or (f.TitleContainer and f.TitleContainer.TitleText)
        if title then title:SetText(text) end
    end
end

local function Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    fs:SetText(text)
    return fs
end

local HAS_SETTINGS_PANEL = Settings and Settings.RegisterCanvasLayoutCategory and true or false

local function AutoAddCheck(parent)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    local label = check.Text or Label(check, "", "GameFontHighlight")
    label:ClearAllPoints()
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText("Add characters I log in on automatically")
    check:SetScript("OnClick", function(self) M.db.autoAddSelf = self:GetChecked() end)
    return check
end

local function Button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 90, 22)
    b:SetText(text)
    return b
end

---------------------------------------------------------------------------
-- Class picker
---------------------------------------------------------------------------

local function UpdateClassButtons()
    for _, b in ipairs(classButtons) do
        local isSelected = b.token == selectedClass
        b.selected:SetShown(isSelected)
        -- Dim the others only once a choice exists, so the full set reads clearly at first.
        b.icon:SetDesaturated(selectedClass ~= nil and not isSelected)
        b.icon:SetAlpha((selectedClass == nil or isSelected) and 1 or 0.5)
    end
    if selectedClass then
        classNameText:SetText(M.Colorize(M.ClassName(selectedClass) or selectedClass, selectedClass))
    else
        classNameText:SetText("|cff808080Not set|r")
    end
end

local function SetSelectedClass(token)
    selectedClass = token
    if frame then UpdateClassButtons() end
end

local function CreateClassPicker(anchor)
    for i, c in ipairs(M.GetClasses()) do
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(ICON_SIZE, ICON_SIZE)
        local col, line = (i - 1) % ICONS_PER_ROW, math.floor((i - 1) / ICONS_PER_ROW)
        b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", col * (ICON_SIZE + ICON_GAP), -6 - line * (ICON_SIZE + ICON_GAP))
        b.token = c.token

        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        M.SetClassIcon(b.icon, c.token)

        b.selected = b:CreateTexture(nil, "OVERLAY")
        b.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.selected:SetBlendMode("ADD")
        b.selected:SetPoint("TOPLEFT", -4, 4)
        b.selected:SetPoint("BOTTOMRIGHT", 4, -4)
        b.selected:Hide()

        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function()
            -- Clicking the chosen class again clears it, since the class is optional.
            local token = selectedClass ~= c.token and c.token or nil
            pickedByHand = token ~= nil
            foundText:SetText("")
            SetSelectedClass(token)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(M.Colorize(c.name, c.token))
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)

        classButtons[i] = b
    end

    local lines = math.ceil(#classButtons / ICONS_PER_ROW)
    return lines * (ICON_SIZE + ICON_GAP) + 6
end

---------------------------------------------------------------------------
-- Editor
---------------------------------------------------------------------------

local function UpdateEditMode()
    if not saveButton then return end
    if editingName then
        saveButton:SetText("Save changes")
        saveButton:SetWidth(110)
        clearButton:SetText("Cancel")
    else
        saveButton:SetText("Save")
        saveButton:SetWidth(90)
        clearButton:SetText("Clear")
    end
    for _, row in ipairs(rows) do
        if editingName and row:IsShown() and row.contactName == editingName then
            row:LockHighlight()
        else
            row:UnlockHighlight()
        end
    end
end

-- editing: true when name is a saved pen pal, so saving updates it instead of adding a second entry.
local function LoadIntoEditor(name, token, editing)
    pickedByHand = token ~= nil
    editingName = editing and name or nil
    nameBox:SetText(name or "")
    foundText:SetText("")
    SetSelectedClass(token)
    UpdateEditMode()
end

local function DetectClass()
    if pickedByHand then return end
    local name = M.NormalizeName(nameBox:GetText())
    local token, source = M.FindClass(name)
    SetSelectedClass(token)
    if token then
        foundText:SetText(source)
    elseif name then
        foundText:SetText("|cff808080Not found nearby. Pick a class, or it fills in later.|r")
    else
        foundText:SetText("")
    end
end

local function SaveFromEditor()
    local name = M.NormalizeName(nameBox:GetText())
    if not name then
        M.Print("Enter a character name first.")
        return
    end
    -- A renamed pen pal replaces the old entry. A name that only changed case keeps the same key.
    if editingName and editingName:lower() ~= name:lower() then
        -- Renaming onto someone else who's saved would merge the two, so keep the form open instead.
        local other = M.GetContact(name)
        if other then
            M.Print(other.name .. " is already saved. Pick a different name, or Cancel.")
            return
        end
        M.RemoveContact(editingName)
    end
    M.SetContact(name, selectedClass or M.FindClass(name))
    LoadIntoEditor(nil, nil)
    nameBox:ClearFocus()
end

local function UseTarget()
    if not UnitIsPlayer("target") then
        M.Print("Target a player first.")
        return
    end
    local _, token = UnitClass("target")
    -- A saved target opens for editing; anyone else starts a new entry.
    local existing = M.GetContact(M.UnitFullName("target"))
    LoadIntoEditor(existing and existing.name or M.UnitFullName("target"), token, existing ~= nil)
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function RemoveWithNotice(name)
    M.RemoveContact(name)
    M.Print(name .. " removed from your pen pals.")
end

local function ShowRowMenu(row)
    local name, class = row.contactName, row.class
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(M.Colorize(name, class))
        root:CreateButton("Edit", function() LoadIntoEditor(name, class, true) end)
        root:CreateButton("Remove", function() RemoveWithNotice(name) end)
    end)
end

local function GetRow(i)
    local row = rows[i]
    if row then return row end

    row = CreateFrame("Button", nil, scrollChild)
    row:SetSize(LIST_WIDTH, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 4, 0)

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.nameText:SetPoint("RIGHT", -6, 0)
    row.nameText:SetJustifyH("LEFT")

    -- Like the Friends list: rows stay clean and the actions live in a right-click menu.
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            ShowRowMenu(self)
        else
            LoadIntoEditor(self.contactName, self.class, true)
        end
    end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(M.Colorize(self.contactName, self.class))
        if self.class then GameTooltip:AddLine(M.ClassName(self.class), 1, 1, 1) end
        GameTooltip:AddLine("Click to edit. Right-click for more.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)

    rows[i] = row
    return row
end

local function RefreshList()
    if not frame then return end
    local list = M.GetContacts(false)
    for i, c in ipairs(list) do
        local row = GetRow(i)
        row.contactName, row.class = c.name, c.class
        if c.class then
            M.SetClassIcon(row.icon, c.class)
            row.icon:Show()
        else
            row.icon:Hide()
        end
        row.nameText:SetText(M.Colorize(c.name, c.class))
        row:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    -- The pen pal being edited was removed, so the form is adding a new one again.
    if editingName and not M.HasContact(editingName) then editingName = nil end
    UpdateEditMode()
    scrollChild:SetHeight(math.max(1, #list * ROW_HEIGHT))
    emptyText:SetShown(#list == 0)
end

M.OnChange(RefreshList)

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------

local function CreateOptions()
    local portraitFrame = HasTemplate("ButtonFrameTemplate")
    local top = portraitFrame and CONTENT_TOP or 34
    frame = CreateFrame("Frame", "PenpalsOptionsFrame", UIParent,
        portraitFrame and "ButtonFrameTemplate" or "BasicFrameTemplateWithInset")
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetPoint("CENTER")
    -- Same layer as the mailbox and other panels, so it doesn't sit over everything.
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    MakeDraggable(frame)
    frame:Hide()
    tinsert(UISpecialFrames, "PenpalsOptionsFrame")
    SetTitle(frame, "Penpals")
    if portraitFrame then SetPortrait(frame, PORTRAIT) end
    -- Older clients draw a bottom button bar on this template; we have no buttons there.
    if portraitFrame and ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end

    -- Name
    local nameLabel = Label(frame, "Character name (first and surname)")
    nameLabel:SetPoint("TOPLEFT", 16, -top)

    nameBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    nameBox:SetSize(200, 22)
    nameBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 6, -4)
    nameBox:SetAutoFocus(false)
    nameBox:SetScript("OnEnterPressed", SaveFromEditor)
    nameBox:SetScript("OnEscapePressed", nameBox.ClearFocus)
    nameBox:SetScript("OnTextChanged", function(_, userInput) if userInput then DetectClass() end end)

    local target = Button(frame, "Use target", 100)
    target:SetPoint("LEFT", nameBox, "RIGHT", 10, 0)
    target:SetScript("OnClick", UseTarget)

    -- Class
    local classLabel = Label(frame, "Class (optional):")
    classLabel:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -38)

    classNameText = Label(frame, "", "GameFontHighlight")
    classNameText:SetPoint("LEFT", classLabel, "RIGHT", 6, 0)

    local pickerHeight = CreateClassPicker(classLabel)

    foundText = Label(frame, "", "GameFontHighlightSmall")
    foundText:SetPoint("TOPLEFT", classLabel, "BOTTOMLEFT", 0, -(pickerHeight + 4))
    foundText:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    foundText:SetJustifyH("LEFT")
    foundText:SetWordWrap(false)

    local saveY = -(top + 18 + 38 + pickerHeight + 34)
    saveButton = Button(frame, "Save", 90)
    saveButton:SetPoint("TOPRIGHT", -16, saveY)
    saveButton:SetScript("OnClick", SaveFromEditor)

    clearButton = Button(frame, "Clear", 70)
    clearButton:SetPoint("RIGHT", saveButton, "LEFT", -6, 0)
    clearButton:SetScript("OnClick", function() LoadIntoEditor(nil, nil) end)

    -- Settings live in the game's AddOns settings; only clients without that panel keep them here.
    local listLabel = Label(frame, "Saved recipients")
    if HAS_SETTINGS_PANEL then
        listLabel:SetPoint("TOPLEFT", 16, saveY - 32)
    else
        autoAddCheck = AutoAddCheck(frame)
        autoAddCheck:SetPoint("TOPLEFT", 12, saveY - 32)
        listLabel:SetPoint("TOPLEFT", autoAddCheck, "BOTTOMLEFT", 4, -10)
    end

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", listLabel, "BOTTOMLEFT", -4, -6)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)

    -- The list sits in the frame's inset, like the Friends list, instead of the inset framing everything.
    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", scroll, "TOPLEFT", -6, 6)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 8)
    end

    scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(LIST_WIDTH, 1)
    scroll:SetScrollChild(scrollChild)

    emptyText = Label(frame, "No one saved yet. Add a name above.", "GameFontDisable")
    emptyText:SetPoint("TOP", scroll, "TOP", 0, -20)

    UpdateClassButtons()
end

local openedBesideMail = false

-- besideMail: open next to the mailbox and close with it, ready to type a new name.
function M.OpenOptions(prefillName, besideMail)
    if not frame then CreateOptions() end
    if autoAddCheck then autoAddCheck:SetChecked(M.db.autoAddSelf) end
    if prefillName then
        local existing = M.GetContact(prefillName)
        LoadIntoEditor(existing and existing.name or prefillName, existing and existing.class, existing ~= nil)
        if not (existing and existing.class) then DetectClass() end
    elseif besideMail then
        LoadIntoEditor(nil, nil)
    end
    RefreshList()

    openedBesideMail = besideMail and MailFrame and MailFrame:IsShown() or false
    if openedBesideMail then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 8, 0)
        -- Docked panels line up top and bottom with the frame they sit beside.
        local mailHeight = MailFrame:GetHeight()
        frame:SetHeight(mailHeight and mailHeight > 0 and mailHeight or FRAME_HEIGHT)
    else
        frame:SetHeight(FRAME_HEIGHT)
    end
    frame:Show()
    frame:Raise()
    if besideMail then nameBox:SetFocus() end
end

local mailEvents = CreateFrame("Frame")
mailEvents:RegisterEvent("MAIL_CLOSED")
mailEvents:SetScript("OnEvent", function()
    if frame and openedBesideMail then frame:Hide() end
    openedBesideMail = false
end)

---------------------------------------------------------------------------
-- Entry in the game's AddOns settings
---------------------------------------------------------------------------

if HAS_SETTINGS_PANEL then
    local panel = CreateFrame("Frame")
    local title = Label(panel, "Penpals", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    local desc = Label(panel, "Manage saved mail recipients. You can also type /penpals.", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    local open = Button(panel, "Open Penpals", 140)
    open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -12)
    open:SetScript("OnClick", function()
        -- The settings panel sits above the window's strata, so close it or the window opens behind it.
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        M.OpenOptions()
    end)

    local autoAdd = AutoAddCheck(panel)
    autoAdd:SetPoint("TOPLEFT", open, "BOTTOMLEFT", -4, -16)
    panel:SetScript("OnShow", function() autoAdd:SetChecked(M.db.autoAddSelf) end)

    local category = Settings.RegisterCanvasLayoutCategory(panel, "Penpals")
    Settings.RegisterAddOnCategory(category)
end
