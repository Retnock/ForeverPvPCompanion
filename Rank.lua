-- PvP rank: progress and forecast. Shared by the mini view, the tooltip and later the dashboard.
local _, ns = ...
local L = ns.L

-- Returns the game's rank data, or nil while it is unavailable.
function ns.GetRankInfo()
    local info = C_MajorFactions.GetMajorFactionProgressionInfo(ns.PVP_RANK_FACTION_ID)
    if not info or ns.IsSecret(info.renownLevel) or ns.IsSecret(info.renownReputationEarned) then
        return nil
    end
    return info
end

-- "R1 Private". The game keeps the titles in its texts, by rank and side; its own rank window
-- (PVPRankFrame.lua) reads them the same way.
function ns.GetRankName(rank)
    local first = Enum.PvPRanks and Enum.PvPRanks.Rank_1
    local title = rank <= 0 and ns.GetGameText("PVP_RANK_0_NAME", function() return PVP_RANK_0_NAME end) or nil
    if rank > 0 and first then
        local side = UnitFactionGroup("player") == "Alliance" and 1 or 0
        title = ns.GetGameText(("PVP_RANK_%d_%d"):format(first + rank - 1, side), function(key)
            return GetText(key, UnitSex("player"))
        end)
    end
    return title and title ~= "" and L["R%d %s"]:format(rank, title) or L["Rank "] .. rank
end

function ns.GetRankBar(info, gained)
    return ns.CreateBar(info.renownReputationEarned, info.renownLevelThreshold, ns.style.rank, gained)
end

-- All rank points of the season so far.
function ns.GetRankPoints(info)
    local before = info.renownLevel > 0
        and C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, info.renownLevel) or 0
    return before and before + info.renownReputationEarned
end

-- Seconds the player usually queues per second in a battleground.
function ns.GetQueueShare()
    local totals = ns.GetRangeTotals("season")
    local played = totals["time:bg"] and totals["time:bg"][1] or 0
    local queued = totals["time:queue"] and totals["time:queue"][1] or 0
    return played > 0 and queued / played or 0
end

-- Returns how many more games and seconds the next rank takes, or nil before the first game with points.
-- The player's own games decide which battlegrounds count and how often they are won; each game counts with the
-- points its result gives this week. The time includes the player's usual share of queueing.
-- rank: optional, a later rank than the next one.
function ns.GetRankForecast(info, rank)
    local games, points, seconds = 0, 0, 0
    for _, match in ipairs((ns.evaluatedExample or ns.char).matches) do
        local bg = ns.GetBattlegroundByName(match.name)
        if match.result ~= "left" and bg and not bg.hasNoRank then
            games = games + 1
            points = points + (ns.GetResultReward("rank", bg, match.result) or match.gains.rank or 0)
            seconds = seconds + match.finish - match.start
        end
    end
    if points == 0 then
        return nil
    end
    local missing = info.renownLevelThreshold - info.renownReputationEarned
    if rank then
        local total, earned = C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, rank),
            ns.GetRankPoints(info)
        if not total or not earned then
            return nil
        end
        missing = total - earned
    end
    local needed = math.ceil(missing / (points / games))
    return needed, needed * seconds / games * (1 + ns.GetQueueShare())
end

-- "~26 BGs, ~7h 20m", or nil while there is no forecast.
function ns.FormatRankForecast(info, rank)
    local games, seconds = ns.GetRankForecast(info, rank)
    return games and ns.FormatForecast(games, seconds)
end
