local _, ns = ...
local M = ns.M

local button

local function FillRecipient(fullName)
    local box = SendMailNameEditBox
    box:SetText(fullName)
    box:SetCursorPosition(0)
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetFocus() end
end

local function BuildMenu(_, root)
    root:CreateTitle("Send to")

    local list = M.GetContacts(true)
    if #list == 0 then
        root:CreateButton(GRAY_FONT_COLOR:WrapTextInColorCode("No saved recipients yet"), function() end)
    else
        if #list > 20 and root.SetScrollMode then root:SetScrollMode(20 * 20) end
        for _, c in ipairs(list) do
            local name = c.name
            root:CreateButton(M.Colorize(name, c.class), function() FillRecipient(name) end)
        end
    end

    root:CreateDivider()
    local typed = M.NormalizeName(SendMailNameEditBox:GetText())
    if typed and not M.HasContact(typed) then
        root:CreateButton("Save \"" .. typed .. "\" to list...", function() M.OpenOptions(typed) end)
    end
    root:CreateButton("Edit list...", function() M.OpenOptions() end)
end

function ns.SetupMailButton()
    if button or not SendMailNameEditBox then return end

    button = CreateFrame("Button", "PenpalsRecipientButton", SendMailNameEditBox)
    button:SetSize(24, 24)
    button:SetPoint("LEFT", SendMailNameEditBox, "RIGHT", 2, 0)
    button:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    button:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")

    button:SetScript("OnClick", function(self)
        MenuUtil.CreateContextMenu(self, BuildMenu)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Penpals")
        GameTooltip:AddLine("Pick a saved recipient.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
end
