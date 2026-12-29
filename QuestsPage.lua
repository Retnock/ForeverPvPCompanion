-- The page "Quests & Legacy" of the dashboard: the weekly quests of Field of Honor, the quests of the battlegrounds and
-- the legacy points from PvP; on the right the selected entry.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local ui = ns.ui
local GetCheck = ui.GetCheck

local MARGIN, GAP = 18, 8
local BAR_Y, TOP, HEIGHT = 103, 122, 440
local LIST_WIDTH = 548
local DETAILS_WIDTH = 784 - LIST_WIDTH - GAP
local RIGHT = LIST_WIDTH - 20 -- right edge of the last column
local LOST_REWARD = ns.RESULT_REWARDS.loss.rank

local VIEWS = {
    { key = "field", label = "Field of Honor" }, { key = "battlegrounds", label = "Battlegrounds" },
    { key = "legacy", label = "Legacy" },
}
ns.Localize(VIEWS)

local settings -- { view, hidesDone, allLevels }
local selectedKey, selected
local offset = 0 -- rows scrolled past
local mustFind = false -- scroll to the selected entry
local query = "" -- what is searched for in all three views; not saved
local isLoose = false -- while the rows of a search are read: those where it is only inside a word
local Update

local GREEN = ui.GREEN

-- What stands at the right edge for the state of a quest.
local function FormatState(entry)
    if entry.state == "done" then
        return GetCheck() .. " " .. GREEN:format(L["Completed"])
    elseif entry.state == "ready" then
        return GREEN:format(L["Ready to turn in"])
    elseif entry.state == "locked" then
        return ns.COLORS.muted:format(entry.week and L["after week "] .. entry.week - 1
            or entry.missing.isStanding and L["needs "] .. entry.missing.text or L["after a quest"])
    elseif entry.state == "other" then
        return ns.COLORS.muted:format(L["other level"])
    elseif entry.state == "later" then
        return ns.COLORS.muted:format(L["not out yet"])
    end
    return L["Open"]
end

-- White is only what the player can do now, everything else is grey.
local function IsAvailable(entry)
    return entry.state == "open" or entry.state == "active" or entry.state == "ready"
        or entry.kind == "marks" and entry.state == "done"
end

local function CreateStateBar(entry)
    return entry.state == "active" and entry.needed > 0
        and { fraction = entry.done / entry.needed, text = entry.done .. " / " .. entry.needed,
            color = ns.style.rank } or nil
end

-- The rows of the views: { heading, reward, right } or { entry, left, name, reward, right, bar } ------

-- A search shows everything, or one would look in vain for a quest that is long done.
local function IsHidden(entry)
    return settings.hidesDone and entry.state == "done" and query == ""
end

-- The weekly quests are called like this everywhere; week.name is only what has to be done.
local function GetWeekTitle(week) return L["Field of Honor: Week "] .. week end

-- How well an entry fits a text, as ns.FindMatch: its name, its battleground and faction, its
-- objective and rewards, who gives it and where.
local function GetEntryMatch(entry, text)
    local best
    local function Try(value)
        local match = value and ns.FindMatch(value, text)
        best = match and math.min(match, best or match) or best
    end
    Try(entry.name)
    for _, bg in ipairs(entry.bg and { entry.bg } or entry.kind == "marks" and ns.BATTLEGROUNDS or {}) do
        Try(L[bg.name])
        Try(ns.GetFactionName(bg))
    end
    Try(entry.place)
    Try(entry.objective)
    Try(entry.note)
    Try(entry.extra)
    Try((entry.hasLegacy or entry.kind == "legacy") and L["Legacy point"] or nil)
    Try(entry.week and GetWeekTitle(entry.week))
    Try(entry.giver and entry.giver.name)
    Try(entry.giver and entry.giver.place)
    return best
end

