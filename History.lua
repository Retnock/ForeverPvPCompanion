-- The numbers behind the page "History": what happened on any choice of days.
--
-- A day begins with the daily reset, a week with the weekly one, so every choice is a list of days. A day has a number:
-- 0 is the first day of the current week, 6 its last one, -1 the day before. The numbers move on with the weeks, so a
-- choice is kept as times (ns.GetHistoryTime, ns.GetHistoryDay).
local _, ns = ...
local L = ns.L

local DAY = 24 * 60 * 60
local WEEK_DAYS = 7

-- What can be switched on, several at once; only that is counted. bg: a battleground.
ns.HISTORY_SOURCES = {}
for _, bg in ipairs(ns.BATTLEGROUNDS) do
    table.insert(ns.HISTORY_SOURCES, { key = bg.key, label = bg.key:upper(), name = bg.name, bg = bg })
end
table.insert(ns.HISTORY_SOURCES, { key = "duels", label = "Duels", note = "Your duels with other players." })
table.insert(ns.HISTORY_SOURCES, { key = "world", label = "Open world",
    note = "Kills and deaths by players outside battlegrounds." })
table.insert(ns.HISTORY_SOURCES, { key = "other", label = "Other",
    note = "Honor and rank points from anything else, for example from quests for marks." })
ns.Localize(ns.HISTORY_SOURCES)

-- Days -----------------------------------------------------------------------------------------

local function GetAnchor()
    return C_DateAndTime.GetWeeklyResetStartTime()
end

-- The number of the day that begins at this time. Rounded, because a change of the clocks moves a reset by an hour.
function ns.GetHistoryDay(stamp)
    return math.floor((stamp - GetAnchor()) / DAY + 0.5)
end

local function GetDay(stamp)
    return math.floor((stamp - GetAnchor()) / DAY)
end

-- The day a moment belongs to.
ns.GetHistoryDayOf = GetDay

function ns.GetHistoryTime(day)
    return GetAnchor() + day * DAY
end

local days, builtAt, builtFor -- { [day] = { hours, matches, duels } }

-- Everything recorded, sorted into its days. Built once per second at most.
local function GetDays()
    if builtAt == GetTime() and builtFor == ns.GetShownCharacter() then
        return days
    end
    days, builtAt, builtFor = {}, GetTime(), ns.GetShownCharacter()
    local data = ns.GetShownData()
    local function Add(stamp, list, entry)
        local day = GetDay(stamp)
        days[day] = days[day] or { hours = {}, matches = {}, duels = {} }
        table.insert(days[day][list], entry)
    end
    for hour, changes in pairs(data.hours) do
        Add(hour, "hours", changes)
    end
    for _, match in ipairs(data.matches) do
        Add(match.start, "matches", match)
    end
    for _, duel in ipairs(data.duels) do
        Add(duel.finish, "duels", duel)
    end
    return days
end

-- For tests and after a change of the records.
function ns.ResetHistory() builtAt = nil end

-- All seasons since the installation, newest first: { first, last = days, label, start = its first day, also from
-- before the installation }.
function ns.GetHistorySeasons()
    local oldest = GetDay(ns.GetShownData().firstSeen)
    local season, last = GetCurrentArenaSeason(), GetDay(time())
    local start = ns.GetHistoryDay(ns.GetRangeStart("season"))
    local list = {}
    while start do
        list[#list + 1] = { first = math.max(start, oldest), last = last, start = start,
            label = L["Season "] .. season }
        season, last = season - 1, start - 1
        local earlier = ns.GetShownData().seasons[season]
        start = earlier and earlier.start and last >= oldest and ns.GetHistoryDay(earlier.start)
    end
    return list
end

