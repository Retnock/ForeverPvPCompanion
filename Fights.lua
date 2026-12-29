-- The numbers behind the pages "Duels" and "Open world": both turn their records (see Encounters.lua) into the same
-- kind of entry, so that searching, grouping and adding up work alike.
--
-- An entry: { record, stamp, name (nil if unknown), class, level, zone, place, result, isWin (won or killed),
--   seconds, hasFled, honor, isBlow }
local _, ns = ...
local L = ns.L

local WEEK_DAYS = 7
ns.UNKNOWN = "Unknown"

local zones = {} -- names by map or area ID, as the game writes them

local function GetZone(record)
    if record.area then
        return C_Map.GetAreaInfo(record.area) or ns.UNKNOWN
    elseif record.map and not zones[record.map] then
        local info = C_Map.GetMapInfo(record.map)
        zones[record.map] = info and info.name
    end
    return record.map and zones[record.map] or ns.UNKNOWN
end

local function CreateEntry(record, stamp, name)
    return {
        record = record, stamp = stamp, name = name and (name:match("^[^-]+") or name),
        class = record.class, level = record.level, zone = GetZone(record), place = record.place,
        result = record.result, isWin = record.result == "win" or record.result == "kill",
        seconds = record.seconds, hasFled = record.hasFled, honor = record.honor, isBlow = record.isBlow,
    }
end

local function GetEntries(records, rangeKey, stampKey, nameKey)
    local list = {}
    local start, season = ns.GetRangeStart(rangeKey), GetCurrentArenaSeason()
    for index = #records, 1, -1 do
        local record = records[index]
        local isIn = record[stampKey] >= start
        if rangeKey == "season" then
            isIn = record.season == season
        end
        if isIn then
            list[#list + 1] = CreateEntry(record, record[stampKey], record[nameKey])
        end
    end
    return list
end

-- Both newest first.
function ns.GetDuels(rangeKey) return GetEntries(ns.GetShownData().duels, rangeKey, "finish", "opponent") end

function ns.GetFights(rangeKey) return GetEntries(ns.GetShownData().fights, rangeKey, "time", "name") end

function ns.FilterEntries(entries, isWanted)
    local list = {}
    for _, entry in ipairs(entries) do
        if isWanted(entry) then
            list[#list + 1] = entry
        end
    end
    return list
end

-- won and lost are kills and deaths in the open world.
function ns.GetEntrySum(entries)
    local sum = { count = #entries, won = 0, lost = 0, blows = 0, honor = 0, seconds = 0, timed = 0, fledFrom = 0,
        fled = 0 }
    for _, entry in ipairs(entries) do
        local key = entry.isWin and "won" or "lost"
        sum[key] = sum[key] + 1
        sum.blows = sum.blows + (entry.isBlow and 1 or 0)
        sum.honor = sum.honor + (entry.honor or 0)
        if entry.seconds then
            sum.seconds, sum.timed = sum.seconds + entry.seconds, sum.timed + 1
            if entry.isWin and entry.seconds < (sum.quickest or math.huge) then
                sum.quickest, sum.quickestEntry = entry.seconds, entry
            end
        end
        if entry.hasFled then
            local side = entry.isWin and "fledFrom" or "fled" -- the loser fled
            sum[side] = sum[side] + 1
        end
    end
    sum.average = sum.timed > 0 and sum.seconds / sum.timed or nil
    return sum
end

-- Groups by the name of a field, the largest first: { key, entries }. Entries without a value stand below "Unknown".
function ns.GroupEntries(entries, field)
    local groups, byKey = {}, {}
    for _, entry in ipairs(entries) do
        local key = entry[field] or ns.UNKNOWN
        if not byKey[key] then
            byKey[key] = { key = key, entries = {} }
            groups[#groups + 1] = byKey[key]
        end
        table.insert(byKey[key].entries, entry)
    end
    table.sort(groups, function(a, b)
        if #a.entries ~= #b.entries then
            return #a.entries > #b.entries
        end
        return a.key < b.key
    end)
    return groups
end

-- Groups by "day" or "week", newest first like the entries: { key = number, label, entries }.
function ns.GroupEntriesByTime(entries, unit)
    local groups, current = {}, nil
    local seasonStart = ns.GetHistoryDay(ns.GetRangeStart("season"))
    for _, entry in ipairs(entries) do
        local day = ns.GetHistoryDayOf(entry.stamp)
        local key = unit == "week" and math.floor(day / WEEK_DAYS) or day
        if not current or current.key ~= key then
            local label
            if unit == "week" then
                local first = key * WEEK_DAYS
                label = L["Week %d, %s"]:format((first - seasonStart) / WEEK_DAYS + 1,
                    ns.FormatDates(ns.GetHistoryTime(first), ns.GetHistoryTime(first + WEEK_DAYS - 1)))
            else
                label = ns.FormatDate("%a, %d %b", ns.GetHistoryTime(day))
            end
            current = { key = key, label = label, entries = {} }
            groups[#groups + 1] = current
        end
        table.insert(current.entries, entry)
    end
    return groups
end
