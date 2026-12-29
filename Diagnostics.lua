-- /fpc diag: reads the values the addon will rely on and shows them as text to copy.
-- It changes nothing in the game. Every section is isolated, so one missing function
-- shows up as an error line and does not hide the rest.
local _, ns = ...

local PVP_RANK_FACTION_ID = ns.PVP_RANK_FACTION_ID

local lines

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function Text(value)
    if IsSecret(value) then
        return "<secret>"
    end
    return tostring(value)
end

local function Add(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = Text((select(i, ...)))
    end
    lines[#lines + 1] = table.concat(parts, " ")
end

-- Prints the plain fields of a table in a stable order.
local function AddFields(data)
    if type(data) ~= "table" then
        Add("  no data:", data)
        return
    end
    local keys = {}
    for key in pairs(data) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
        Add("  " .. tostring(key), "=", data[key])
    end
end

local function Section(title, collect)
    Add("")
    Add("== " .. title .. " ==")
    local ok, err = pcall(collect)
    if not ok then
        Add("  ERROR:", err)
    end
end

local function CollectClient()
    local version, build, _, interface = GetBuildInfo()
    Add("  version", version, "build", build, "interface", interface)
    Add("  locale", GetLocale(), "level", UnitLevel("player"), "faction", (UnitFactionGroup("player")))
    Add("  loadCount", ns.db.loadCount)
end

local function CollectRank()
    local info = C_MajorFactions.GetMajorFactionProgressionInfo(PVP_RANK_FACTION_ID)
    AddFields(info)
    if not info then
        return
    end
    for rank = 1, info.maxLevel do
        Add("  rank", rank, "total points",
            C_MajorFactions.GetTotalReputationForRenownLevel(PVP_RANK_FACTION_ID, rank))
        for _, reward in ipairs(C_MajorFactions.GetRenownRewardsForLevel(PVP_RANK_FACTION_ID, rank) or {}) do
            Add("    reward:", reward.description)
        end
    end
end

local function CollectSeason()
    local untilReset = C_DateAndTime.GetSecondsUntilWeeklyReset()
    Add("  season", GetCurrentArenaSeason())
    Add("  seconds until season end", C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd())
    Add("  seconds until weekly reset", untilReset)
    -- Half a minute more, because both clocks count whole seconds and would show 04:59.
    local untilDaily = C_DateAndTime.GetSecondsUntilDailyReset()
    Add("  next daily reset, local time", date("%A %Y-%m-%d %H:%M", time() + untilDaily + 30))
    Add("  next reset, local time", date("%A %Y-%m-%d %H:%M", time() + untilReset + 30))
    Add("  weekly reset start time", C_DateAndTime.GetWeeklyResetStartTime())
end

local function CollectCurrencies()
    for index = 1, C_CurrencyInfo.GetCurrencyListSize() do
        local info = C_CurrencyInfo.GetCurrencyListInfo(index)
        if info and info.isHeader then
            Add("  [" .. Text(info.name) .. "]", info.isHeaderExpanded and "" or "(collapsed, entries missing)")
        elseif info then
            Add("  id", info.currencyID, info.name, "quantity", info.quantity, "max", info.maxQuantity,
                "week", info.quantityEarnedThisWeek, "total", info.totalEarned)
        end
    end
end

-- Marks may be items or currencies, so the bags are searched as well.
local function CollectMarkItems()
    local found = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemName and info.itemName:find("Mark of Honor", 1, true) then
                local entry = found[info.itemID] or { name = info.itemName, count = 0 }
                entry.count = entry.count + info.stackCount
                found[info.itemID] = entry
            end
        end
    end
    if not next(found) then
        Add("  no item with 'Mark of Honor' in its name in the bags")
    end
    for itemID, entry in pairs(found) do
        Add("  item", itemID, entry.name, "count", entry.count)
    end
end

local function CollectReputation()
    for index = 1, C_Reputation.GetNumFactions() do
        local info = C_Reputation.GetFactionDataByIndex(index)
        if info and info.isHeader and not info.isHeaderWithRep then
            Add("  [" .. Text(info.name) .. "]", info.isCollapsed and "(collapsed, entries missing)" or "")
        elseif info then
            Add("  id", info.factionID, info.name, "reaction", info.reaction, "standing", info.currentStanding,
                "range", info.currentReactionThreshold, "to", info.nextReactionThreshold)
        end
    end
end

-- Follows Blizzard's StatisticsFrame.lua. All categories are listed, but values only for PvP.
local function CollectStatistics()
    for _, categoryID in ipairs(GetStatisticsCategoryList()) do
        local name, parentID = GetCategoryInfo(categoryID)
        local parentName = parentID and parentID > 0 and GetCategoryInfo(parentID) or ""
        Add("  category", categoryID, name, "parent", parentID)
        local label = (name or "") .. " " .. (parentName or "")
        if label:find("Player vs", 1, true) or label:find("Battleground", 1, true) then
            for index = 1, GetCategoryNumAchievements(categoryID) do
                local quantity, skip, statID = GetStatistic(categoryID, index)
                local statName = statID and select(2, GetAchievementInfo(statID))
                Add("    stat", statID, statName, "=", quantity, skip and "(skip)" or "")
            end
        end
    end
end

local function CollectMatch()
    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    Add("  instance", name, "type", instanceType, "id", instanceID)
    Add("  IsBattleground", C_PvP.IsBattleground())
    Add("  match state", C_PvP.GetActiveMatchState())
    Add("  match duration", C_PvP.GetActiveMatchDuration())
end

local function CollectCallToArms()
    local fromCalendar, byDate = ns.GetCallToArmsFromCalendar(), ns.GetCallToArmsByDate(time())
    Add("  by the calendar", fromCalendar and fromCalendar.name or "none")
    Add("  by its table", byDate and byDate.name)
    for index = 1, GetNumBattlegroundTypes and GetNumBattlegroundTypes() or 0 do
        local info = C_PvP.GetBattlegroundInfo(index)
        if info then
            Add("  battleground", index, info.name, "map", info.mapID, "holiday", info.isHoliday,
                "random", info.isRandom)
        end
    end
end

local function CollectCalendar()
    local day = C_DateAndTime.GetCurrentCalendarTime().monthDay
    C_Calendar.OpenCalendar()
    for index = 1, C_Calendar.GetNumDayEvents(0, day) do
        local event = C_Calendar.GetDayEvent(0, day, index)
        Add("  today", event and event.title, event and event.calendarType)
    end
end

-- One line per quest: do the IDs belong to the quests the addon takes them for?
local function CollectQuests()
    local once, repeatable = ns.GetBattlegroundQuests(true)
    for _, list in ipairs({ ns.GetFieldOfHonor(), once, repeatable }) do
        for _, entry in ipairs(list) do
            local id = entry.quest
            Add("  quest", id, C_QuestLog.GetTitleForQuestID(id) or "-", "addon:", entry.name, entry.state,
                entry.needed and entry.needed > 0 and entry.done .. "/" .. entry.needed or "")
        end
    end
end

local function CollectEncounters()
    Add("  world honorable kills", GetStatistic(ns.STAT_WORLD_KILLS))
    Add("  world killing blows", GetStatistic(ns.STAT_WORLD_BLOWS))
    Add("  deaths by players", GetStatistic(ns.STAT_DEATHS_BY_PLAYERS))
    Add("  last honor message", ns.char.lastHonorMessage or "none")
    Add("  zone", C_Map.GetBestMapForUnit("player"))
    Add("  place", GetSubZoneText(), "Gurubashi Arena:", C_Map.GetAreaInfo(1741), C_Map.GetAreaInfo(2177))
    Add("  duels recorded", #ns.char.duels, "fights recorded", #ns.char.fights)
    for _, event in ipairs(C_DeathRecap.GetRecapEvents() or {}) do
        Add("  last death", event.timestamp, event.sourceName, event.event, event.amount)
    end
end

local function CollectLegacy()
    local points, rewards = ns.GetLegacyRewards()
    Add("  points of the account", points)
    for _, reward in ipairs(rewards) do
        Add("  reward", reward.points, reward.name)
    end
    for _, id in ipairs(ns.LEGACY_IDS) do
        if C_AchievementInfo.IsValidAchievement(id) then
            local _, name, _, isDone, _, _, _, _, _, _, _, _, isMine = GetAchievementInfo(id)
            Add("  achievement", id, name, "done", isDone, "by this character", isMine)
        else
            Add("  achievement", id, "not valid")
        end
    end
end

local function CollectMap() Add("  problem", ns.mapProblem or "none") end

local function BuildReport()
    lines = {}
    Add("Forever PvP Companion diagnostics")
    Section("Client", CollectClient)
    Section("Map", CollectMap)
    Section("Rank", CollectRank)
    Section("Season and reset", CollectSeason)
    Section("Call to Arms", CollectCallToArms)
    Section("Calendar", CollectCalendar)
    Section("Currencies", CollectCurrencies)
    Section("Mark items in bags", CollectMarkItems)
    Section("Reputation", CollectReputation)
    Section("Statistics", CollectStatistics)
    Section("Quests", CollectQuests)
    Section("Duels and open world", CollectEncounters)
    Section("Legacy", CollectLegacy)
    Section("Current match", CollectMatch)
    return table.concat(lines, "\n")
end

local window

local function CreateWindow()
    local frame = CreateFrame("Frame", "ForeverPvPCompanionDiagnostics", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(640, 480)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    tinsert(UISpecialFrames, frame:GetName()) -- close with Escape

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Forever PvP Companion: Ctrl+A, Ctrl+C to copy")

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -30)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)

    local editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(0)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetWidth(590)
    editBox:SetScript("OnEscapePressed", function() frame:Hide() end)
    scroll:SetScrollChild(editBox)

    frame.editBox = editBox
    return frame
end

function ns.commands.diag()
    local report = BuildReport()
    window = window or CreateWindow()
    window:Show()
    window.editBox:SetText(report)
    window.editBox:SetFocus()
    window.editBox:HighlightText()
end
