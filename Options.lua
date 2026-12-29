local _, ns = ...
local M = ns.M

local ROW_HEIGHT = 24
-- About the mailbox's size, used when it isn't open. Same width as the Friends list.
local FRAME_WIDTH, FRAME_HEIGHT = 338, 440
local PORTRAIT = "Interface\\Icons\\INV_Letter_15"

local frame, scroll, scrollChild, emptyText
local listWidth -- row width with the scroll bar showing
local rowWidth -- current row width: wider while the scroll bar is hidden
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
    local name, class, state = row.contactName, row.class, row.state
    GameTooltip:Hide()
    M.OpenMenu(row, function(_, root)
        root:CreateTitle(M.FormatName(name, class, state))
        root:CreateButton("Edit", function() EditContact(name) end)
        root:CreateButton("Set note", function() M.ShowNotePopup(name) end)
        root:CreateButton("Remove", function() RemoveWithNotice(name) end)
    end)
end

-- Noon on t's local calendar day. Noon keeps DST shifts (an hour either way) from
-- pushing the day across midnight when we count days between two of these.
local function LocalNoon(t)
    local d = date("*t", t)
    return time({ year = d.year, month = d.month, day = d.day, hour = 12 })
end

-- Counts calendar days, not 24 hour spans: an alt played at 11pm is "yesterday" at 1am.
function M.LastSeenText(t, now)
    local days = math.floor((LocalNoon(now or time()) - LocalNoon(t)) / 86400 + 0.5)
    if days < 1 then return "Seen today" end
    if days == 1 then return "Last seen yesterday" end
    return "Last seen " .. days .. " days ago"
end

local function ShortDate(t)
    return date("%b ", t) .. tonumber(date("%d", t))
end

local function ShowRowTooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(M.FormatName(row.contactName, row.class, row.state))
    if row.class then GameTooltip:AddLine(M.ClassName(row.class), 1, 1, 1) end
    -- A controller has one button for this, and it opens the menu.
    local controller = M.ControllerUI()
    local hint = controller and "Select for options." or "Click to edit. Right-click for more."
    if row.state == "notfound" then
        GameTooltip:AddLine("Mail to this name bounced on " .. ShortDate(row.notFound) .. ".", 1, 0.1, 0.1)
        hint = "Check the spelling. " .. (controller and "Select to edit or look online." or "Click to edit or look online.")
    elseif row.state == "unseen" then
        GameTooltip:AddLine("Not seen yet", 1, 1, 1)
        GameTooltip:AddLine("Penpals confirms them the first time they're online near you, or when your mail reaches them.", 0.7, 0.7, 0.7, true)
        hint = controller and "Select to edit or look online." or "Click to edit or look online. Right-click for more."
    elseif row.seenAt then
        GameTooltip:AddLine(M.LastSeenText(row.seenAt), 0.7, 0.7, 0.7)
    end
    GameTooltip:AddLine(hint, 0.7, 0.7, 0.7)
    M.AddNoteLine(GameTooltip, row.note)
    GameTooltip:Show()
end

-- The game scrolls to a row when the d-pad moves within the list, but not on the jump up from Add.
local function ScrollToRow(row)
    local top = (row.index - 1) * ROW_HEIGHT
    local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    if top < offset then
        scroll:SetVerticalScroll(top)
    elseif top + ROW_HEIGHT > offset + height then
        scroll:SetVerticalScroll(top + ROW_HEIGHT - height)
    end
end

local function GetRow(i)
    local row = rows[i]
    if row then return row end

    row = CreateFrame("Button", nil, scrollChild)
    row.index = i
    row:SetSize(rowWidth, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 4, 0)

    -- Only a name the game has rejected gets an icon; everything else stays a plain row.
    row.alert = row:CreateTexture(nil, "ARTWORK")
    row.alert:SetSize(14, 14)
    row.alert:SetPoint("RIGHT", -6, 0)
    row.alert:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    row.alert:Hide()

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.nameText:SetPoint("RIGHT", row.alert, "LEFT", -4, 0)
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
    row.OnSmartNavClick = ShowRowMenu -- A on a controller, which has no right-click here
    row.OnSmartNavSelect = ScrollToRow
    row:SetScript("OnEnter", ShowRowTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)

    rows[i] = row
    return row
end

-- The scroll frame's right inset, without and with room for the scroll bar.
local LIST_INSET = 4
local SCROLLBAR_SPACE = 22

-- Like the game's own lists, the scroll bar only shows when there's something to scroll.
-- When it hides, the list takes its space so row highlights reach the edge.
local function UpdateScrollBar(yrange)
    local bar = scroll.ScrollBar
    if not bar then return end
    -- The template floors the range before setting the bar, so a fraction of a pixel isn't scrollable.
    local scrolls = math.floor(yrange or 0) > 0
    bar:SetShown(scrolls)
    local right = LIST_INSET + (scrolls and SCROLLBAR_SPACE or 0)
    scroll:SetPoint("BOTTOMRIGHT", scroll.inset, "BOTTOMRIGHT", -right, LIST_INSET)
    rowWidth = scrolls and listWidth or listWidth + SCROLLBAR_SPACE
    scrollChild:SetWidth(rowWidth)
    for _, row in ipairs(rows) do row:SetWidth(rowWidth) end
