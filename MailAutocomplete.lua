local _, ns = ...
local M = ns.M

-- Pen pals come first in the suggestions the game shows under the mailbox To: box as you type.
-- The game's own list (friends, guild, your other characters) follows, minus anyone already shown.
-- Only the To: box's source is wrapped, so whispers and other name boxes are left alone.

local box

local function Prefix(text)
    return (text:gsub("%-", " ")):lower()
end

-- Pen pals whose name starts with what's typed, in the order the To: menu lists them, with
-- bounced names last so a typo isn't the first thing offered. Always a prefix of the full name:
-- the game completes the rest of the top suggestion right in the box.
local function MatchingPenpals(text)
    local prefix = Prefix(text)
    local good, bounced = {}, {}
    for _, c in ipairs(M.GetContacts(true)) do
        if c.name:lower():sub(1, #prefix) == prefix then
            local list = c.state == "notfound" and bounced or good
            list[#list + 1] = c
        end
    end
    for _, c in ipairs(bounced) do good[#good + 1] = c end
    return good
end

-- The game asks for one more result than it shows, to know whether to say there are more.
-- gameSource(count) returns the game's own suggestions; it's asked for extra to make up for
-- pen pals it lists too.
function M.MailSuggestions(text, numResults, gameSource)
    local pals = MatchingPenpals(text)
    local gameResults = gameSource(numResults + #pals) or {}
    local results, listed = {}, {}
    local function add(entry)
        local key = M.NormalizeName(entry.name)
        key = key and key:lower()
        if not key or listed[key] or #results >= numResults then return end
        listed[key] = true
        results[#results + 1] = entry
    end

    local priorityByName = {}
    for _, entry in ipairs(gameResults) do
        local key = M.NormalizeName(entry.name)
        if key then priorityByName[key:lower()] = entry.priority end
    end

    local other = Enum and Enum.AutoCompletePriority and Enum.AutoCompletePriority.Other or 0
    for _, c in ipairs(pals) do
        add({
            name = c.name,
            -- Keeps the game's own label (friend, guild) for colorblind mode when it knows them too.
            priority = priorityByName[c.name:lower()] or other,
            penpal = { class = c.class, state = c.state },
        })
    end
    for _, entry in ipairs(gameResults) do add(entry) end
    return results
end

-- Pen pals in the dropdown look the way the To: menu shows them: class colored, muted until seen.
local function ColorPenpals(dropdown)
    if dropdown.parent ~= box then return end
    for i = 1, (AUTOCOMPLETE_MAX_BUTTONS or 0) do
        local button = _G["AutoCompleteButton" .. i]
        local pal = button and button:IsShown() and button:IsEnabled() and button.nameInfo and button.nameInfo.penpal
        if pal then button:SetText(M.FormatName(button.nameInfo.name, pal.class, pal.state)) end
    end
end

function ns.SetupMailAutocomplete()
    if box or not (SendMailNameEditBox and SendMailNameEditBox.autoCompleteSource) then return end
    box = SendMailNameEditBox

    local gameSource = box.autoCompleteSource
    box.autoCompleteSource = function(text, numResults, ...)
        local rest = { ... }
        return M.MailSuggestions(text, numResults, function(count)
            return gameSource(text, count, unpack(rest))
        end)
    end

    if AutoComplete_UpdateResults then hooksecurefunc("AutoComplete_UpdateResults", ColorPenpals) end
end