function ns.GetHistoryRow(first, last)
    local list = {}
    for day = first, last do
        list[#list + 1] = day
    end
    return list
end

-- What a sorted list of days is: "day", "week" (a whole one, or the current one until today) or "days".
function ns.GetHistoryKind(list)
    local first, last = list[1], list[#list]
    if #list == 1 then
        return "day"
    elseif first % WEEK_DAYS == 0 and last - first == #list - 1
        and (#list == WEEK_DAYS or first == 0 and last == GetDay(time())) then
        return "week"
    end
    return "days"
end

-- "16 - 22 Dec"
function ns.FormatDates(from, to)
    local first, last = ns.FormatDate("%d %b", from), ns.FormatDate("%d %b", to)
    if first == last then
        return first
    end
    return (date("%b", from) == date("%b", to) and ns.FormatDate("%d", from) or first) .. " - " .. last
end

-- "21 Dec", "This week", "16 - 22 Dec", "6 Mondays", "5 days"
function ns.FormatHistoryDays(list)
    local first, last = list[1], list[#list]
    if not first then
        return L["Nothing recorded"]
    elseif first == 0 and #list > 1 and ns.GetHistoryKind(list) == "week" then
        return L["This week"]
    elseif last - first == #list - 1 then
        return ns.FormatDates(ns.GetHistoryTime(first), ns.GetHistoryTime(last))
    end
    for _, day in ipairs(list) do
        if day % WEEK_DAYS ~= first % WEEK_DAYS then
            return #list .. L[" days"]
        end
    end
    return L["%d %ss"]:format(#list, ns.FormatDate("%A", ns.GetHistoryTime(first)))
end

-- Sums -----------------------------------------------------------------------------------------

local function CountGames(sum, day, bg)
    local count = 0
    for _, match in ipairs(day.matches) do
        if ns.GetBattlegroundByName(match.name) == bg then
            count = count + 1
            local gains, score = match.gains, match.score
            local seconds, queue = match.finish - match.start, ns.GetFreeQueue(match)
            sum.games, sum.played = sum.games + 1, sum.played + 1
            sum.won = sum.won + (match.result == "win" and 1 or 0)
            sum.seconds = sum.seconds + seconds
            if queue then
                sum.queue, sum.queued = sum.queue + queue, sum.queued + 1
                sum.ratedHonor = sum.ratedHonor + (gains.honor or 0)
                sum.ratedSeconds = sum.ratedSeconds + seconds + queue
            end
            sum.honor = sum.honor + math.max(0, gains.honor or 0)
            sum.rank = sum.rank + math.max(0, gains.rank or 0)
            sum.marks = sum.marks + math.max(0, gains["mark:" .. bg.key] or 0)
            sum.rep = sum.rep + math.max(0, gains["rep:" .. bg.key] or 0)
            if score then
                sum.scored = sum.scored + 1
                sum.kb = sum.kb + (score.killingBlows or 0)
                sum.hk = sum.hk + (score.honorableKills or 0)
                sum.deaths = sum.deaths + (score.deaths or 0)
                sum.damage = sum.damage + (score.damageDone or 0)
                sum.healing = sum.healing + (score.healingDone or 0)
            end
            sum.matches[#sum.matches + 1] = match
        end
    end
    return count
end

local function CountDuels(sum, day)
    for _, duel in ipairs(day.duels) do
        local class = duel.class or "?"
        local part = sum.classes[class] or { played = 0, won = 0, seconds = 0, timed = 0 }
        local won = duel.result == "win" and 1 or 0
        sum.classes[class] = part
        part.played, part.won = part.played + 1, part.won + won
        sum.played, sum.won = sum.played + 1, sum.won + won
        if duel.seconds then
            part.seconds, part.timed = part.seconds + duel.seconds, part.timed + 1
            sum.seconds = sum.seconds + duel.seconds
        end
        sum.opponents[duel.opponent] = (sum.opponents[duel.opponent] or 0) + 1
        sum.duels[#sum.duels + 1] = duel
    end
    return #day.duels
end

local function CountWorld(sum, day)
    local fights = 0
    for _, changes in ipairs(day.hours) do
        for key, change in pairs(changes) do
            local field = key:match("^world:(%a+)$")
            local map, kind = key:match("^zone:(%d+):(%a+)$")
            if field == "honor" then
                sum.honor = sum.honor + change[1]
            elseif field then
                sum.world[field] = sum.world[field] + change[1]
                sum.hk = sum.hk + (field == "hk" and change[1] or 0)
                fights = fights + change[1]
            elseif map then
                local zone = sum.zones[tonumber(map)] or { hk = 0, death = 0 }
                sum.zones[tonumber(map)] = zone
                zone[kind] = (zone[kind] or 0) + change[1]
            end
        end
    end
    return fights
end

-- What the hours have more than battlegrounds and open world. The game in progress is no part of it: it counts once it
-- is over. Marks come from battlegrounds only.
local function CountOther(sum, day, number)
    local rest = { honor = 0, rank = 0 }
    local pending = ns.GetShownData().pending
    for key in pairs(rest) do
        for _, changes in ipairs(day.hours) do
            rest[key] = rest[key] + (changes[key] and changes[key][1] or 0)
                - (key == "honor" and changes["world:honor"] and changes["world:honor"][1] or 0)
        end
        for _, match in ipairs(day.matches) do
            rest[key] = rest[key] - math.max(0, match.gains[key] or 0)
        end
        if pending and GetDay(pending.start) == number then
            rest[key] = rest[key] - math.max(0, ns.GetMatchGain(key) or 0)
        end
        rest[key] = math.max(0, rest[key])
        sum[key] = sum[key] + rest[key]
    end
    return rest.honor + rest.rank > 0 and 1 or 0
end

local COUNTERS = { duels = CountDuels, world = CountWorld, other = CountOther }

-- Everything the switched-on sources brought on these days. lit: { [key of a source] = true }.
--   played, won, seconds     battlegrounds and duels
--   games, queue, queued, scored, kb, deaths, damage, healing, rep  battlegrounds
--   honor, rank, marks       gained
--   hk                       honorable kills of battlegrounds and open world
--   ratedHonor, ratedSeconds honor and time, queues included, of the games with a known queue
--   world = { hk, kb, death }, zones = { [map] = { hk, death } }
--   classes = { [class] = { played, won, seconds, timed } }, opponents = { [name] = duels }
--   matches, duels           lists of the records
--   days                     on which there was something
function ns.GetHistorySum(lit, list)
    local all = GetDays()
    local sum = {
        played = 0, won = 0, seconds = 0, games = 0, queue = 0, queued = 0, scored = 0,
        kb = 0, hk = 0, deaths = 0, damage = 0, healing = 0, honor = 0, rank = 0, marks = 0, rep = 0,
        ratedHonor = 0, ratedSeconds = 0, world = { hk = 0, kb = 0, death = 0 }, days = 0,
        zones = {}, classes = {}, opponents = {}, matches = {}, duels = {},
    }
    for _, number in ipairs(list) do
        local day, events = all[number], 0
        for _, source in ipairs(day and ns.HISTORY_SOURCES or {}) do
            if lit[source.key] then
                events = events + (COUNTERS[source.key] or CountGames)(sum, day, source.bg or number)
            end
        end
        sum.days = sum.days + (events > 0 and 1 or 0)
    end
    table.sort(sum.matches, function(a, b) return a.start < b.start end)
    return sum
end

-- The values above the calendar. sources: those that have the value; without any of them it is grey.
-- Get(sum) also decides how bright a day is and which one is the best.
local function Has(...)
    local result = {}
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        result[bg.key] = true
    end
    for _, key in ipairs({ ... }) do
        result[key] = true
    end
    return result
end

ns.HISTORY_VALUES = {
    { key = "honor", label = "Honor", sources = Has("world", "other"), Get = function(sum) return sum.honor end },
    { key = "rank", label = "Rank points", sources = Has("other"), Get = function(sum) return sum.rank end },
    { key = "record", label = "W/L", sources = Has("duels"), Get = function(sum) return sum.played end,
        Format = function(_, sum) return ("%d / %d"):format(sum.won, sum.played - sum.won) end },
    { key = "time", label = "Time", sources = Has("duels"), Get = function(sum) return sum.seconds end,
        Format = function(seconds)
            return seconds < 3600 and ns.FormatDuration(math.max(60, seconds)) or ns.FormatHours(seconds)
        end },
    { key = "kills", label = "Kills", sources = Has("world"), Get = function(sum) return sum.hk end },
}
ns.Localize(ns.HISTORY_VALUES)

function ns.HasHistorySource(sources, lit)
    for key in pairs(sources) do
        if lit[key] then
            return true
        end
    end
    return false
end

-- The value to show: the wanted one, or the first one the switched-on sources have.
function ns.GetHistoryValue(wanted, lit)
    local first
    for _, value in ipairs(ns.HISTORY_VALUES) do
        if ns.HasHistorySource(value.sources, lit) then
            if value.key == wanted then
                return value
            end
            first = first or value
        end
    end
    return first
end

-- What to compare with -------------------------------------------------------------------------

ns.HISTORY_COMPARISONS = {
    { key = "average", label = "Average" },
    { key = "before", label = { day = "Day before", week = "Week before" } },
    { key = "weekday", label = { day = "Same day last week" } },
    { key = "best", label = { day = "Best day", week = "Best week" } },
    { key = "season", label = "Season before" },
}
ns.Localize(ns.HISTORY_COMPARISONS)

-- The day or week with the most of the value above the calendar. It may be the chosen one itself: then the player
-- sees that it is the best.
local function FindBest(list, season, lit, value)
    local isWeek = ns.GetHistoryKind(list) == "week"
    local best, highest = {}, 0
    for first = isWeek and math.floor(season.first / WEEK_DAYS) * WEEK_DAYS or season.first, season.last,
        isWeek and WEEK_DAYS or 1 do
        local found = isWeek and ns.GetHistoryRow(first, math.min(first + WEEK_DAYS - 1, season.last)) or { first }
        local amount = value.Get(ns.GetHistorySum(lit, found))
        if amount > highest then
            best, highest = found, amount
        end
    end
    return best
end

-- The choices that fit the chosen days: { key, label }.
function ns.GetHistoryComparisons(list, seasonIndex)
    local kind, result = ns.GetHistoryKind(list), {}
    for _, entry in ipairs(ns.HISTORY_COMPARISONS) do
        local label = entry.label
        if type(label) == "table" then
            label = label[kind]
        end
        if label and (entry.key ~= "season" or ns.GetHistorySeasons()[seasonIndex + 1]) then
            result[#result + 1] = { key = entry.key, label = label }
        end
    end
    return result
end

-- Returns the days to compare with, their name and whether they are an average. An unfit choice gives the average.
function ns.GetHistoryComparison(key, list, seasonIndex, lit, value)
    local seasons, label = ns.GetHistorySeasons(), nil
    local season = seasons[seasonIndex]
    for _, choice in ipairs(ns.GetHistoryComparisons(list, seasonIndex)) do
        label = choice.key == key and choice.label or label
    end
    if label and key == "season" then
        local before = seasons[seasonIndex + 1]
        return ns.GetHistoryRow(before.first, before.last), before.label, false
    elseif label and key ~= "average" then
        local found
        if key == "best" then
            found = FindBest(list, season, lit, value)
        else
            local distance = (key == "weekday" or #list > 1) and WEEK_DAYS or 1
            local first = list[1] - distance
            found = ns.GetHistoryRow(first, #list > 1 and first + WEEK_DAYS - 1 or first)
        end
        return found, #found > 0 and ns.FormatHistoryDays(found) or label, false
    end
    local isChosen, rest = {}, {}
    for _, day in ipairs(list) do
        isChosen[day] = true
    end
    for day = season.first, season.last do
        if not isChosen[day] then
            rest[#rest + 1] = day
        end
    end
    return rest, L["Average"], true
end

-- Records --------------------------------------------------------------------------------------

-- The longest rows of wins and of losses in a list of games or duels: { count, first, last }, and the current one.
function ns.GetStreaks(list)
    local longest, current = { win = { count = 0 }, loss = { count = 0 } }, { count = 0 }
    for _, entry in ipairs(list) do
        if entry.result == "win" or entry.result == "loss" then
            if current.result ~= entry.result then
                current = { result = entry.result, count = 0, first = entry }
            end
            current.count, current.last = current.count + 1, entry
            if current.count > longest[entry.result].count then
                longest[entry.result] = current
            end
        end
    end
    return longest.win, longest.loss, current
end
