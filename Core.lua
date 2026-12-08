local ADDON_NAME, ns = ...

local M = {}
ns.M = M

local DEFAULTS = {
    schema = 3,
    autoAddSelf = true,
    contacts = {}, -- ["first surname"] = { name = "First Surname", class = "MAGE" }
}

local listeners = {}

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.Print(msg)
    print("|cff33ccffPenpals|r: " .. msg)
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------

-- Forever names are "First Surname"; casing is kept as typed since the game matches either way.
function M.NormalizeName(input)
    if type(input) ~= "string" then return nil end
    input = trim(input):gsub("%s+", " ")
    if input == "" then return nil end
    return input
end

-- UnitName's second return is the surname on Forever (there are no realms).
function M.UnitFullName(unit)
    local first, surname = UnitName(unit)
    if not first then return nil end
    if type(surname) == "string" and surname ~= "" then
        return first .. " " .. surname
    end
    return first
end

local function KeyFor(name)
    return name:lower()
end

---------------------------------------------------------------------------
-- Classes
---------------------------------------------------------------------------

local classList, classByToken

-- Forever's nine classes; asking the client could also return classes Forever doesn't have.
local FOREVER_CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

local function BuildClasses()
    classList, classByToken = {}, {}
    for _, token in ipairs(FOREVER_CLASSES) do
        local localized = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]
        local entry = { token = token, name = localized or (token:sub(1, 1) .. token:sub(2):lower()) }
        classList[#classList + 1] = entry
        classByToken[token] = entry
    end
    table.sort(classList, function(a, b) return a.name < b.name end)
end

function M.GetClasses()
    if not classList then BuildClasses() end
    return classList
end

function M.ClassName(token)
    if not classByToken then BuildClasses() end
    local entry = token and classByToken[token]
    return entry and entry.name or nil
end

function M.ClassColor(token)
    if not token then return nil end
    if C_ClassColor and C_ClassColor.GetClassColor then
        local c = C_ClassColor.GetClassColor(token)
        if c then return c end
    end
    return RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
end

function M.Colorize(text, token)
    local c = M.ClassColor(token)
    if c and c.WrapTextInColorCode then return c:WrapTextInColorCode(text) end
    return text
end

function M.SetClassIcon(texture, token)
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
    if coords then
        texture:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        texture:SetTexCoord(unpack(coords))
    else
        texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

---------------------------------------------------------------------------
-- Recipient list
---------------------------------------------------------------------------

function M.OnChange(fn)
    listeners[#listeners + 1] = fn
end

local function Changed()
    for _, fn in ipairs(listeners) do fn() end
end

function M.HasContact(name)
    return M.db.contacts[KeyFor(name)] ~= nil
end

function M.GetContact(name)
    return M.db.contacts[KeyFor(name)]
end

function M.SetContact(name, classToken)
    M.db.contacts[KeyFor(name)] = { name = name, class = classToken }
    Changed()
end

function M.RemoveContact(name)
    M.db.contacts[KeyFor(name)] = nil
    Changed()
end

-- The character you're logged in on, which the To: menu leaves out and the window marks.
function M.IsCurrentCharacter(name)
    local me = M.UnitFullName("player")
    return me ~= nil and KeyFor(me) == KeyFor(name)
end

-- Sorted array of { name = "First Surname", class = "TOKEN" }.
function M.GetContacts(excludeCurrent)
    local list = {}
    for _, info in pairs(M.db.contacts) do
        if not (excludeCurrent and M.IsCurrentCharacter(info.name)) then
            list[#list + 1] = { name = info.name, class = info.class }
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end

---------------------------------------------------------------------------
-- Class detection (only from characters the client already knows about)
---------------------------------------------------------------------------

local function TokenFromLocalized(localized)
    if not localized or localized == "" then return nil end
    for _, list in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
        for token, name in pairs(list) do
            if name == localized then return token end
        end
    end
    return nil
end

local function TokenFromClassID(classID)
    if not classID then return nil end
    local _, token = GetClassInfo(classID)
    return token
end

-- Roster names may come as "First Surname" or "First-Surname"; both match the same key.
local function Report(found, name, token, source)
    if type(name) ~= "string" or name == "" or not token then return end
    for _, key in ipairs({ KeyFor(name), KeyFor((name:gsub("%-", " "))) }) do
        if not found[key] then found[key] = { class = token, source = source } end
    end
end

local function ScanUnit(found, unit, source)
    if UnitExists(unit) and UnitIsPlayer(unit) then
        local _, token = UnitClass(unit)
        Report(found, M.UnitFullName(unit), token, source)
    end
end

local function ScanUnits(found)
    ScanUnit(found, "player", "You")
    ScanUnit(found, "target", "Target")
    ScanUnit(found, "mouseover", "Mouse-over")
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local inRaid = IsInRaid and IsInRaid()
    local prefix, label = inRaid and "raid" or "party", inRaid and "Raid member" or "Party member"
    for i = 1, n do ScanUnit(found, prefix .. i, label) end
end

local function ScanGuild(found)
    if not (IsInGuild and IsInGuild()) then return end
    if GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() do
            local name, _, _, _, _, _, _, _, _, _, token = GetGuildRosterInfo(i)
            Report(found, name, token, "Guildmate")
        end
    end
    -- The roster above can skip offline members; the guild club list includes them.
    if C_Club and C_Club.GetGuildClubId and C_Club.GetClubMembers and C_Club.GetMemberInfo then
        local clubId = C_Club.GetGuildClubId()
        for _, memberId in ipairs(clubId and C_Club.GetClubMembers(clubId) or {}) do
            local info = C_Club.GetMemberInfo(clubId, memberId)
            if info then Report(found, info.name, TokenFromClassID(info.classID), "Guildmate") end
        end
    end
end

local function ScanFriends(found)
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        for i = 1, C_FriendList.GetNumFriends() do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info then Report(found, info.name, TokenFromLocalized(info.className), "Friend") end
        end
    end
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        for i = 1, BNGetNumFriends() do
            local account = C_BattleNet.GetFriendAccountInfo(i)
            local game = account and account.gameAccountInfo
            if game and game.isOnline and game.characterName then
                Report(found, game.characterName, TokenFromLocalized(game.className), "Battle.net friend")
            end
        end
    end
end

local function CollectKnown()
    -- First label wins, so lasting relationships beat "Target"/"Mouse-over".
    local found = {}
    ScanUnit(found, "player", "You")
    ScanGuild(found)
    ScanFriends(found)
    ScanUnits(found)
    return found
end

-- Returns class token and how you know them ("Guildmate", "Friend", ...), or nil when nobody by that name is known.
function M.FindClass(name)
    name = M.NormalizeName(name)
    if not name then return nil end
    local hit = CollectKnown()[KeyFor(name)]
    if hit then return hit.class, hit.source end
    return nil
end

-- Fills in (and saves) the class of pen pals saved without one. Never replaces a class.
-- scan: optional function(found) to check one source instead of everything.
function M.LearnClasses(scan)
    if not M.db then return end
    local missing = false
    for _, info in pairs(M.db.contacts) do
        if not info.class then missing = true break end
    end
    if not missing then return end

    local found, learned = {}, false
    if scan then scan(found) else found = CollectKnown() end
    for key, info in pairs(M.db.contacts) do
        local hit = not info.class and found[key]
        if hit then
            info.class = hit.class
            learned = true
        end
    end
    if learned then Changed() end
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

local function InitDB()
    PenpalsDB = PenpalsDB or {}
    for k, v in pairs(DEFAULTS) do
        if PenpalsDB[k] == nil then
            PenpalsDB[k] = type(v) == "table" and {} or v
        end
    end
    M.db = PenpalsDB
end

local function AddCurrentCharacter()
    if not M.db.autoAddSelf then return end
    local name = M.UnitFullName("player")
    local _, token = UnitClass("player")
    if name and token then
        local existing = M.GetContact(name)
        if not existing or existing.class ~= token or existing.name ~= name then
            M.SetContact(name, token)
        end
    end
end

local LEARN_EVENTS = {
    "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "GROUP_ROSTER_UPDATE",
    "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE", "BN_FRIEND_INFO_CHANGED",
}

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("MAIL_SHOW")
for _, e in ipairs(LEARN_EVENTS) do pcall(events.RegisterEvent, events, e) end
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitDB()
    elseif event == "PLAYER_LOGIN" then
        AddCurrentCharacter()
        M.LearnClasses()
    elseif event == "MAIL_SHOW" then
        if ns.SetupMailButton then ns.SetupMailButton() end
        M.LearnClasses()
    elseif not M.db then
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        M.LearnClasses(function(found) ScanUnit(found, "target", "Target") end)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        M.LearnClasses(function(found) ScanUnit(found, "mouseover", "Mouse-over") end)
    elseif event == "GROUP_ROSTER_UPDATE" then
        M.LearnClasses(ScanUnits)
    elseif event == "GUILD_ROSTER_UPDATE" then
        M.LearnClasses(ScanGuild)
    else
        M.LearnClasses(ScanFriends)
    end
end)

SLASH_PENPALS1 = "/penpals"
SLASH_PENPALS2 = "/pals"
SlashCmdList.PENPALS = function()
    M.OpenOptions()
end
