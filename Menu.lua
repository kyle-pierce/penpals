local _, ns = ...
local M = ns.M

-- Opens a menu. Normally it's the game's own menu. With the controller UI on, a menu
-- opened by an addon can leave the game's controller code blocked until a reload ("Penpals has been
-- blocked from an action only available to the Blizzard UI"), so there Penpals draws its own.
-- Build functions work with either: ours has the few menu calls Penpals uses.

local ITEM_HEIGHT = 20
local DIVIDER_HEIGHT = 9
local PADDING = 8
local MIN_WIDTH, MAX_WIDTH = 120, 300
local SCROLLBAR_SPACE = 22

local menu, scroll, content
local rows = {}
local owner -- the frame the menu was opened from; it closes with it
local hookedOwners = {}

local function Create()
    menu = CreateFrame("Frame", "PenpalsMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:Hide()
    if menu.SetBackdrop then
        menu:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        menu:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
        menu:SetBackdropBorderColor(0.6, 0.6, 0.6)
    end
    tinsert(UISpecialFrames, "PenpalsMenu")

    scroll = CreateFrame("ScrollFrame", nil, menu, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PADDING, -PADDING)
    content = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(content)
    -- The template can show its bar again when the range changes, so settle it after.
    scroll:HookScript("OnScrollRangeChanged", function(self, _, yrange)
        if self.ScrollBar then self.ScrollBar:SetShown(math.floor(yrange or 0) > 0) end
    end)

    -- A click anywhere else closes the menu and still does what it was meant to.
    menu:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    menu:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        owner = nil
    end)
    menu:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() then self:Hide() end
    end)

    M.AddControllerWindow(menu, {
        popup = true,
        prepare = function(skip)
            skip(scroll.ScrollBar, true)
            for _, row in ipairs(rows) do skip(row, row.item.onClick == nil) end
        end,
        target = function()
            for _, row in ipairs(rows) do
                if row:IsShown() and row.item.onClick then return row end
            end
        end,
    })
end

local function GetRow(i)
    local row = rows[i]
    if row then return row end

    row = CreateFrame("Button", nil, content)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.label:SetPoint("LEFT", 4, 0)
    row.label:SetPoint("RIGHT", -4, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row.line = row:CreateTexture(nil, "ARTWORK")
    row.line:SetColorTexture(1, 1, 1, 0.2)
    row.line:SetHeight(1)
    row.line:SetPoint("LEFT", 4, 0)
    row.line:SetPoint("RIGHT", -4, 0)

    row:SetScript("OnClick", function(self)
        local onClick = self.item.onClick
        -- Close first: the action may open a popup or another menu.
        menu:Hide()
        onClick()
    end)
    row:SetScript("OnEnter", function(self)
        if not self.item.tooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        self.item.tooltip(GameTooltip)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)

    rows[i] = row
    return row
end

-- Runs a build function and returns the items it asked for.
local function Collect(from, build)
    local items, root = {}, {}
    local function add(item)
        items[#items + 1] = item
        return item
    end
    function root:CreateTitle(text) return add({ text = text, title = true }) end
    function root:CreateDivider() return add({ divider = true }) end
    function root:CreateButton(text, onClick)
        local item = add({ text = text, onClick = onClick })
        function item:SetTooltip(fn) self.tooltip = fn end
        return item
    end
    function root:SetScrollMode(height) items.maxHeight = height end
    build(from, root)
    return items
end

local function Layout(items)
    local width, height = MIN_WIDTH, 0
    for i, item in ipairs(items) do
        local row = GetRow(i)
        row.item = item
        row.line:SetShown(item.divider == true)
        row.label:SetFontObject(item.title and "GameFontNormal" or "GameFontHighlight")
        row.label:SetText(item.text or "")
        row:SetEnabled(item.onClick ~= nil)
        local rowHeight = item.divider and DIVIDER_HEIGHT or ITEM_HEIGHT
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", 0, -height)
        row:Show()
        height = height + rowHeight
        width = math.max(width, math.min(MAX_WIDTH, (row.label:GetUnboundedStringWidth() or 0) + 8))
    end
    for i = #items + 1, #rows do rows[i]:Hide() end
    for i = 1, #items do rows[i]:SetWidth(width) end

    local shown = math.min(height, items.maxHeight or height)
    local scrolls = shown < height
    content:SetSize(width, height)
    scroll:SetSize(width, shown)
    if scroll.ScrollBar then scroll.ScrollBar:SetShown(scrolls) end
    scroll:SetVerticalScroll(0)
    menu:SetSize(width + 2 * PADDING + (scrolls and SCROLLBAR_SPACE or 0), shown + 2 * PADDING)
end

local function OpenOwnMenu(from, build)
    if not menu then Create() end
    menu:Hide()
    if not hookedOwners[from] then
        hookedOwners[from] = true
        from:HookScript("OnHide", function(self) if owner == self then menu:Hide() end end)
    end
    Layout(Collect(from, build))
    owner = from

    -- Beside what opened it, on the side with room, like the game's menus with the controller UI on.
    local x = from:GetCenter()
    local onRight = x and x * from:GetEffectiveScale() > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
    menu:ClearAllPoints()
    if onRight then
        menu:SetPoint("TOPRIGHT", from, "TOPLEFT")
    else
        menu:SetPoint("TOPLEFT", from, "TOPRIGHT")
    end
    menu:Show()
    menu:Raise()
end

function M.OpenMenu(from, build)
    if M.ControllerUI() then
        OpenOwnMenu(from, build)
    else
        MenuUtil.CreateContextMenu(from, build)
    end
end
