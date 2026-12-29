-- Text formatting shared by the mini view, the tooltip and later the dashboard.
local _, ns = ...
local L = ns.L

local GAINED = ns.CreateShade("|cff40d080+%s|r")
local SPENT = ns.CreateShade("|cffff8060-%s|r")

ns.AVERAGE = "Ø" -- in front of every average, instead of a word

function ns.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- 25.000: a dot between thousands and a comma for decimals, whatever the language of the game.
function ns.Format(value)
    local text = tostring(math.floor(value + 0.5))
    local count
    repeat
        text, count = text:gsub("^(-?%d+)(%d%d%d)", "%1.%2")
    until count == 0
    return text
end

-- Like ns.Format, but keeps one decimal of small averages: 2,3
function ns.FormatAverage(value)
    local tenths = math.floor(value * 10 + 0.5)
    if value >= 10 or tenths % 10 == 0 then
        return ns.Format(value)
    end
    return ("%d,%d"):format(math.floor(tenths / 10), tenths % 10)
end

-- Gained and spent stay separate: spending is not a loss.
function ns.FormatChange(gained, spent)
    local parts = {}
    if gained and gained > 0 then
        parts[#parts + 1] = GAINED:format(ns.Format(gained))
    end
    if spent and spent > 0 then
        parts[#parts + 1] = SPENT:format(ns.Format(spent))
    end
    return table.concat(parts, " ")
end

-- The gain in green and short: +1,2k
function ns.FormatShortGain(value)
    return GAINED:format(ns.FormatShort(value))
end

-- "13 (+1/-13)", or just the amount if nothing changed.
function ns.FormatWithChange(amount, gained, spent)
    local change = ns.FormatChange(gained, spent):gsub(" ", "/")
    return ns.Format(amount) .. (change ~= "" and (" (%s)"):format(change) or "")
end

-- A name with its value in running text: only the color and a space tell them apart, no colon or dash.
function ns.FormatLabeled(label, value)
    return ns.COLORS.label:format(label) .. "  " .. value
end

-- 835, 6,3k, 21k, 1,2M
function ns.FormatShort(value)
    if value < 1000 then
        return tostring(math.floor(value + 0.5))
    end
    if value >= 1000000 then
        return (ns.FormatShort(value / 1000):gsub("k$", "M"))
    end
    local text = ("%.1f"):format(math.floor(value / 100) / 10):gsub("%.0$", ""):gsub("%.", ",")
    return text .. "k"
end

-- 6d 8h, 7h 05m, 18m
function ns.FormatDuration(seconds)
    local minutes = math.floor(seconds / 60)
    local hours = math.floor(minutes / 60)
    if hours >= 24 then
        return ("%dd %dh"):format(math.floor(hours / 24), hours % 24)
    elseif hours > 0 then
        return ("%dh %02dm"):format(hours, minutes % 60)
    end
    return minutes .. "m"
end

-- "Today 14:20", "Wed 20:41" within the last days, "10 Dec 20:41" before.
function ns.FormatWhen(stamp)
    if date("%Y%j", stamp) == date("%Y%j") then
        return L["Today "] .. date("%H:%M", stamp)
    end
    return ns.FormatDate(time() - stamp < 6 * 24 * 60 * 60 and "%a %H:%M" or "%d %b %H:%M", stamp)
end

-- Time in a queue: a very short one is not none.
function ns.FormatQueue(seconds)
    return seconds < 60 and "< 1m" or ns.FormatDuration(seconds)
end

-- 2:50h, where space is scarce.
function ns.FormatHours(seconds)
    local minutes = math.floor(seconds / 60)
    return ("%d:%02dh"):format(math.floor(minutes / 60), minutes % 60)
end

-- 9:42
function ns.FormatClock(seconds)
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- ~26 BGs, ~7h 20m
function ns.FormatForecast(games, seconds)
    return L["~%s BGs, ~%s"]:format(ns.Format(games), ns.FormatDuration(seconds))
end

-- 15g 16s; copper only below one gold. copper: the amount as the game counts it.
function ns.FormatMoney(copper)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = ns.Format(gold) .. "g"
    end
    if silver > 0 then
        parts[#parts + 1] = silver .. "s"
    end
    if gold == 0 and rest > 0 then
        parts[#parts + 1] = rest .. "c"
    end
    return table.concat(parts, " ")
end

-- W/L: "9 / 16 (36%)" for 9 won and 16 not won, "-" without games.
function ns.FormatRecord(played, won)
    return played > 0 and ("%d / %d (%s)"):format(won, played - won, ns.FormatPercent(won, played)) or "-"
end

function ns.FormatPercent(part, whole)
    return ("%d%%"):format(whole > 0 and math.floor(part / whole * 100 + 0.5) or 0)
end

-- "1", "1 and 3", "1, 3 and 5"
function ns.FormatList(values)
    local last = tostring(values[#values])
    if #values == 1 then
        return last
    end
    return table.concat(values, ", ", 1, #values - 1) .. L[" and "] .. last
end
