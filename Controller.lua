local _, ns = ...
local M = ns.M

-- Lets a controller move around Penpals' own windows. The game keeps a list of open windows for its
-- controller UI: the d-pad moves in the focused one, A clicks, B closes, and the triggers go to the
-- window beside it. Joining that list is also what makes Penpals work with controller addons built on
-- the game's controller UI, like Controller Forever.
--
-- Only call the game's functions used here. They're the ones it guards so an addon can call them
-- without blocking its controller code, and it refuses even those in combat, so windows leave the list
-- when combat starts and join again after.

local windows = {} -- in the order they were added
local byFrame = {}
local inCombat = false
local pendingTarget -- { frame, button } for SetControllerTarget
local pendingLinks = {} -- { from, direction, to } for LinkControllerButtons

function M.ControllerUI()
    return InputUtil ~= nil and InputUtil.IsGamepadUIEnabled ~= nil and InputUtil.IsGamepadUIEnabled() == true
end

-- The game's window list, or nil while the controller UI is off.
local function ActiveManager()
    local manager = GamepadMode and GamepadMode.FrameControlsManager
    if M.ControllerUI() and manager and manager.HandlePopupShown and SmartNavigation then return manager end
end

local function Refused()
    return inCombat or InCombatLockdown()
        or C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)
end

-- What a window's prepare function can do.
local nav = {}

-- Keeps the controller's cursor off a frame and what's in it, or lets it back on.
function nav.Skip(frame, skip)
    if not frame then return end
    if skip then SmartNavigation_MarkFrameIgnored(frame) else SmartNavigation_ClearIgnoreStatus(frame) end
end

-- Makes the d-pad go from one button to another. The game only looks 45 degrees either side of the
-- direction pressed, so it misses buttons further off. Without a button, it's back to the game's pick.
function nav.Link(from, direction, to)
    if not from then return end
    direction = SMART_NAV_INPUT_DIRECTION[direction]
    if to then
        SmartNavigation_AddJumpNavigationOverride(from, direction, to)
    else
        SmartNavigation_ClearJumpNavigationOverridesInDirection(from, direction)
    end
end

local function Prepare(window)
    window.changed = false
    if window.opts.prepare then window.opts.prepare(nav) end
end

local function Join(manager, window, takeFocus)
    local frame, opts = window.frame, window.opts
    Prepare(window)
    window.joined = true
    window.parked = false
    -- A popup gives the focus back to the window it was opened from when it closes.
    if opts.popup then manager:HandlePopupShown(frame) else manager:FrameShown(frame, nil, takeFocus) end
    if opts.wrap then SmartNavigation:SetWrapping(frame, true) end
    if opts.scroll then SmartNavigation:SetScrollFrameForFrame(frame, opts.scroll) end
    local target = opts.target and opts.target()
    if target then SmartNavigation:SetTargetButtonForFrame(frame, target) end
end

local function Leave(manager, window)
    window.joined = false
    if window.opts.popup then manager:HandlePopupHide(window.frame) else manager:FrameHidden(window.frame) end
end

local function Update()
    local manager = ActiveManager()
    if not manager or Refused() then
        pendingTarget = nil
        -- The game empties its list itself when the controller UI is turned off.
        if not manager then
            for _, window in ipairs(windows) do window.joined = false end
        end
        return
    end
    for _, link in ipairs(pendingLinks) do nav.Link(unpack(link)) end
    pendingLinks = {}
    for _, window in ipairs(windows) do
        if window.lostFocus and window.frame:IsShown() then window.frame:Hide() end
        window.lostFocus = false
        if window.joined and (window.rejoin or not window.frame:IsShown()) then Leave(manager, window) end
        window.rejoin = false
    end
    for _, popups in ipairs({ false, true }) do
        for _, window in ipairs(windows) do
            if (window.opts.popup or false) == popups and window.frame:IsShown() then
                if window.joined then
                    if window.changed then Prepare(window) end
                elseif not window.parked or window.hadFocus then
                    Join(manager, window, true)
                elseif manager.isUIFocused then
                    -- The controller is in another window, so join it without taking over.
                    if not popups then Join(manager, window, false) end
                end
            end
        end
    end
    if pendingTarget then
        SmartNavigation:SetTargetButtonForFrame(pendingTarget.frame, pendingTarget.button)
        pendingTarget = nil
    end
