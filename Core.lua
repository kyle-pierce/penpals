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

-- Sorted array of { name = "First Surname", class = "TOKEN" }.
function M.GetContacts(excludeCurrent)
    local me = excludeCurrent and M.UnitFullName("player")
    local meKey = me and KeyFor(me)
    local list = {}
    for key, info in pairs(M.db.contacts) do
        if key ~= meKey then
            list[#list + 1] = { name = info.name, class = info.class }
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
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

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("MAIL_SHOW")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitDB()
    elseif event == "PLAYER_LOGIN" then
        AddCurrentCharacter()
    elseif event == "MAIL_SHOW" then
        if ns.SetupMailButton then ns.SetupMailButton() end
    end
end)

SLASH_PENPALS1 = "/penpals"
SLASH_PENPALS2 = "/pals"
SlashCmdList.PENPALS = function()
    M.OpenOptions()
end
