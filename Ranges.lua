-- Time ranges and the totals over them. Mini view and dashboard share these.
local _, ns = ...
local L = ns.L

local DAY = 24 * 60 * 60
local WEEK = 7 * DAY

-- All of them follow the resets of the game: weeks begin with the weekly one, days with the daily one.
-- Both are at the same hour, so the days of a week add up to the week.
ns.RANGES = {
    { key = "day", label = "Day" },
    { key = "week", label = "Week" },
    { key = "season", label = "Season" },
}
ns.Localize(ns.RANGES)

-- Ranges of earlier versions and what replaces them.
local OLD_RANGES = { session = "day", days7 = "week", weeks4 = "season", weeks12 = "season" }

function ns.GetValidRange(rangeKey)
    return OLD_RANGES[rangeKey] or rangeKey or "week"
end

-- The choices of the windows that can follow another one. The dashboard is the starting point.
ns.FOLLOW_DASHBOARD = { key = "dashboard", label = "Same as dashboard" }
ns.Localize(ns.FOLLOW_DASHBOARD)
ns.FOLLOW_MINI = { key = "mini", label = "Same as mini view" }
ns.Localize(ns.FOLLOW_MINI)
ns.MINI_RANGES = { ns.FOLLOW_DASHBOARD, unpack(ns.RANGES) }
ns.SUMMARY_RANGES = { ns.FOLLOW_DASHBOARD, ns.FOLLOW_MINI, unpack(ns.RANGES) }

-- The range behind a choice.
function ns.ResolveRange(choice)
    if choice == "mini" then
        choice = ns.db.mini.range
    end
    if choice == "dashboard" then
        choice = ns.db.dashboard.range
    end
    return choice
end

