-- The overview that appears when the mouse is over the minimap button.
local _, ns = ...
local L = ns.L

local frame
local ShowRows
local SetTitle

local HINTS = { -- in two lines, because one would be wider than the rest of the tooltip
    { { "Left-click", "dashboard" }, { "Right-click", "mini view" } },
    { { "Ctrl-click", "options" }, { "Drag", "move" } },
}

local RANGES = { "day", "week", "season" }

local function GetColumnTitle(range)
    return range == "day" and L["Today"] or ns.GetRangeLabel(range)
end

-- What exists once: the current state and what each range brought.
local function AddOverall(rows)
    local info = ns.GetRankInfo()
    local honorInfo = C_CurrencyInfo.GetCurrencyInfo(ns.HONOR_CURRENCY_ID)
    local header = { L["Rank & Honor"], L["Current"], group = "overall", isHeader = true }
    local rank = { info and ns.GetRankName(info.renownLevel) or L["Rank"], group = "overall" }
    rank[2] = info and (info.renownLevel < info.maxLevel and ns.GetRankBar(info) or L["highest"])
    local honor = { L["Honor"], group = "overall" }
    if honorInfo and not ns.IsSecret(honorInfo.quantity) then
        honor[2] = ("%s / %s"):format(ns.Format(honorInfo.quantity), ns.Format(honorInfo.maxQuantity))
    end
    for index, range in ipairs(RANGES) do
        local totals = ns.GetRangeTotals(range)
        local function Finish(text)
            return text ~= "" and text or "-"
        end
        local rankChange, honorChange = totals.rank or {}, totals.honor or {}
        header[index + 2] = GetColumnTitle(range)
        rank[index + 2] = Finish(ns.FormatChange(rankChange[1], rankChange[2]))
        honor[index + 2] = Finish(ns.FormatChange(honorChange[1])) -- what was spent made it too wide
    end
    for _, row in ipairs({ header, rank, honor }) do
        rows[#rows + 1] = row
    end
end

-- What exists per battleground: first the sums per range, then the season of each battleground.
local function AddBattlegrounds(rows)
    local header = { L["Battlegrounds"], group = "sums", isHeader = true }
    local record = { "W/L", group = "sums" }
    local duration = { L["Time"], group = "sums" }
    local honorRate = { L["Honor/h"], group = "sums" }
    for index, range in ipairs(RANGES) do
        local rate = ns.GetHonorPerHour(range, ns.db.mini.honorRateBasis)
        honorRate[index + 1] = rate and ns.Format(rate) or "-"
        local played, won = ns.GetRecord(range)
        local seconds = ns.GetBattlegroundTime(range)
        header[index + 1] = GetColumnTitle(range)
        record[index + 1] = ns.FormatRecord(played, won)
        duration[index + 1] = seconds > 0 and ns.FormatDuration(seconds) or "-"
    end
    for _, row in ipairs({ header, record, duration, honorRate }) do
        rows[#rows + 1] = row
    end

    local add = ns.CreateBattlegroundRows(rows, L["Season"])
    add("W/L", function(bg)
        return ns.FormatRecord(ns.GetRecord("season", bg))
    end)
    add(L["Time"], function(bg)
        local seconds = ns.GetBattlegroundTime("season", bg)
        return seconds > 0 and ns.FormatDuration(seconds) or "-"
    end)
    add(L["Marks"], function(bg)
        return ("%d / %d"):format(ns.char.last["mark:" .. bg.key] or 0, ns.MARK_CAP)
    end)
    add(L["Rep"], ns.GetReputationBar)
end

local function AddNextRank(add)
    local info = ns.GetRankInfo()
    if not info then
        return
    end
    local rank = info.renownLevel
    if rank < info.maxLevel then
        local parts = {}
        for _, reward in ipairs(C_MajorFactions.GetRenownRewardsForLevel(ns.PVP_RANK_FACTION_ID, rank + 1) or {}) do
            local icon = reward.icon and ("|T%s:14:14|t "):format(reward.icon) or ""
            parts[#parts + 1] = icon .. (reward.description or "")
        end
        local reward = table.concat(parts, ", ")
        local forecast = ns.FormatRankForecast(info)
        if forecast then
            add(L["Rank %d in"]:format(rank + 1), forecast
                .. (reward ~= "" and "     " .. ns.COLORS.label:format(L["Unlocks:"]) .. " " .. reward or ""))
        else
            add(L["Rank "] .. rank + 1, reward)
        end
    end
    -- The cap rises with every weekly reset until the highest rank is open.
    local reset = ns.FormatDuration(C_DateAndTime.GetSecondsUntilWeeklyReset())
    if info.currentWeekProgressiveMaxLevel < info.maxLevel then
        add(L["Weekly cap"], L["Rank %d, rises in %s"]:format(info.currentWeekProgressiveMaxLevel, reset))
    else
        add(L["Weekly reset"], L["in "] .. reset)
    end
end

local function AddCallToArms(add)
    local bg = ns.GetCallToArms()
    if bg then
        add(L["Call to Arms"], L[bg.name])
    end
end

local function BuildRows()
    local rows = {}
    if not ns.ready then
        rows[1] = { text = ns.COLORS.value:format("Starting...") }
        return rows
    end
    local function divide()
        rows[#rows + 1] = { isDivider = true }
    end
    local function add(label, value)
        rows[#rows + 1] = { label, value, group = "facts" }
    end

    AddOverall(rows)
    AddNextRank(add)
    AddCallToArms(add)
    divide()
    AddBattlegrounds(rows)
    divide()
    local goals = ns.GetGoalRows(true)
    for _, row in ipairs(goals) do
        rows[#rows + 1] = row
    end
    if goals[1] then
        divide()
    end
    for _, hints in ipairs(HINTS) do
        local row = { group = "hints" }
        for index, hint in ipairs(hints) do
            row[index] = ns.COLORS.heading:format(L[hint[1]]) .. " " .. ns.COLORS.muted:format(L[hint[2]])
        end
        rows[#rows + 1] = row
    end
    return rows
end

function ns.ShowTooltip(owner)
    if not frame then
        frame = CreateFrame("Frame", "ForeverPvPCompanionTooltip", UIParent)
        frame:SetFrameStrata("TOOLTIP")
        frame:SetClampedToScreen(true)
        ns.AddWindowBackground(frame)
        SetTitle = ns.CreateTitleBar(frame, {})
        ShowRows = ns.CreateTable(frame, ns.TITLE_BAR_HEIGHT)
    end
    ShowRows(BuildRows(), SetTitle(ns.GetTitle()))
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT")
    frame:Show()
end

function ns.HideTooltip()
    if frame then
        frame:Hide()
    end
end