-- During a search only the entries of the current half of it, the best ones first.
local function Filter(entries)
    if query == "" then
        return entries
    end
    local found, ranks = {}, {}
    for index, entry in ipairs(entries) do
        local match = GetEntryMatch(entry, query)
        if match and (match == 3) == isLoose then
            found[#found + 1] = entry
            ranks[entry] = match * 1000 + index
        end
    end
    table.sort(found, function(a, b) return ranks[a] < ranks[b] end)
    return found
end

local function GetFieldRows()
    local isSearch = query ~= ""
    local rows = { { heading = isSearch and L["Field of Honor"] or L["Week"], name = not isSearch and L["Objective"]
        or nil,
        reward = L["Rank points"], right = L["Status"] } }
    local done, points = 0, 0
    local weeks = ns.GetFieldOfHonor()
    for _, week in ipairs(weeks) do
        done = done + (week.state == "done" and 1 or 0)
        points = points + (week.state ~= "done" and week.points or 0)
    end
    for _, week in ipairs(Filter(weeks)) do
        if not IsHidden(week) then
            local bar = CreateStateBar(week)
            local shade = IsAvailable(week) and "%s" or ns.COLORS.muted
            rows[#rows + 1] = {
                entry = week, letter = not isSearch and tostring(week.week) or nil,
                -- In a search title and objective in one line, across both columns.
                left = isSearch and ns.MarkMatch(GetWeekTitle(week.week), query, shade) .. "  "
                    .. ns.MarkMatch(week.name, query, ns.COLORS.muted) or nil,
                name = not isSearch and shade:format(week.name .. (week.hasLegacy and L[" + legacy point"] or ""))
                    or nil,
                reward = shade:format(week.points and ns.Format(week.points) or "?"),
                bar = bar, right = not bar and FormatState(week),
            }
        end
    end
    return rows, ("%d / %d  "):format(done, #weeks)
        .. ns.COLORS.muted:format(ns.Format(points) .. L[" rank points still to get"])
end

local function AddQuestRows(rows, quests, getRight)
    local lastBG
    for _, quest in ipairs(Filter(quests)) do
        if not (quest.kind == "once" and IsHidden(quest)) then
            local place = quest.bg and L[quest.bg.name] or quest.place or L["All four"]
            local bar = quest.kind ~= "marks" and CreateStateBar(quest)
            local shade = IsAvailable(quest) and "%s" or ns.COLORS.muted
            local rep = quest.state ~= "done" and quest.first or quest.rep
            local reward = (rep and rep .. L[" Rep"] or "") .. (rep and quest.extra and ", " or "") .. (quest.extra
                or "")
            rows[#rows + 1] = {
                entry = quest, left = place ~= lastBG and ns.COLORS.label:format(place) or "",
                name = ns.MarkMatch(quest.name, query, shade) .. (settings.allLevels and quest.hasLevels
                    and ns.COLORS.muted:format(L["  from "] .. quest.level) or ""),
                reward = shade:format(place == L["All four"] and reward .. L[" each"] or reward),
                bar = bar, right = not bar and getRight(quest),
            }
            lastBG = place
        end
    end
end

local function GetBattlegroundRows()
    local once, repeatable = ns.GetBattlegroundQuests(settings.allLevels)
    if #once + #repeatable == 0 then
        return { { heading = L["No quests for your level yet"] } }, ""
    end
    local rows = { { heading = query ~= "" and L["Battlegrounds, once"] or L["Once"], reward = L["Reward"],
        right = L["Status"] } }
    AddQuestRows(rows, once, FormatState)
    rows[#rows + 1] = { heading = query ~= "" and L["Battlegrounds, for marks"] or L["Repeatable, for marks"],
        reward = L["Reward"], right = L["Marks"] }
    AddQuestRows(rows, repeatable, function(quest)
        if not IsAvailable(quest) then
            return FormatState(quest)
        end
        local marks, times = ns.GetQuestMarks(quest)
        if times > 0 then
            return GREEN:format(times .. L["x ready"])
        end
        local owned, needed = 0, 0
        for _, mark in ipairs(marks) do
            owned = owned + math.min(mark.owned, mark.needed)
            needed = needed + mark.needed
        end
        return ns.COLORS.muted:format(L["%d / %d marks"]:format(owned, needed))
    end)
    return rows, ""
end

-- Progress towards a legacy point as a bar; for a week only while its quest is in the log. weeks: ns.GetFieldOfHonor().
-- isShort: without the standing, where there is little room.
local function GetLegacyBar(entry, weeks, isShort)
    if entry.isDone then
        return nil
    elseif entry.week then
        return CreateStateBar(weeks[entry.week])
    elseif entry.rank then
        local info = ns.GetRankInfo()
        local total = C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, entry.rank)
        local earned = info and ns.GetRankPoints(info)
        return earned and total and ns.CreateBar(earned, total, ns.style.rank)
    elseif entry.bg then
        local bar, needed, standing = ns.GetReputationBar(entry.bg)
        if bar and needed > 0 and not isShort then
            bar.text = standing .. " " .. bar.text
        end
        return bar
    end
end

local function GetLegacyRows()
    local isSearch = query ~= ""
    local groups, done, total = ns.GetLegacy()
    local weeks = ns.GetFieldOfHonor()
    local rows = {}
    for _, group in ipairs(groups) do
        if not isSearch then
            rows[#rows + 1] = { heading = group.label, right = ("%d / %d"):format(group.done, #group.entries) }
        elseif #rows == 0 then
            rows[1] = { heading = L["Legacy"], right = L["Status"] }
        end
        for _, entry in ipairs(Filter(group.entries)) do
            if not IsHidden(entry) then
                local isWaiting = entry.week and not entry.isDone
                rows[#rows + 1] = {
                    entry = entry, bar = GetLegacyBar(entry, weeks, isSearch),
                    left = isSearch and ns.COLORS.label:format(group.label) or nil,
                    name = ns.MarkMatch(entry.name, query, isWaiting and not IsAvailable(weeks[entry.week])
                        and ns.COLORS.muted or "%s") .. (entry.bg
                        and ns.COLORS.muted:format("  " .. ns.GetFactionName(entry.bg)) or ""),
                    right = entry.isDone and FormatState(entry) or isWaiting and FormatState(weeks[entry.week]) or "",
                }
            end
        end
    end
    return rows, ("%d / %d  "):format(done, total) .. ns.COLORS.muted:format(L["legacy points from PvP"])
end

-- The hits of all three views, those where a word begins with it first.
local function GetSearchRows()
    local rows, count = {}, 0
    for _, isLast in ipairs({ false, true }) do
        isLoose = isLast
        local before = #rows
        for _, GetRows in ipairs({ GetFieldRows, GetBattlegroundRows, GetLegacyRows }) do
            local heading
            for _, row in ipairs((GetRows())) do
                if row.entry then
                    if isLast and #rows == before then
                        rows[#rows + 1] = { left = "", note = L["Inside a word: \"%s\""]:format(query) }
                    end
                    rows[#rows + 1] = heading -- only if something follows it
                    rows[#rows + 1] = row
                    heading, count = nil, count + 1
                else
                    heading = row
                end
            end
        end
    end
    isLoose = false
    if count == 0 then
        rows[1] = { note = L["Nothing found."] }
    end
    return rows, count .. (count == 1 and L[" hit"] or L[" hits"])
end

-- What the search suggests: battlegrounds, places, people, rewards and the names of all entries.
local function GetTerms()
    local entries = {}
    -- The last call returns two lists: once and for marks.
    for _, list in ipairs({ ns.GetFieldOfHonor(), ns.GetBattlegroundQuests(settings.allLevels) }) do
        for _, entry in ipairs(list) do entries[#entries + 1] = entry end
    end
    for _, group in ipairs((ns.GetLegacy())) do
        for _, entry in ipairs(group.entries) do entries[#entries + 1] = entry end
    end
    local terms, known = {}, {}
    local function Add(label, kind, entry)
        if known[label] then
            return
        end
        known[label] = true
        terms[#terms + 1] = { label = label, kind = kind, key = entry and entry.key,
            isDone = entry and entry.state == "done", GetCount = not entry and function()
                local count = 0
                for _, other in ipairs(entries) do
                    count = count + (GetEntryMatch(other, label) and 1 or 0)
                end
                return count
            end or nil }
    end
    for _, bg in ipairs(ns.BATTLEGROUNDS) do Add(L[bg.name], L["Battleground"]) end
    for _, entry in ipairs(entries) do
        for place in (entry.giver and entry.giver.place or ""):gmatch("[^,]+") do
            place = place:gsub("^%s*", ""):gsub("^" .. L["near "], "")
            if not place:find(L["inside the BG"], 1, true) then
                Add(place, L["Place"])
            end
        end
    end
    for _, entry in ipairs(entries) do
        if entry.giver then Add(entry.giver.name, L["Quest giver"]) end
    end
    for _, entry in ipairs(entries) do
        if entry.extra then Add((entry.extra:gsub("^%l", string.upper)), L["Reward"]) end
    end
    Add(L["Legacy point"], L["Reward"])
    Add(L["Field of Honor"], L["Weekly quests"])
    for _, entry in ipairs(entries) do
        if entry.kind == "week" then Add(GetWeekTitle(entry.week), L["Quest"], entry) end
    end
    for _, entry in ipairs(entries) do
        Add(entry.name, entry.kind == "week" and L["Week "] .. entry.week
            or entry.kind == "legacy" and L["Legacy"] or L["Quest"],
            entry)
    end
    return terms
end

-- columns: where the texts and bars stand. left and name: left edges, reward: right edge.
local LAYOUTS = {
    field = { rowHeight = 35, count = 11, name = 56, reward = 400, barX = 418, barWidth = 110, GetRows = GetFieldRows },
    battlegrounds = { rowHeight = 21.5, count = 19, name = 126, reward = 420, barX = 434, barWidth = 94,
        GetRows = GetBattlegroundRows },
    legacy = { rowHeight = 27, count = 15, name = 14, reward = 400, barX = 296, barWidth = 170,
        GetRows = GetLegacyRows },
    search = { rowHeight = 21.5, count = 19, name = 126, reward = 420, barX = 434, barWidth = 94,
        GetRows = GetSearchRows },
}

-- The list -------------------------------------------------------------------------------------

local function CreateRow(view, layout, index)
    local height = layout.rowHeight
    local y = 8 + (index - 0.5) * height
    local ShowSelection = ui.CreateSelection(view, y, LIST_WIDTH - 24, height - 1)
    local button = CreateFrame("Button", nil, view)
    button:SetPoint("TOPLEFT", 6, -(y - height / 2))
    button:SetSize(LIST_WIDTH - 24, height)
    ns.AddHover(button, 3)
    local ShowLetter, box = ui.CreateLetterBox(button, 8, 20)
    local left = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", 14, y)
    local name = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", layout.name, y)
    local reward = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", layout.reward, y)
    local right = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", RIGHT, y)
    local ShowBar = ns.CreateGainBar(view, layout.barX, -y, layout.barWidth, 15, "GameFontHighlightSmall")
    local entry
    button:SetScript("OnClick", function()
        selectedKey = entry.key
        Update()
    end)
    return function(row)
        entry = row and row.entry
        button:SetShown(entry ~= nil)
        ShowSelection(entry ~= nil and entry.key == selectedKey, entry ~= nil and index % 2 == 0)
        box:SetShown(row ~= nil and row.letter ~= nil)
        if row and row.letter then
            local color = ns.style.ornament
            ShowLetter(row.letter, color[1], color[2], color[3], 0.12)
        end
        local shade = row and row.heading and ns.COLORS.heading or "%s"
        left:SetText(row and (row.note and ns.COLORS.muted:format(row.note)
            or shade:format(row.heading or row.left or "")) or "")
        name:SetText(row and shade:format(row.name or "") or "")
        reward:SetText(row and shade:format(row.reward or "") or "")
        right:SetText(row and shade:format(row.right or "") or "")
        ShowBar(row and row.bar or nil)
    end
end

local function CreateView(panel, layout)
    local view = CreateFrame("Frame", nil, panel)
    view:SetAllPoints()
    local rows, content = {}, {}
    for index = 1, layout.count do
        rows[index] = CreateRow(view, layout, index)
    end
    local function Scroll(wanted)
        offset = wanted
        Update()
    end
    local ShowScrollBar = ui.CreateScrollBar(view, LIST_WIDTH - 13, 8, layout.count * layout.rowHeight, layout.count,
        function() return #content end, function() return offset end, Scroll)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta) Scroll(offset - 3 * delta) end)
    return {
        frame = view,
        -- Reads the rows and finds the selected entry, or the first one to do now.
        Read = function()
            local summary
            content, summary = layout.GetRows()
            for index, row in ipairs(mustFind and content or {}) do
                if row.entry and row.entry.key == selectedKey and index > layout.count then
                    offset = index - math.floor(layout.count / 2)
                end
            end
            mustFind = false
            offset = math.max(0, math.min(offset, #content - layout.count))
            local first, open
            selected = nil
            for _, row in ipairs(content) do
                local entry = row.entry
                if entry then
                    first = first or entry
                    open = open or entry.state ~= "done" and IsAvailable(entry) and entry or nil
                    selected = entry.key == selectedKey and entry or selected
                end
            end
            selected = selected or open or first
            selectedKey = selected and selected.key
            return summary
        end,
        Show = function()
            for index, Show in ipairs(rows) do
                Show(content[index + offset])
            end
            ShowScrollBar()
        end,
    }
end

-- Details --------------------------------------------------------------------------------------

local function AddGiver(column, giver)
    column.AddSection(L["Quest giver"])
    if not giver then
        column.AddLine(ns.COLORS.muted:format(L["not known"]))
        return
    end
    column.AddLine(giver.name)
    column.AddLine(ns.COLORS.muted:format(giver.place))
end

local function AddReputation(column, bg)
    local bar, needed, standing = ns.GetReputationBar(bg)
    if bar then
        bar.text = needed > 0 and standing .. " " .. bar.text or bar.text
        column.AddBar(bar)
    end
end

-- Each adds its lines and returns title and the line below it.
local DETAILS = {}

function DETAILS.week(column, week)
    column.AddSection(L["Objective"])
    column.AddLine(week.name)
    if week.note then
        column.AddLine(ns.COLORS.muted:format(week.note))
    end
    if week.games then
        column.AddLine(ns.COLORS.muted:format(L["Losses count, too."]))
    end
    local bar = CreateStateBar(week)
    if bar then
        column.AddBar(bar)
    end
    if week.forecast then
        column.AddLine(ns.COLORS.muted:format(week.forecast))
    end
    if not bar then
        column.AddLine(FormatState(week))
    end
    column.AddSection(L["Reward"])
    if week.points then
        column.AddLine(ns.Format(week.points) .. L[" rank points"])
        column.AddLine(ns.FIELD_OF_HONOR_REWARD .. L[" honor"])
    else
        column.AddLine(ns.COLORS.muted:format(L["not known yet"]))
    end
    if week.hasLegacy then
        column.AddLine(L["1 legacy point"])
    end
    if week.points then
        column.AddLine(ns.COLORS.muted:format(L["As much as %d lost BGs"]:format(week.points / LOST_REWARD)))
    end
    AddGiver(column, week.giver)
    return GetWeekTitle(week.week), L["Once, level 60"]
end

function DETAILS.once(column, quest)
    column.AddSection(L["Objective"])
    column.AddLine(quest.objective)
    local bar = CreateStateBar(quest)
    if bar then
        column.AddBar(bar)
    else
        column.AddLine(FormatState(quest))
    end
    if quest.state ~= "done" then
        column.AddRequirements(ns.GetQuestRequirements(quest))
    end
    column.AddSection(L["Reward"])
    if quest.honor then
        column.AddLine(quest.honor .. L[" honor"])
    end
    if quest.rep then
        column.AddLine(L["%d Rep with %s"]:format(quest.rep, ns.GetFactionName(quest.bg)))
    elseif not quest.extra then
        column.AddLine(ns.COLORS.muted:format(L["experience only"]))
    end
    if quest.extra then
        column.AddLine(quest.extra:gsub("^%l", string.upper))
    end
    if quest.rep then
        AddReputation(column, quest.bg)
    end
    AddGiver(column, quest.giver)
    return quest.name, L["Once, from level "] .. quest.level
end

function DETAILS.marks(column, quest)
    column.AddSection(L["Turn in"])
    for _, mark in ipairs((ns.GetQuestMarks(quest))) do
        column.AddLine(L["%d %s marks  "]:format(mark.needed, mark.bg.key:upper())
            .. ns.COLORS.muted:format(L["(you: %d)"]:format(mark.owned)))
        local needed, goals = ns.GetGoalNeed(mark.bg.key)
        if needed then
            column.AddLine(ns.COLORS.label:format((goals[2] and L["Goals %s need %d of them"]
                or L["Goal %s needs %d of them"]):format(ns.FormatList(goals), needed)))
        end
    end
    column.AddSection(L["Reward"])
    if quest.honor then
        column.AddLine(quest.honor .. L[" honor"])
    end
    for _, bg in ipairs(quest.bg and { quest.bg } or ns.BATTLEGROUNDS) do
        column.AddLine(L["%d Rep with %s"]:format(ns.GetQuestReputation(quest, bg), ns.GetFactionName(bg)))
    end
    if quest.state ~= "done" then
        column.AddLine(ns.COLORS.muted:format(L["More the first time, then "]
            .. (quest.bg and quest.rep .. "." or L["less."])))
    end
    if quest.bg then
        AddReputation(column, quest.bg)
        local times = ns.GetTimesToExalted(quest)
        if times then
            column.AddLine(ns.COLORS.muted:format(L["%s: %s times, %s marks"]:format(ns.GetStandingName(8),
                ns.Format(times), ns.Format(times * 3))))
        end
    end
    AddGiver(column, quest.giver)
    return quest.name, L["Repeatable, from level "] .. quest.level
end

function DETAILS.legacy(column, entry)
    column.AddSection(L["Progress"])
    local weeks = ns.GetFieldOfHonor()
    local bar = GetLegacyBar(entry, weeks)
    if entry.isDone then
        column.AddLine(FormatState(entry))
    elseif entry.week then
        column.AddLine(weeks[entry.week].name)
    end
    if bar then
        column.AddBar(bar)
    elseif entry.week and not entry.isDone then
        column.AddLine(FormatState(weeks[entry.week]))
    end
    local info = ns.GetRankInfo()
    if not entry.isDone and entry.rank and info then
        local forecast = ns.FormatRankForecast(info, entry.rank)
        column.AddLine(ns.COLORS.muted:format(forecast or L["no forecast before your first games"]))
        if info.currentWeekProgressiveMaxLevel < entry.rank then
            column.AddLine(ns.COLORS.muted:format(L["This week only up to rank "]
                .. info.currentWeekProgressiveMaxLevel))
        end
    elseif not entry.isDone and entry.bg then
        local games, seconds = ns.GetReputationForecast(entry.bg, 42000)
        column.AddLine(ns.COLORS.muted:format(games
            and ns.GetStandingName(8) .. ": " .. ns.FormatForecast(games, seconds)
            or L["no forecast before your first games"]))
    end
    column.AddSection(L["Rewards of the account"])
    local points, rewards = ns.GetLegacyRewards()
    local last = rewards[#rewards].points
    if points then
        column.AddBar({ fraction = math.min(1, points / last), color = ns.style.rank,
            text = L["%d / %d points"]:format(points, last) })
    end
    for _, reward in ipairs(rewards) do
        column.AddLine(ns.COLORS.label:format(reward.points) .. "  " .. reward.name
            .. (points and points >= reward.points and " " .. GetCheck() or ""))
    end
    column.AddLine(ns.COLORS.muted:format(L["All legacy points count, not only those from PvP."]))
    column.AddLine(ns.COLORS.muted:format(L[ns.LEGACY_VENDOR]))
    local title = entry.bg and ns.GetStandingName(8) .. ": " .. entry.name
        or entry.week and GetWeekTitle(entry.week) or entry.name
    return title, L["Legacy point, once for the account"]
end

local function CreateDetails(page)
    local panel = ui.CreatePanel(page, MARGIN + LIST_WIDTH + GAP, TOP, DETAILS_WIDTH, HEIGHT)
    ui.regions["quests.details"] = panel
    local width = DETAILS_WIDTH - 28
    local heading = ui.CreateTextColumn(panel, 14, width)
    local column = ui.CreateTextColumn(panel, 14, width)
    local map = ui.CreateTextButton(panel, 14, HEIGHT - 22, L["Show on map"], function()
        ns.ShowVendorOnMap(selected.giver)
    end)
    local UpdateGoalButton = ui.CreateGoalButton(panel, 14, HEIGHT - 50)
    return function()
        map:SetShown(selected ~= nil and selected.giver ~= nil and selected.giver.map ~= nil)
        local isOpen = selected and (selected.kind == "marks" or selected.state ~= "done")
        UpdateGoalButton(isOpen and ns.CreateQuestGoal(selected) or nil)
        column.Begin(46)
        heading.Begin(10)
        if selected then
            local title, note = DETAILS[selected.kind](column, selected)
            heading.AddLine(title)
            heading.AddLine(ns.COLORS.muted:format(note))
            if heading.y > 46 then -- a title of two lines
                column.Begin(heading.y + 2)
                DETAILS[selected.kind](column, selected)
            end
        end
        heading.End()
        column.End()
    end
end

-- view: a key of VIEWS.
function ns.OpenQuests(view)
    ns.db.quests = ns.db.quests or {}
    ns.db.quests.view, selectedKey, offset, query = view, nil, 0, ""
    ns.OpenDashboard("quests")
end

-- Opens the page with a quest from ns.GetBattlegroundQuests.
function ns.OpenQuest(quest)
    ns.db.quests = ns.db.quests or {}
    ns.db.quests.view, selectedKey, offset, query = "battlegrounds", quest.key, 0, ""
    mustFind = true
    ns.OpenDashboard("quests")
end

-- The page -------------------------------------------------------------------------------------

function ns.pages.quests(page)
    ns.db.quests = ns.db.quests or { view = "field" }
    settings = ns.db.quests
    local function Reset()
        selectedKey, offset = nil, 0
        Update()
    end
    local function Search(text, key)
        query, selectedKey, offset = text, key, 0
        Update()
    end
    -- While a search is on, none of the views is lit; a click on one ends it and keeps the selected entry.
    local ShowViews, viewBox = ui.CreateChoice(page, MARGIN, BAR_Y, 24, VIEWS,
        function() return query == "" and settings.view end,
        function(key)
            settings.view = key
            if query ~= "" then
                query, offset, mustFind = "", 0, true
                Update()
            else
                Reset()
            end
        end)
    local ShowSearch, searchBox = ui.CreateSearchBox(page, 802, BAR_Y, 170, L["Search all three views"],
        function() return query end, Search, GetTerms, function(term) Search(term.label, term.key) end)
    local summary = ui.CreateText(page, "GameFontHighlightSmall", "LEFT", 0, 0)
    summary:SetPoint("LEFT", viewBox, "RIGHT", 14, 0)
    -- Two switches: violet means that these quests are shown.
    local ShowDone, doneBox = ui.CreateChoice(page, 620, BAR_Y, 24,
        { { key = true, label = L["Completed"],
            note = L["Shows what you have already completed. A search always shows it."] } },
        function() return not settings.hidesDone end,
        function()
            settings.hidesDone = not settings.hidesDone
            Update()
        end, true)
    local ShowLevels, levelBox = ui.CreateChoice(page, 0, 0, 24,
        { { key = true, label = L["All levels"], note = L["Shows the versions for other levels, too."] } },
        function() return settings.allLevels == true end,
        function()
            settings.allLevels = not settings.allLevels
            Reset()
        end, true)
    levelBox:ClearAllPoints()
    levelBox:SetPoint("RIGHT", doneBox, "LEFT", -8, 0)

    local panel = ui.CreatePanel(page, MARGIN, TOP, LIST_WIDTH, HEIGHT)
    ui.regions["quests.views"], ui.regions["quests.search"] = viewBox, searchBox
    ui.regions["quests.done"], ui.regions["quests.levels"] = doneBox, levelBox
    ui.regions["quests.list"] = panel
    local views = {}
    for key, layout in pairs(LAYOUTS) do
        views[key] = CreateView(panel, layout)
    end
    local UpdateDetails = CreateDetails(page)

    Update = function()
        local open = query ~= "" and "search" or settings.view
        for key, view in pairs(views) do
            view.frame:SetShown(key == open)
        end
        ShowViews()
        ShowDone()
        ShowLevels()
        ShowSearch()
        levelBox:SetShown(open == "battlegrounds" or open == "search")
        summary:SetText(views[open].Read())
        views[open].Show()
        UpdateDetails()
    end
    return { Update = Update, hasNoRanges = true }
end
