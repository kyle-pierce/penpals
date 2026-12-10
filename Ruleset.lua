local _, ns = ...
local M = ns.M

-- Keeps each ruleset's pen pals apart. Names are only unique within a ruleset, and mail and
-- groups don't cross rulesets, so a pen pal saved on one ruleset is hidden on the others.
-- Each pen pal is tagged with the ruleset it was added on; ones saved before tagging existed
-- show everywhere until Penpals first sees them, which tags them.
--
-- This file is the whole feature: leave it out of Penpals.toc and the list is shared again.

-- Forever has no realms, so the realm name is expected to name the ruleset. Without one,
-- nothing is tagged or hidden.
local function CurrentRuleset()
    local name = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
    if type(name) == "string" and name ~= "" then return name end
    return nil
end

M.AddScope({
    Tag = function(info)
        if not info.ruleset then info.ruleset = CurrentRuleset() end
    end,
    Shows = function(info)
        local current = CurrentRuleset()
        return not (info.ruleset and current) or info.ruleset == current
    end,
})
