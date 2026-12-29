local _, ns = ...
local M = ns.M

-- A grid of class icons where one (or none) is chosen. Clicking the chosen icon again clears it,
-- since the class is always optional. Used by the Penpals window and the add popup.
-- opts: size, gap, perRow, onPick(token) for a click by hand.
-- Returns a frame sized to the grid, with :SetSelected(token) and :GetSelected().
function M.CreateClassPicker(parent, opts)
    local size, gap, perRow = opts.size, opts.gap, opts.perRow
    local classes = M.GetClasses()
    local picker = CreateFrame("Frame", nil, parent)
    local lines = math.ceil(#classes / perRow)
    local cols = math.min(#classes, perRow)
    picker:SetSize(cols * (size + gap) - gap, lines * (size + gap) - gap)

    local buttons, selected = {}, nil
    picker.buttons = buttons

    local function Update()
        for _, b in ipairs(buttons) do
            local isSelected = b.token == selected
            b.selected:SetShown(isSelected)
            -- Dim the others only once a choice exists, so the full set reads clearly at first.
            b.icon:SetDesaturated(selected ~= nil and not isSelected)
            b.icon:SetAlpha((selected == nil or isSelected) and 1 or 0.5)
        end
    end

    function picker:SetSelected(token)
        selected = token
        Update()
    end

    function picker:GetSelected()
        return selected
    end

    for i, c in ipairs(classes) do
        local b = CreateFrame("Button", nil, picker)
        b:SetSize(size, size)
        local col, line = (i - 1) % perRow, math.floor((i - 1) / perRow)
        b:SetPoint("TOPLEFT", col * (size + gap), -line * (size + gap))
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
            picker:SetSelected(selected ~= c.token and c.token or nil)
            if opts.onPick then opts.onPick(selected) end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(M.Colorize(c.name, c.token))
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)

        buttons[i] = b
    end

    Update()
    return picker
end
