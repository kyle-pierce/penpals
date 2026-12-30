local ADDON_NAME, ns = ...

local M = {}
ns.M = M

local DEFAULTS = {
    schema = 4,
    autoAddSelf = true,
    -- ["first surname"] = { name = "First Surname", class = "MAGE", verified = time, seenAt = time,
    --                       notFound = time, ruleset = "...", note = "..." }; all but name optional.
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
-- Rosters and chat can write them "First-Surname", and names never contain a hyphen, so it's a space.
function M.NormalizeName(input)
    if type(input) ~= "string" then return nil end
    input = trim((input:gsub("%-", " "))):gsub("%s+", " ")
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
-- scope.Key(key, info) extends the storage key, so two scopes can each keep someone with the same
-- name; info is nil when looking up in the current scope.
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

local function StoreKey(name, info)
    local key = KeyFor(name)
    for _, scope in ipairs(scopes) do
        if scope.Key then key = scope.Key(key, info) end
    end
    return key
end

-- Returns the pen pal saved here under this name, and where it's stored. A pen pal a scope hasn't
-- tagged yet (saved before the scope existed) is stored under the plain name.
local function Lookup(name)
    if not name then return nil end
    for _, key in ipairs({ StoreKey(name), KeyFor(name) }) do
        local info = M.db.contacts[key]
        if info and Shows(info) then return info, key end
    end
    return nil
end

-- Tags a pen pal and moves it to the key its tags call for.
local function Place(info, oldKey)
    Tag(info)
    local key = StoreKey(info.name, info)
    if oldKey and oldKey ~= key then M.db.contacts[oldKey] = nil end
    M.db.contacts[key] = info
end

function M.HasContact(name)
    return Lookup(name) ~= nil
end

function M.GetContact(name)
    return Lookup(name)
end

-- A pen pal's fields are about one of two things. The name: verified, seenAt and notFound are
-- what Penpals has seen of that exact spelling. The person: note and ruleset.
-- Saving the same name again (a new class, a change of case) keeps everything.
function M.SetContact(name, classToken)
    local old, oldKey = Lookup(name)
    local info = {}
    for k, v in pairs(old or {}) do info[k] = v end
    info.name, info.class = name, classToken
    Place(info, oldKey)
    Changed()
end

-- A different name keeps what's about the person and starts the name's sightings over, since
-- the old name's say nothing about the new one.
function M.RenameContact(oldName, newName, classToken)
    local old, oldKey = Lookup(oldName)
    if not old then return end
    M.db.contacts[oldKey] = nil
    Place({ name = newName, class = classToken, note = old.note, ruleset = old.ruleset })
    Changed()
end

-- Saves a pen pal's note; an empty one clears it.
function M.SetNote(name, note)
    local info = Lookup(name)
    if not info then return end
    note = type(note) == "string" and trim(note):gsub("%s+", " ") or ""
    if note == "" then note = nil end
    if info.note == note then return end
    info.note = note
    Changed()
end

function M.RemoveContact(name)
    local _, key = Lookup(name)
    if key then M.db.contacts[key] = nil end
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

-- Sorted array of { name, class, state, seenAt, notFound, note }.
function M.GetContacts(excludeCurrent)
    local list = {}
    for _, info in pairs(M.db.contacts) do
        if Shows(info) and not (excludeCurrent and M.IsCurrentCharacter(info.name)) then
            list[#list + 1] = {
                name = info.name, class = info.class, state = M.GetState(info),
                seenAt = info.seenAt, notFound = info.notFound, note = info.note,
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
    return M.NormalizeName(name)
end

-- found[key] = { name, class, source, online }. The first report of a name wins.
-- online: the source shows them playing right now, not just on a roster.
local function Report(found, name, token, source, online)
    name = PlainName(name)
    if not name then return end
    local key = KeyFor(name)
    if not found[key] then
        found[key] = { name = name, class = token, source = source, online = online }
    elseif online then
        found[key].online = true
    end
end

local function ScanUnit(found, unit, source)
    if UnitExists(unit) and UnitIsPlayer(unit) then
        local _, token = UnitClass(unit)
        Report(found, M.UnitFullName(unit), token, source, true)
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
            local name, _, _, _, _, _, _, _, online, _, token = GetGuildRosterInfo(i)
            Report(found, name, token, "Guildmate", online and true or false)
        end
    end
    -- The roster above can skip offline members; the guild club list includes them.
    if C_Club and C_Club.GetGuildClubId and C_Club.GetClubMembers and C_Club.GetMemberInfo then
        local clubId = C_Club.GetGuildClubId()
        for _, memberId in ipairs(clubId and C_Club.GetClubMembers(clubId) or {}) do
            local info = C_Club.GetMemberInfo(clubId, memberId)
            if info then Report(found, info.name, TokenFromClassID(info.classID), "Guildmate", false) end
        end
    end
end

local function ScanFriends(found)
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        for i = 1, C_FriendList.GetNumFriends() do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info then Report(found, info.name, TokenFromLocalized(info.className), "Friend", info.connected and true or false) end
        end
    end
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        for i = 1, BNGetNumFriends() do
            local account = C_BattleNet.GetFriendAccountInfo(i)
            local game = account and account.gameAccountInfo
            -- Only a character in this game: the same name in another version of WoW is someone else.
            local here = game and (not (game.wowProjectID and WOW_PROJECT_ID) or game.wowProjectID == WOW_PROJECT_ID)
            if here and game.isOnline and game.characterName then
                Report(found, game.characterName, TokenFromLocalized(game.className), "Battle.net friend", true)
            end
        end
    end
end

-- The /who results, from Penpals' own check or one you typed.
local function ScanWho(found)
    if not (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo) then return end
    for i = 1, C_FriendList.GetNumWhoResults() do
        local info = C_FriendList.GetWhoInfo(i)
        if info then Report(found, info.fullName, info.filename, "Who", true) end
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

-- Pen pals checked this session (so roster scans can stop), and ones seen online this session
-- (so seenAt isn't rewritten nonstop). Keyed by name.
local checkedThisSession, seenThisSession = {}, {}

-- Records proof that a pen pal exists. Returns true when something the lists show changed.
-- The game's class and spelling win, since they're definitive for that exact name.
-- how.typed: the name came from you (a mail's recipient), so its spelling isn't the game's.
-- how.online: they're playing right now, so it counts as "last seen".
local function Saw(name, token, how)
    how = how or {}
    name = PlainName(name)
    local info, oldKey = Lookup(name)
    if not info then return false end
    local key, changed = KeyFor(name), false
    if not info.verified then info.verified = time() changed = true end
    if info.notFound then info.notFound = nil changed = true end
    if token and info.class ~= token then info.class = token changed = true end
    if not how.typed and info.name ~= name then info.name = name changed = true end
    checkedThisSession[key] = true
    if how.online and not seenThisSession[key] then
        seenThisSession[key] = true
        info.seenAt = time()
    end
    Place(info, oldKey)
    return changed
end

function M.Saw(name, token, how)
    if M.db and Saw(name, token, how) then Changed() end
end

-- True when every pen pal listed here is verified and checked this session, so roster scans can wait.
local function Settled()
    for _, info in pairs(M.db.contacts) do
        if Shows(info) and not (info.verified and not info.notFound and checkedThisSession[KeyFor(info.name)]) then
            return false
        end
    end
    return true
end

local function Apply(found)
    local changed = false
    for _, hit in pairs(found) do
        if Saw(hit.name, hit.class, { online = hit.online }) then changed = true end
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
    if hit then M.Saw(hit.name, hit.class, { online = hit.online }) end
end

-- Asks /who whether a pen pal is online right now. The answer usually comes in under a second; one
-- that doesn't come within a few seconds isn't ours to report.
-- onAnswer(answer): "online", "offline", or "none" when no answer came. It returns true when it showed
-- the answer; otherwise the answer goes to chat.
local WHO_WAIT = 5
local whoPending -- { name, at, onAnswer }
function M.LookOnline(name, onAnswer)
    if not (C_FriendList and C_FriendList.SendWho) then return end
    local pending = { name = name, at = GetTime(), onAnswer = onAnswer }
    whoPending = pending
    C_FriendList.SendWho('n-"' .. name .. '"')
    if onAnswer and C_Timer then
        C_Timer.After(WHO_WAIT, function()
            if whoPending ~= pending then return end
            whoPending = nil
            onAnswer("none")
        end)
    end
end

local function WhoReturned()
    if not M.db then return end
    local found = {}
    ScanWho(found)
    Apply(found)
    local pending = whoPending
    whoPending = nil
    if not pending or GetTime() - pending.at > WHO_WAIT then return end
    local name = pending.name
    local online = found[KeyFor(name)] ~= nil
    if pending.onAnswer and pending.onAnswer(online and "online" or "offline") then return end
    if online then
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
    if lastSent then M.Saw(lastSent.name, nil, { typed = true }) end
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
    -- Every pen pal goes under the key it should have now: names typed with a hyphen
    -- ("First-Surname") get a space like the game's, and keys follow the scopes loaded this time,
    -- so leaving a scope out (Ruleset.lua) doesn't strand what it stored.
    local rekeyed = {}
    for key, info in pairs(PenpalsDB.contacts) do
        local name = type(info) == "table" and M.NormalizeName(info.name)
        if name then
            info.name = name
            local newKey = StoreKey(name, info)
            if not rekeyed[newKey] or newKey == key then rekeyed[newKey] = info end
        end
    end
    PenpalsDB.contacts = rekeyed
    M.db = PenpalsDB
end

local function AddCurrentCharacter()
    local name = M.UnitFullName("player")
    local _, token = UnitClass("player")
    if not (name and token) then return end
    if M.db.autoAddSelf and not M.GetContact(name) then M.SetContact(name, token) end
    -- Logging in on a character is proof it exists, whether it was added by hand or just now.
    M.Saw(name, token, { online = true })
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
    M.Saw(sender, token, { online = true })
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
        -- Before a mailbox opens, so the controller's cursor finds the arrow with the rest of the window.
        if ns.SetupMailButton then ns.SetupMailButton() end
        M.CheckSightings(nil, true)
    elseif not M.db then
        return
    elseif event == "MAIL_SHOW" then
        if ns.SetupMailButton then ns.SetupMailButton() end
        if ns.SetupMailAutocomplete then ns.SetupMailAutocomplete() end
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