end

-- Joining waits a frame, so the window has its size and contents by then.
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self)
    self:Hide()
    Update()
end)

-- A window that was open in combat is parked: it only takes the controller back when the fight ends if
-- it had it when the fight started. Otherwise the d-pad would stop playing the game mid-pull.
local function LeaveForCombat()
    local manager = ActiveManager()
    if not manager or Refused() then return end
    for _, window in ipairs(windows) do
        if window.opts.closeInCombat then window.frame:Hide() end
    end
    local hadFocus = false
    for _, window in ipairs(windows) do
        if window.joined and manager.isUIFocused and manager:GetActiveFrame() == window.frame then hadFocus = true end
    end
    for _, window in ipairs(windows) do
        if window.joined then
            window.parked, window.hadFocus = true, hadFocus
            Leave(manager, window)
            SmartNavigation:RemovePanelInfo(window.frame)
        end
    end
end

driver:SetScript("OnEvent", function(self, event, restriction, state)
    if event == "PLAYER_REGEN_DISABLED" then
        LeaveForCombat()
        inCombat = true
        return
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- Comes just before the game starts refusing, so there's still time to leave.
        if restriction == Enum.AddOnRestrictionType.Combat and state == Enum.AddOnRestrictionState.Activating then
            LeaveForCombat()
            return
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    end
    self:Show()
end)
for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "ADDON_RESTRICTION_STATE_CHANGED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
    pcall(driver.RegisterEvent, driver, e)
end

-- Makes one of Penpals' windows reachable with a controller while it's open. Call it once per window,
-- while it's still hidden.
-- opts.popup: opened from another window, which gets the focus back.
-- opts.closeOnUnfocus: closes when the controller moves elsewhere, like the game's menus.
-- opts.closeInCombat: closes when a fight starts.
-- opts.wrap: up from the top goes to the bottom, and back.
-- opts.scroll: the scroll frame the right stick moves.
-- opts.prepare(nav): sets up skips and links, before it joins and after ControllerWindowChanged.
-- opts.target(): what the cursor starts on; the top left button without it.
function M.AddControllerWindow(frame, opts)
    if byFrame[frame] then return end
    local window = { frame = frame, opts = opts or {} }
    windows[#windows + 1] = window
    byFrame[frame] = window
    frame.SmartNavigationCloseHandler = function(self)
        self:Hide()
        return true
    end
    if window.opts.closeOnUnfocus then
        frame.UnfocusGamepad = function(self)
            if not self:IsShown() then return end
            window.lostFocus = true
            driver:Show()
        end
    end
    frame:HookScript("OnShow", function()
        window.lostFocus, window.hadFocus = false, false
        window.parked = ActiveManager() ~= nil and Refused()
        driver:Show()
    end)
    -- Leaves right away. The game notices the window closing too, and would send the cursor to whichever
    -- window is first in its list instead of the one this was opened from.
    frame:HookScript("OnHide", function()
        window.parked, window.hadFocus = false, false
        local manager = window.joined and ActiveManager()
        if manager and not Refused() then Leave(manager, window) end
        driver:Show()
    end)
end

-- Moves the controller to a window that was already open.
function M.FocusControllerWindow(frame)
    local window = byFrame[frame]
    if not window or (ActiveManager() and Refused()) then return end
    window.rejoin, window.parked = true, false
    driver:Show()
end

-- Runs a window's prepare again, after its buttons changed.
function M.ControllerWindowChanged(frame)
    local window = byFrame[frame]
    if not window then return end
    window.changed = true
    driver:Show()
end

-- Puts the controller's cursor on a button in one of the game's windows. It waits for the next update,
-- since the focus has to be back in that window first or the game returns to the button it was on.
function M.SetControllerTarget(frame, button)
    pendingTarget = { frame = frame, button = button }
    driver:Show()
end

-- Makes the d-pad go from one of the game's buttons to one of ours. It waits until the controller UI is
-- on and there's no fight, and then stays that way.
function M.LinkControllerButtons(from, direction, to)
    pendingLinks[#pendingLinks + 1] = { from, direction, to }
    driver:Show()
end