function ns.GetNextRange(rangeKey)
    for index, range in ipairs(ns.RANGES) do
        if range.key == rangeKey then
            return ns.RANGES[index % #ns.RANGES + 1].key
        end
    end
end

function ns.GetRangeLabel(rangeKey)
    for _, range in ipairs(ns.RANGES) do
        if range.key == rangeKey then
            return range.label
        end
    end
end

-- What a range means, for tooltips and menus. The day and hour of the reset depend on the region.
function ns.GetRangeNote(rangeKey)
    local reset = C_DateAndTime.GetWeeklyResetStartTime()
    local weekday, hour = ns.FormatDate("%A", reset), date("%H:%M", reset)
    if rangeKey == "day" then
        return L["Since the daily reset at %s."]:format(date("%H:%M", ns.GetRangeStart("day")))
    elseif rangeKey == "week" then
        return L["Since the weekly reset: from %s %s to %s."]:format(weekday, hour, weekday)
    end
    return L["The current PvP season, since %s."]:format(ns.FormatDate("%d %b %Y", ns.GetRangeStart("season")))
end

-- The game counts the PvP weeks of the season. Returns nil if it does not tell.
local function GetSeasonStart(weekStart)
    local info = C_MajorFactions.GetMajorFactionProgressionInfo(ns.PVP_RANK_FACTION_ID)
    local week = info and info.weekNumber
    if week and not ns.IsSecret(week) and week >= 1 then
        return weekStart - (week - 1) * WEEK
    end
end

function ns.GetRangeStart(rangeKey)
    local weekStart = C_DateAndTime.GetWeeklyResetStartTime()
    if rangeKey == "day" then
        local untilReset = C_DateAndTime.GetSecondsUntilDailyReset()
        if untilReset and untilReset > 0 and untilReset <= DAY then
            -- Both clocks count whole seconds, so round to the minute.
            return math.floor((time() + untilReset - DAY) / 60 + 0.5) * 60
        end
        return weekStart + math.floor((time() - weekStart) / DAY) * DAY
    elseif rangeKey == "week" then
        return weekStart
    end
    local seasonStart = GetSeasonStart(weekStart)
    if seasonStart then
        return seasonStart
    end
    -- Round down, because changes are stored by the hour.
    local season = ns.char.seasons[GetCurrentArenaSeason()]
    return season and season.firstSeen - season.firstSeen % 3600 or 0
end

-- True if the range began before the addon was installed, so recorded values are incomplete.
function ns.IsRangePartial(rangeKey)
    return ns.GetRangeStart(rangeKey) < ns.char.firstSeen
end

-- The star is only shown where a range is chosen, together with this explanation.
function ns.GetRangeStar(rangeKey)
    return ns.IsRangePartial(rangeKey) and "*" or ""
end

function ns.GetStarNote()
    return L["* incomplete, recorded since "] .. ns.FormatDate("%d %b %Y", ns.char.firstSeen)
end

function ns.GetBattlegroundByName(name)
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        if bg.name == name then
            return bg
        end
    end
end

function ns.IsInRange(match, rangeKey)
    if rangeKey == "season" then
        return match.season == GetCurrentArenaSeason()
    end
    return match.start >= ns.GetRangeStart(rangeKey)
end

-- Several functions below take data as their last argument: whose records to count, those of the character that is
-- played (ns.char) by default. The pages that can show others pass ns.GetShownData().

-- Recorded games in the range, newest first. Without bg those of all battlegrounds.
function ns.GetMatches(rangeKey, bg, data)
    data = data or ns.char
    local result = {}
    for index = #data.matches, 1, -1 do
        local match = data.matches[index]
        if (not bg or match.name == bg.name) and ns.IsInRange(match, rangeKey) then
            result[#result + 1] = match
        end
    end
    return result
end

-- Returns games played, games won and how many of the games were recorded in detail.
-- Without bg the result covers all battlegrounds. The season uses the in-game statistics,
-- so it includes games from before the addon was installed.
function ns.GetRecord(rangeKey, bg, data)
    data = data or ns.char
    local played, won = 0, 0
    for _, match in ipairs(data.matches) do
        if (not bg or match.name == bg.name) and ns.IsInRange(match, rangeKey) then
            played = played + 1
            if match.result == "win" then
                won = won + 1
            end
        end
    end
    local recorded = played

    local season = rangeKey == "season" and data.seasons[GetCurrentArenaSeason()]
    if season then
        local playedID = bg and bg.played or ns.STAT_PLAYED
        local wonID = bg and bg.won or ns.STAT_WON
        local seasonPlayed = (data.stats[playedID] or 0) - (season.baseline[playedID] or 0)
        -- The statistics may lag behind the last game, so never show less than what was recorded.
        if seasonPlayed >= played then
            played = seasonPlayed
            won = (data.stats[wonID] or 0) - (season.baseline[wonID] or 0)
        end
    end
    return played, won, recorded
end

-- Killing blows, honorable kills and deaths in one battleground, all games together. The season uses the statistics of
-- the game, as ns.GetRecord does.
function ns.GetKillTotals(rangeKey, bg, data)
    data = data or ns.char
    local season = rangeKey == "season" and data.seasons[GetCurrentArenaSeason()]
    local matches, totals = ns.GetMatches(rangeKey, bg, data), {}
    for index, field in ipairs({ "killingBlows", "honorableKills", "deaths" }) do
        local sum = 0
        for _, match in ipairs(matches) do
            sum = sum + (match.score and match.score[field] or 0)
        end
        local id = bg[field]
        totals[index] = season and math.max(sum, (data.stats[id] or 0) - (season.baseline[id] or 0)) or sum
    end
    return unpack(totals)
end

-- Seconds the player spent in one battleground, or in all of them, counting recorded games only.
function ns.GetBattlegroundTime(rangeKey, bg)
    local seconds = 0
    for _, match in ipairs(ns.char.matches) do
        if (not bg or match.name == bg.name) and ns.IsInRange(match, rangeKey) then
            seconds = seconds + match.finish - match.start
        end
    end
    local pending = ns.char.pending
    if pending and (not bg or pending.name == bg.name) and ns.IsInRange(pending, rangeKey) then
        seconds = seconds + (pending.finish or time()) - pending.start
    end
    return seconds
end

-- Returns { [key] = { gained, spent } } for everything recorded in the range.
function ns.GetRangeTotals(rangeKey, data)
    data = data or ns.char
    local start = ns.GetRangeStart(rangeKey)
    local totals = {}
    for hour, changes in pairs(data.hours) do
        if hour >= start then
            for key, change in pairs(changes) do
                local total = totals[key]
                if not total then
                    total = { 0, 0 }
                    totals[key] = total
                end
                total[1] = total[1] + change[1]
                total[2] = total[2] + change[2]
            end
        end
    end
    return totals
end

local function PerHour(amount, seconds)
    if seconds < 60 then
        return nil -- too little time to tell
    end
    return amount * 3600 / seconds
end

-- Honor per hour in the range.
-- basis "pvp": honor from battlegrounds over time spent in them and in their queues.
-- basis "all": all honor over all time played.
function ns.GetHonorPerHour(rangeKey, basis)
    local totals = ns.GetRangeTotals(rangeKey)
    local function Gained(key)
        return totals[key] and totals[key][1] or 0
    end
    if basis == "all" then
        return PerHour(Gained("honor"), Gained("time:total"))
    end

    local honor = 0
    for _, match in ipairs(ns.char.matches) do
        if ns.IsInRange(match, rangeKey) then
            honor = honor + (match.gains.honor or 0)
        end
    end
    local pending = ns.char.pending
    if pending and ns.IsInRange(pending, rangeKey) then
        honor = honor + (ns.GetMatchGain("honor") or 0)
    end
    return PerHour(honor, Gained("time:bg") + Gained("time:queue"))
end

-- index: position in the matches of one character, which are in order of time.
local function ReadFreeQueue(matches, index)
    local match = matches[index]
    if not match.queued then
        return nil
    end
    local queueStart, free = match.start - match.queued, match.queued
    for earlier = index - 1, 1, -1 do
        local other = matches[earlier]
        if other.finish <= queueStart then
            break
        end
        free = free - math.max(0, math.min(other.finish, match.start) - math.max(other.start, queueStart))
    end
    return math.max(0, free)
end

local freeQueues = setmetatable({}, { __mode = "k" }) -- by match; a finished game does not change any more

-- Seconds queued for a game that the player did not spend in other battlegrounds, or nil if unknown. The clock
-- of the game (match.queued) keeps running in there.
function ns.GetFreeQueue(match)
    if match.isExample then -- see Help.lua
        return match.queued
    end
    if freeQueues[match] == nil then
        for _, char in pairs(ns.db.characters) do
            for index, other in ipairs(char.matches) do
                if freeQueues[other] == nil then
                    freeQueues[other] = ReadFreeQueue(char.matches, index) or false
                end
            end
        end
    end
    return freeQueues[match] or nil
end

-- Honor per hour of one battleground, or of all: honor of its games over the time in them and in their queues.
-- Games with an unknown queue time are left out. onlyMatch: just this game.
function ns.GetGamesHonorPerHour(rangeKey, bg, onlyMatch, data)
    data = data or ns.char
    local honor, seconds = 0, 0
    for _, match in ipairs(data.matches) do
        if (not bg or match.name == bg.name) and (not onlyMatch or match == onlyMatch)
            and ns.IsInRange(match, rangeKey) then
            local queue = ns.GetFreeQueue(match)
            if queue then
                honor = honor + (match.gains.honor or 0)
                seconds = seconds + match.finish - match.start + queue
            end
        end
    end
    return PerHour(honor, seconds)
end

-- Splits a range into the steps of a chart: a day into hours, a week into days, the season into
-- weeks. Returns a list of { start, finish } and the unit.
function ns.GetSteps(rangeKey)
    local start = ns.GetRangeStart(rangeKey)
    local size, count, unit = DAY, 7, "day"
    if rangeKey == "day" then
        size, count, unit = 3600, 24, "hour"
    elseif rangeKey == "season" then
        local weekStart = C_DateAndTime.GetWeeklyResetStartTime()
        local weeks = math.ceil((weekStart - start) / WEEK) + 1
        size, unit = WEEK, "week"
        count = math.max(4, math.min(26, weeks)) -- more do not fit, fewer look lost
        start = weekStart - (count - 1) * WEEK
    end
    local steps = {}
    for index = 1, count do
        steps[index] = { start = start + (index - 1) * size, finish = start + index * size }
    end
    return steps, unit
end

-- Adds to each step what was gained and spent in it ("gained", "spent"), the value at its start ("before") and at
-- its end ("value", nil before the first record and in the future).
function ns.AddStepValues(steps, key)
    local hours = {}
    for hour, changes in pairs(ns.char.hours) do
        if changes[key] then
            hours[#hours + 1] = hour
        end
    end
    table.sort(hours)
    local value = ns.char.last[key]
    if hours[1] then
        local first = ns.char.hours[hours[1]][key]
        value = first[3] - first[1] + first[2]
    end
    local index = 1
    for _, step in ipairs(steps) do
        while hours[index] and hours[index] < step.start do -- only before the first step
            value = ns.char.hours[hours[index]][key][3]
            index = index + 1
        end
        step.gained, step.spent = 0, 0
        step.before = value
        while hours[index] and hours[index] < step.finish do
            local change = ns.char.hours[hours[index]][key]
            step.gained = step.gained + change[1]
            step.spent = step.spent + change[2]
            value = change[3]
            index = index + 1
        end
        if step.finish > ns.char.firstSeen and step.start <= time() then
            step.value = value
        end
    end
end

-- Games it takes on average to gain an amount, or nil before anything was gained. name: count only
-- this battleground.
function ns.GetGamesNeeded(key, missing, name)
    local games, gained = 0, 0
    for _, match in ipairs(ns.char.matches) do
        if match.result ~= "left" and (not name or match.name == name) then
            games = games + 1
            gained = gained + math.max(0, match.gains[key] or 0)
        end
    end
    return gained > 0 and math.ceil(missing / (gained / games)) or nil
end
