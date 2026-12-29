local _, ns = ...
local M = ns.M

-- Lets a controller move around Penpals' own windows. The game keeps a list of open windows for its
-- controller UI: the d-pad moves in the focused one, A clicks, B closes, and the triggers go to the
-- window beside it. Joining that list is also what makes Penpals work with controller addons built on
-- the game's controller UI, like Controller Forever. ConsolePort has its own cursor and its own list.
--
-- Only call the game's functions used here. They're the ones it guards so an addon can call them
-- without blocking its controller code, and it refuses even those in combat, so windows leave the list
-- when combat starts and join again after.

local windows = {} -- in the order they were added
local byFrame = {}
local inCombat = false
local pendingTarget -- { frame, button } for SetControllerTarget

function M.ControllerUI()
    return InputUtil ~= nil and InputUtil.IsGamepadUIEnabled ~= nil and InputUtil.IsGamepadUIEnabled() == true
end

local function Manager()
    local manager = GamepadMode and GamepadMode.FrameControlsManager
    if manager and manager.HandlePopupShown and SmartNavigation and SmartNavigation_MarkFrameIgnored then
        return manager
    end
end

local function Refused()
    return inCombat or InCombatLockdown()
        or C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)
end

-- Keeps the controller's cursor off a frame and what's in it, or lets it back on.
local function Skip(frame, skip)
    if not frame then return end
    if skip then SmartNavigation_MarkFrameIgnored(frame) else SmartNavigation_ClearIgnoreStatus(frame) end
end

local function Join(manager, window)
    local frame = window.frame
    if window.opts.prepare then window.opts.prepare(Skip) end
    window.joined = true
    -- A popup gives the focus back to the window it was opened from when it closes.
    if window.opts.popup then manager:HandlePopupShown(frame) else manager:FrameShown(frame) end
    local target = window.opts.target and window.opts.target()
    if target then SmartNavigation:SetTargetButtonForFrame(frame, target) end
end

local function Leave(manager, window)
    window.joined = false
    if window.opts.popup then manager:HandlePopupHide(window.frame) else manager:FrameHidden(window.frame) end
end

local function Update()
    local manager = Manager()
    if not manager then return end
    if not M.ControllerUI() then
        -- The game empties its list itself when the controller UI is turned off.
        for _, window in ipairs(windows) do window.joined = false end
        return
    end
    if Refused() then return end
    -- Closed ones first, so the focus is back where it belongs before another window takes it.
    for _, window in ipairs(windows) do
        if window.joined and (window.closed or not window.frame:IsShown()) then Leave(manager, window) end
        window.closed = false
    end
    for _, popups in ipairs({ false, true }) do
        for _, window in ipairs(windows) do
            if (window.opts.popup or false) == popups and not window.joined and window.frame:IsShown() then
                Join(manager, window)
            end
        end
    end
    if pendingTarget then
        SmartNavigation:SetTargetButtonForFrame(pendingTarget.frame, pendingTarget.button)
        pendingTarget = nil
    end
end

-- A frame later, once the window has its size and contents, and away from the click that opened it.
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self)
    self:Hide()
    Update()
end)

local function LeaveForCombat()
    local manager = Manager()
    if not manager or not M.ControllerUI() or Refused() then return end
    for _, window in ipairs(windows) do
        if window.joined then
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
-- opts.prepare(skip): runs before it joins; skip(frame, true) keeps the cursor off a frame.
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
    frame:HookScript("OnShow", function() driver:Show() end)
    frame:HookScript("OnHide", function()
        window.closed = true
        driver:Show()
    end)
    -- ConsolePort only looks for new windows as the game loads, and Penpals makes its own later.
    if ConsolePort and ConsolePort.AddInterfaceCursorFrame then ConsolePort:AddInterfaceCursorFrame(frame) end
end

-- Puts the controller's cursor on a button in one of the game's windows. It waits for the next update,
-- since the focus has to be back in that window first or the game returns to the button it was on.
function M.SetControllerTarget(frame, button)
    pendingTarget = { frame = frame, button = button }
    driver:Show()
end
