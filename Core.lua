local ADDON_NAME, ns = ...

local M = {}
ns.M = M

local DEFAULTS = {
    schema = 4,
    autoAddSelf = true,
    -- ["first surname"] = { name = "First Surname", class = "MAGE", verified = time, seenAt = time,
    --                       notFound = time, ruleset = "..." }; all but name optional.
    contacts = {},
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

---------------------------------------------------------------------------
-- Scopes: optional rules another file adds (Ruleset.lua keeps each ruleset's pen pals apart).
-- scope.Tag(info) runs when a pen pal is saved or seen; scope.Shows(info) says if it belongs here.
-- A pen pal a scope hides is treated as not saved at all, so nothing here can see or change it.
---------------------------------------------------------------------------

local scopes = {}

function M.AddScope(scope)
    scopes[#scopes + 1] = scope
end

local function Tag(info)
    for _, scope in ipairs(scopes) do
        if scope.Tag then scope.Tag(info) end
    end
end

local function Shows(info)
    for _, scope in ipairs(scopes) do
        if scope.Shows and not scope.Shows(info) then return false end
    end
    return true
end

local function Lookup(name)
    local info = name and M.db.contacts[KeyFor(name)]
    if info and Shows(info) then return info end
    return nil
end

function M.HasContact(name)
    return Lookup(name) ~= nil
end

function M.GetContact(name)
    return Lookup(name)
end

-- Saving the same name again (a new class, a change of case) keeps what Penpals has seen of them.
-- A different name starts over: the old name's sightings say nothing about the new one.
function M.SetContact(name, classToken)
    local key = KeyFor(name)
    local old = Lookup(name)
    local info = { name = name, class = classToken }
    if old then
        info.verified, info.seenAt, info.notFound, info.ruleset = old.verified, old.seenAt, old.notFound, old.ruleset
    end
    M.db.contacts[key] = info
    Tag(info)
    Changed()
end

function M.RemoveContact(name)
    if Lookup(name) then M.db.contacts[KeyFor(name)] = nil end
    Changed()
end

-- The character you're logged in on, which the To: menu leaves out and the window marks.
function M.IsCurrentCharacter(name)
    local me = M.UnitFullName("player")
    return me ~= nil and KeyFor(me) == KeyFor(name)
end

-- "verified" once the game has shown the name is real, "notfound" after mail to it bounced,
-- otherwise "unseen". A pen pal is never un-verified on its own: not seeing someone proves nothing.
function M.GetState(info)
    if info.notFound then return "notfound" end
    if info.verified then return "verified" end
    return "unseen"
end

-- Sorted array of { name, class, state, seenAt, notFound }.
function M.GetContacts(excludeCurrent)
    local list = {}
    for _, info in pairs(M.db.contacts) do
        if Shows(info) and not (excludeCurrent and M.IsCurrentCharacter(info.name)) then
            list[#list + 1] = {
                name = info.name, class = info.class, state = M.GetState(info),
                seenAt = info.seenAt, notFound = info.notFound,
            }
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end

-- A pen pal's name as both lists show it: class colored once verified, muted until then,
-- gray once mail to it bounced.
local MUTED_GRAY = 0.5
function M.FormatName(text, token, state)
    if state == "notfound" then return "|cff808080" .. text .. "|r" end
    if state == "verified" then return M.Colorize(text, token) end
    local c = M.ClassColor(token)
    local r, g, b = 1, 1, 1
    if c then r, g, b = c.r, c.g, c.b end
    -- Halfway to gray: still reads as the class, but quieter, like an offline friend.
    local function mix(v) return math.floor(((v + MUTED_GRAY) / 2) * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x%s|r", mix(r), mix(g), mix(b), text)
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

-- Roster and chat names may come as "First Surname" or "First-Surname"; both are the same character.
local function PlainName(name)
    if type(name) ~= "string" or name == "" then return nil end
    return (name:gsub("%-", " "))
end

-- found[key] = { name, class, source }. The first report of a name wins.
local function Report(found, name, token, source)
    name = PlainName(name)
    if not name then return end
    local key = KeyFor(name)
    if not found[key] then found[key] = { name = name, class = token, source = source } end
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
            -- Only a character in this game: the same name in another version of WoW is someone else.
            local here = game and (not (game.wowProjectID and WOW_PROJECT_ID) or game.wowProjectID == WOW_PROJECT_ID)
            if here and game.isOnline and game.characterName then
                Report(found, game.characterName, TokenFromLocalized(game.className), "Battle.net friend")
            end
        end
    end
end

-- The /who results, from Penpals' own check or one you typed.
local function ScanWho(found)
    if not (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo) then return end
    for i = 1, C_FriendList.GetNumWhoResults() do
        local info = C_FriendList.GetWhoInfo(i)
        if info then Report(found, info.fullName, info.filename, "Who") end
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

---------------------------------------------------------------------------
-- Verification: the game showing a name proves the character is real
---------------------------------------------------------------------------

-- Pen pals whose seenAt was already written this session, so sightings don't rewrite it nonstop.
local seenThisSession = {}

-- Records a sighting of a pen pal. Returns true when something the lists show changed.
-- The game's class and spelling win, since they're definitive for that exact name.
-- typed: the name came from you (a mail's recipient), so its spelling isn't the game's.
local function Saw(name, token, typed)
    name = PlainName(name)
    local info = name and Lookup(name)
    if not info then return false end
    local key, changed = KeyFor(name), false
    if not info.verified then info.verified = time() changed = true end
    if info.notFound then info.notFound = nil changed = true end
    if token and info.class ~= token then info.class = token changed = true end
    if not typed and info.name ~= name then info.name = name changed = true end
    if not seenThisSession[key] then
        seenThisSession[key] = true
        info.seenAt = time()
    end
    Tag(info)
    return changed
end

function M.Saw(name, token, typed)
    if M.db and Saw(name, token, typed) then Changed() end
end

-- True when every pen pal listed here is verified and seen this session, so roster scans can wait.
local function Settled()
    for key, info in pairs(M.db.contacts) do
        if Shows(info) and not (info.verified and not info.notFound and seenThisSession[key]) then
            return false
        end
    end
    return true
end

local function Apply(found)
    local changed = false
    for _, hit in pairs(found) do
        if Saw(hit.name, hit.class) then changed = true end
    end
    if changed then Changed() end
end

-- Checks the characters the game knows about against the pen pals.
-- scan: optional function(found) to check one source instead of everything.
-- force: scan even when everyone is settled (cheap sources like a single unit).
function M.CheckSightings(scan, force)
    if not M.db then return end
    if not force and Settled() then return end
    local found
    if scan then
        found = {}
        scan(found)
    else
        found = CollectKnown()
    end
    Apply(found)
end

-- Marks a pen pal whose mail bounced because the game has no character by that name.
function M.MarkNotFound(name)
    local info = M.db and Lookup(M.NormalizeName(name))
    if not info then return end
    info.notFound = time()
    Changed()
end

-- Saves the game's word on a just-added pen pal, if it knows them already.
function M.VerifyIfKnown(name)
    name = M.NormalizeName(name)
    local hit = name and CollectKnown()[KeyFor(name)]
    if hit then M.Saw(hit.name, hit.class) end
end

-- Asks /who whether a pen pal is online right now and says what it found.
local whoPending
function M.LookOnline(name)
    if not (C_FriendList and C_FriendList.SendWho) then return end
    whoPending = name
    C_FriendList.SendWho('n-"' .. name .. '"')
end

local function WhoReturned()
    if not M.db then return end
    local found = {}
    ScanWho(found)
    Apply(found)
    local name = whoPending
    if not name then return end
    whoPending = nil
    if found[KeyFor(name)] then
        M.Print(name .. " is online.")
    else
        M.Print(name .. " isn't online right now. Penpals will notice when they are.")
    end
end

---------------------------------------------------------------------------
-- Mail: a delivered mail verifies the recipient, a bounce for an unknown name marks it not found
---------------------------------------------------------------------------

local lastSent -- { name, at } for the most recent SendMail, until the game answers

local function TrackMail()
    if not SendMail or not hooksecurefunc then return end
    hooksecurefunc("SendMail", function(recipient)
        local name = M.NormalizeName(recipient)
        lastSent = name and { name = name, at = GetTime() } or nil
    end)
end

local function MailDelivered()
    if lastSent then M.Saw(lastSent.name, nil, true) end
    lastSent = nil
end

-- The unknown-recipient error can arrive before or after MAIL_FAILED, so the recipient is kept
-- a few seconds. Any other refusal (wrong faction, full mailbox) says nothing about the name.
local function MailError(message)
    local unknown = ERR_MAIL_TARGET_NOT_FOUND
    if not (lastSent and unknown and message == unknown) then return end
    if GetTime() - lastSent.at <= 5 then M.MarkNotFound(lastSent.name) end
    lastSent = nil
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

local SCHEMA = 4 -- 4: pen pals can carry verified, seenAt, notFound and ruleset

local function InitDB()
    PenpalsDB = PenpalsDB or {}
    for k, v in pairs(DEFAULTS) do
        if PenpalsDB[k] == nil then
            PenpalsDB[k] = type(v) == "table" and {} or v
        end
    end
    -- Pen pals saved before verification start out unverified; the login scan verifies who it can.
    if PenpalsDB.schema < SCHEMA then PenpalsDB.schema = SCHEMA end
    M.db = PenpalsDB
end

local function AddCurrentCharacter()
    local name = M.UnitFullName("player")
    local _, token = UnitClass("player")
    if not (name and token) then return end
    if M.db.autoAddSelf and not M.GetContact(name) then M.SetContact(name, token) end
    -- Logging in on a character is proof it exists, whether it was added by hand or just now.
    M.Saw(name, token)
end

-- Anyone who talks where you can see it exists. The sender's class comes from their GUID.
local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_CHANNEL",
}
local isChat = {}
for _, e in ipairs(CHAT_EVENTS) do isChat[e] = true end

local function SawChat(sender, guid)
    local token
    if guid and guid ~= "" and GetPlayerInfoByGUID then
        local ok, _, englishClass = pcall(GetPlayerInfoByGUID, guid)
        if ok then token = englishClass end
    end
    M.Saw(sender, token)
end

local WATCH_EVENTS = {
    "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "GROUP_ROSTER_UPDATE",
    "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE", "BN_FRIEND_INFO_CHANGED", "WHO_LIST_UPDATE",
    "MAIL_SEND_SUCCESS", "UI_ERROR_MESSAGE",
}

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("MAIL_SHOW")
for _, e in ipairs(WATCH_EVENTS) do pcall(events.RegisterEvent, events, e) end
for _, e in ipairs(CHAT_EVENTS) do pcall(events.RegisterEvent, events, e) end
events:SetScript("OnEvent", function(_, event, ...)
    local arg1 = ...
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitDB()
        TrackMail()
    elseif event == "PLAYER_LOGIN" then
        AddCurrentCharacter()
        M.CheckSightings(nil, true)
    elseif not M.db then
        return
    elseif event == "MAIL_SHOW" then
        if ns.SetupMailButton then ns.SetupMailButton() end
        M.CheckSightings()
    elseif isChat[event] then
        local sender, guid = select(2, ...), select(12, ...)
        SawChat(sender, guid)
    elseif event == "PLAYER_TARGET_CHANGED" then
        M.CheckSightings(function(found) ScanUnit(found, "target", "Target") end, true)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        M.CheckSightings(function(found) ScanUnit(found, "mouseover", "Mouse-over") end, true)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        M.CheckSightings(function(found) ScanUnit(found, arg1, "Nearby") end, true)
    elseif event == "GROUP_ROSTER_UPDATE" then
        M.CheckSightings(ScanUnits)
    elseif event == "GUILD_ROSTER_UPDATE" then
        M.CheckSightings(ScanGuild)
    elseif event == "WHO_LIST_UPDATE" then
        WhoReturned()
    elseif event == "MAIL_SEND_SUCCESS" then
        MailDelivered()
    elseif event == "UI_ERROR_MESSAGE" then
        MailError(select(2, ...))
    else
        M.CheckSightings(ScanFriends)
    end
end)

SLASH_PENPALS1 = "/penpals"
SLASH_PENPALS2 = "/pals"
SlashCmdList.PENPALS = function()
    M.OpenOptions()
end
