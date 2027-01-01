local _, ns = ...
local M = ns.M

local button

local function FillRecipient(fullName)
    -- Never write into, or move focus to, a Send Mail tab that isn't showing.
    if not (SendMailFrame and SendMailFrame:IsVisible()) then return end
    local box = SendMailNameEditBox
    box:SetText(fullName)
    box:SetCursorPosition(0)
    if not SendMailSubjectEditBox then return end
    if M.ControllerUI() then
        -- Typing takes a keyboard, so only point at the subject instead of starting to type in it.
        M.SetControllerTarget(MailFrame, SendMailSubjectEditBox)
    else
        SendMailSubjectEditBox:SetFocus()
    end
end

local function BuildMenu(_, root)
    root:CreateTitle("Send to")

    -- Picking someone to write to is why the menu is open, so the pen pals come first.
    local list = M.GetContacts(true)
    if #list > 20 and root.SetScrollMode then root:SetScrollMode(21 * 20) end
    for _, c in ipairs(list) do
        local name = c.name
        local text = M.FormatName(name, c.class, c.state)
        local item = root:CreateButton(text, function() FillRecipient(name) end)
        -- A note is a reminder of who they are, so it shows when you hover them here too.
        if c.note and item and item.SetTooltip then
            item:SetTooltip(function(tooltip)
                tooltip:SetText(text)
                M.AddNoteLine(tooltip, c.note)
            end)
        end
    end
    if #list > 0 then root:CreateDivider() end

    -- An unsaved name already typed in To: is carried into the new pen pal popup.
    local typed = M.NormalizeName(SendMailNameEditBox:GetText())
    local prefill = typed and not M.HasContact(typed) and typed or nil
    root:CreateButton("Add pen pal...", function()
        -- You add someone at the mailbox to write to them, so they go straight into To:.
        M.ShowAddPopup(prefill, FillRecipient)
    end)
    root:CreateButton("Manage pen pals...", function() M.OpenOptions(true) end)
end

function ns.SetupMailButton()
    if button or not SendMailNameEditBox then return end

    -- The game reacts to a frame created inside an open window by searching that window for buttons
    -- again. Starting out on UIParent keeps Penpals out of that.
    button = CreateFrame("Button", "PenpalsRecipientButton", UIParent)
    button:SetParent(SendMailNameEditBox)
    button:SetSize(24, 24)
    button:SetPoint("LEFT", SendMailNameEditBox, "RIGHT", 2, 0)
    button:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    button:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")

    -- The game would go from To: to Subject on right, since the middle of that box is closer.
    M.LinkControllerButtons(SendMailNameEditBox, "RIGHT", button)

    button:SetScript("OnClick", function(self)
        M.OpenMenu(self, BuildMenu)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Penpals")
        GameTooltip:AddLine("Pick a pen pal, or add a new one.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
end