end

local function RefreshList()
    if not frame then return end
    local list = M.GetContacts(false)
    for i, c in ipairs(list) do
        local row = GetRow(i)
        row.contactName, row.class, row.state = c.name, c.class, c.state
        row.seenAt, row.notFound, row.note = c.seenAt, c.notFound, c.note
        if c.class then
            M.SetClassIcon(row.icon, c.class)
            -- The icon quiets down with the name: dimmed until verified, gray once mail bounced.
            row.icon:SetDesaturated(c.state == "notfound")
            row.icon:SetAlpha(c.state == "verified" and 1 or 0.6)
            row.icon:Show()
        else
            row.icon:Hide()
        end
        row.alert:SetShown(c.state == "notfound")
        local text = M.FormatName(c.name, c.class, c.state)
        -- The To: menu leaves out the character you're on, so say which one it is here.
        if M.IsCurrentCharacter(c.name) then text = text .. " |cff808080(this character)|r" end
        row.nameText:SetText(text)
        row:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    scrollChild:SetHeight(math.max(1, #list * ROW_HEIGHT))
    emptyText:SetShown(#list == 0)
    M.ControllerWindowChanged(frame)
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

    scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll.inset = inset
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", LIST_INSET, -LIST_INSET)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -(LIST_INSET + SCROLLBAR_SPACE), LIST_INSET)

    -- The window's width is fixed, so the rows' width can be worked out from the anchors above.
    listWidth = FRAME_WIDTH - (portraitFrame and 10 or 14) - 2 * LIST_INSET - SCROLLBAR_SPACE
    rowWidth = listWidth
    scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(listWidth, 1)
    scroll:SetScrollChild(scrollChild)
    -- Fires whenever the list or the window's height changes. It never fires while everything
    -- fits from the start, so begin with the bar hidden.
    scroll:HookScript("OnScrollRangeChanged", function(_, _, yrange) UpdateScrollBar(yrange) end)
    UpdateScrollBar(0)

    M.AddControllerWindow(frame, {
        scroll = scroll,
        prepare = function(nav)
            nav.Skip(scroll.ScrollBar, true)
            -- Add is off to the left, too far for the d-pad to find from the last row.
            local last
            for _, row in ipairs(rows) do
                nav.Link(row, "DOWN", nil)
                if row:IsShown() then last = row end
            end
            nav.Link(last, "DOWN", add)
            nav.Link(add, "UP", last)
        end,
    })

    emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT", inset, "TOPLEFT", 16, -20)
    emptyText:SetPoint("RIGHT", inset, "RIGHT", -16, 0)
    emptyText:SetText("No pen pals yet. Click Add pen pal to save someone you write to.")
end

local openedBesideMail = false

-- besideMail: open next to the mailbox and close with it.
-- overSettings: open above the settings panel, which stays open behind it.
function M.OpenOptions(besideMail, overSettings)
    if not frame then CreateOptions() end
    RefreshList()
    frame:SetFrameStrata(overSettings and "DIALOG" or "MEDIUM")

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
    if frame:IsShown() then M.FocusControllerWindow(frame) end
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

if Settings and Settings.RegisterCanvasLayoutCategory then
    local panel = CreateFrame("Frame")
    local title = Label(panel, "Penpals", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    local desc = Label(panel, "Keep the people you write to as pen pals. You can also type /penpals.", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    local open = Button(panel, "Open Penpals", 140)
    open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -12)
    open:SetScript("OnClick", function()
        -- The settings panel sits above the window's strata, so close it or the window opens behind it.
        -- With the controller UI on, an addon closing a game panel can get blocked, so open above it.
        local settingsShown = SettingsPanel and SettingsPanel:IsShown()
        local keepOpen = settingsShown and M.ControllerUI()
        if settingsShown and not keepOpen then HideUIPanel(SettingsPanel) end
        M.OpenOptions(false, keepOpen)
    end)

    local autoAdd = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    autoAdd:SetSize(24, 24)
    local autoAddLabel = autoAdd.Text or Label(autoAdd, "", "GameFontHighlight")
    autoAddLabel:ClearAllPoints()
    autoAddLabel:SetPoint("LEFT", autoAdd, "RIGHT", 2, 0)
    autoAddLabel:SetText("Add my characters as pen pals when I log in")
    autoAdd:SetScript("OnClick", function(self) M.db.autoAddSelf = self:GetChecked() end)
    autoAdd:SetPoint("TOPLEFT", open, "BOTTOMLEFT", -4, -16)
    panel:SetScript("OnShow", function() autoAdd:SetChecked(M.db.autoAddSelf) end)

    local category = Settings.RegisterCanvasLayoutCategory(panel, "Penpals")
    Settings.RegisterAddOnCategory(category)
end
