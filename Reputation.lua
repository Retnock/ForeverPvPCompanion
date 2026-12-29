-- Reputation with the battleground factions.
local _, ns = ...
local L = ns.L

-- Bar colors by standing, from Hated to Exalted. Dark enough for white text on top.
local STANDING_COLORS = {
    { 0.6, 0.1, 0.1 }, { 0.6, 0.2, 0.1 }, { 0.65, 0.35, 0.1 }, { 0.6, 0.5, 0.05 },
    { 0.3, 0.55, 0.15 }, { 0.1, 0.5, 0.25 }, { 0.15, 0.4, 0.75 }, { 0.45, 0.2, 0.75 },
}

local EXALTED = 8
local LAST_POINT = 999 -- where Exalted ends and nothing more is gained

local function GetFaction(bg)
    local factionID = bg.repFaction[UnitFactionGroup("player")]
    local info = factionID and C_Reputation.GetFactionDataByID(factionID)
    return info and not ns.IsSecret(info.currentStanding) and info or nil
end

local function GetStanding(info)
    return ns.GetGameText("FACTION_STANDING_LABEL" .. info.reaction, function(key) return _G[key] end)
        or tostring(info.reaction)
end

-- Whether there is nothing left to gain: 999 of the 1.000 points of Exalted. Some quests need all of them.
local function IsComplete(info)
    return info.nextReactionThreshold <= info.currentReactionThreshold
        or info.reaction == EXALTED and info.currentStanding >= info.currentReactionThreshold + LAST_POINT
end

-- The name of a standing by its number, 1 for Hated to 8 for Exalted.
function ns.GetStandingName(reaction)
    return GetStanding({ reaction = reaction })
end

-- The number of the player's standing, or nil if the faction is unknown.
function ns.GetReaction(bg)
    local info = GetFaction(bg)
    return info and info.reaction
end

-- The points from Neutral on, negative below it, or nil if the faction is unknown.
function ns.GetReputationPoints(bg)
    local info = GetFaction(bg)
    return info and info.currentStanding
end

function ns.GetFactionName(bg)
    local info = GetFaction(bg)
    local id = bg.repFaction[UnitFactionGroup("player")]
    return ns.GetGameText("FACTION_" .. (id or ""), function() return info and info.name end) or L[bg.name]
end

-- Returns a bar with numbers for ns.CreateTable, the points of the whole bar and the name of the
-- standing, or nil if the faction is unknown. At the very end there are no numbers, only the name.
-- gained: optional, how much of the reputation is new.
function ns.GetReputationBar(bg, gained)
    local info = GetFaction(bg)
    if not info then
        return nil
    end
    local range = info.nextReactionThreshold - info.currentReactionThreshold
    local color = STANDING_COLORS[info.reaction] or STANDING_COLORS[4]
    if IsComplete(info) then
        return { fraction = 1, text = GetStanding(info), color = color }, 0, GetStanding(info)
    end
    local bar = ns.CreateBar(info.currentStanding - info.currentReactionThreshold, range, color, gained)
    return bar, range, GetStanding(info)
end

-- Returns the current and the next standing, each as { name, letter, color }. The next one is nil at Exalted.
function ns.GetStandings(bg)
    local info = GetFaction(bg)
    if not info then
        return nil
    end
    local function Describe(reaction)
        local name = GetStanding({ reaction = reaction })
        return {
            name = name,
            letter = name:match("^[%z\1-\127\194-\244][\128-\191]*") or "?", -- one letter in any language
            color = STANDING_COLORS[reaction] or STANDING_COLORS[4],
        }
    end
    return Describe(info.reaction), info.reaction < EXALTED and Describe(info.reaction + 1) or nil
end

-- Returns how many more games of this battleground and seconds the next standing takes, or nil before the
-- first game with reputation. At Exalted it is about its last point. The time includes the player's usual share of
-- queueing. Always returns what comes next as third value, unless everything is reached.
-- points: optional, until this many points instead of the next standing.
function ns.GetReputationForecast(bg, points)
    local info = GetFaction(bg)
    if not info or IsComplete(info) then
        return nil
    end
    local games, gained, seconds = 0, 0, 0
    for _, match in ipairs(ns.char.matches) do
        if match.name == bg.name and match.result ~= "left" then
            games = games + 1
            gained = gained + math.max(0, match.gains["rep:" .. bg.key] or 0)
            seconds = seconds + match.finish - match.start
        end
    end
    local standing, goal = ns.GetStandingName(info.reaction + 1), points or info.nextReactionThreshold
    if info.reaction == EXALTED then
        goal = info.currentReactionThreshold + LAST_POINT
        standing = ("%s %d"):format(ns.GetStandingName(EXALTED), LAST_POINT)
    end
    if gained == 0 then
        return nil, nil, standing
    end
    local needed = math.ceil((goal - info.currentStanding) / (gained / games))
    return needed, needed * seconds / games * (1 + ns.GetQueueShare()), standing
end
