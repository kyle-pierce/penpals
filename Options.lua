local _, ns = ...
local M = ns.M

local ROW_HEIGHT = 24
-- About the mailbox's size, used when it isn't open. Same width as the Friends list.
local FRAME_WIDTH, FRAME_HEIGHT = 338, 440
local PORTRAIT = "Interface\\Icons\\INV_Letter_15"

local frame, scrollChild, emptyText
local listWidth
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

local function Button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 90, 22)
    b:SetText(text)
    return b
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function EditContact(name)
    M.ShowEditPopup(name, frame)
end

local function AddContact()
    -- Like adding a friend: a player you're targeting who isn't saved yet is filled in for you.
    local target = UnitIsPlayer("target") and M.UnitFullName("target")
    M.ShowAddPopup(target and not M.HasContact(target) and target or nil, nil, frame)
end

local function RemoveWithNotice(name)
    M.RemoveContact(name)
    M.Print(name .. " removed from your pen pals.")
end

local function ShowRowMenu(row)
    local name, class = row.contactName, row.class
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(M.Colorize(name, class))
        root:CreateButton("Edit", function() EditContact(name) end)
        root:CreateButton("Remove", function() RemoveWithNotice(name) end)
    end)
end

local function GetRow(i)
    local row = rows[i]
    if row then return row end

    row = CreateFrame("Button", nil, scrollChild)
    row:SetSize(listWidth, ROW_HEIGHT)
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
            EditContact(self.contactName)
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
    scrollChild:SetHeight(math.max(1, #list * ROW_HEIGHT))
    emptyText:SetShown(#list == 0)
end

M.OnChange(RefreshList)

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------

local function CreateOptions()
    -- The mailbox uses the portrait frame; the plain frame is a fallback for clients without it.
    local portraitFrame = HasTemplate("ButtonFrameTemplate")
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

    -- Like the Friends list: the list fills the window, with Add at the bottom left.
    local add = Button(frame, "Add pen pal", 131)
    add:SetScript("OnClick", AddContact)

    local inset = frame.Inset or CreateFrame("Frame", nil, frame)
    inset:ClearAllPoints()
    if portraitFrame then
        -- The template's own spots: inset below the portrait, button in the bottom bar.
        inset:SetPoint("TOPLEFT", 4, -60)
        inset:SetPoint("BOTTOMRIGHT", -6, 26)
        add:SetPoint("BOTTOMLEFT", 4, 4)
    else
        inset:SetPoint("TOPLEFT", 8, -28)
        inset:SetPoint("BOTTOMRIGHT", -6, 36)
        add:SetPoint("BOTTOMLEFT", 10, 10)
    end

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -26, 4)

    -- The window's width is fixed, so the rows' width can be worked out from the anchors above.
    listWidth = FRAME_WIDTH - (portraitFrame and 10 or 14) - 30
    scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(listWidth, 1)
    scroll:SetScrollChild(scrollChild)

    emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT", inset, "TOPLEFT", 16, -20)
    emptyText:SetPoint("RIGHT", inset, "RIGHT", -16, 0)
    emptyText:SetText("No pen pals yet. Click Add pen pal to save someone you write to.")
end

local openedBesideMail = false

-- besideMail: open next to the mailbox and close with it.
function M.OpenOptions(besideMail)
    if not frame then CreateOptions() end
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

    local autoAdd = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    autoAdd:SetSize(24, 24)
    local autoAddLabel = autoAdd.Text or Label(autoAdd, "", "GameFontHighlight")
    autoAddLabel:ClearAllPoints()
    autoAddLabel:SetPoint("LEFT", autoAdd, "RIGHT", 2, 0)
    autoAddLabel:SetText("Add characters I log in on automatically")
    autoAdd:SetScript("OnClick", function(self) M.db.autoAddSelf = self:GetChecked() end)
    autoAdd:SetPoint("TOPLEFT", open, "BOTTOMLEFT", -4, -16)
    panel:SetScript("OnShow", function() autoAdd:SetChecked(M.db.autoAddSelf) end)

    local category = Settings.RegisterCanvasLayoutCategory(panel, "Penpals")
    Settings.RegisterAddOnCategory(category)
end
