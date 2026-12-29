-- The pages "Duels" and "Open world" of the dashboard. They are built alike and differ only in their cards, columns
-- and details: cards on top, which are also filters; below them the list, in groups that a click opens; next to it
-- the numbers of what the list shows, or the selected fight against all others with this player.
-- Clicks on a player or a zone fill the search field, so there is one place to see and to clear what is wanted.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui
local CreateText = ui.CreateText

local MARGIN, GAP = 18, 8
local SMALL = "GameFontHighlightSmall"
local CARD_TOP, CARD_HEIGHT = 92, 78
local LIST_TOP = CARD_TOP + CARD_HEIGHT + GAP
local LIST_WIDTH, LIST_HEIGHT = 498, 384
local DETAILS_WIDTH = 784 - LIST_WIDTH - GAP
local ROW_TOP, ROW_HEIGHT, ROW_COUNT = 72, 22, 14
local WHERE_X, VALUE_RIGHT, NOTE_RIGHT, RESULT_X = 246, 382, 454, 460 -- columns of the list
local HOT_SPOTS = 3

local GROUPS = {
    { key = "date", label = "Date", note = "Day: a plain list. Week: by day. Season: by week and day." },
    { key = "name", label = "Player", note = "One group per player, the most frequent first." },
    { key = "zone", label = "Zone", note = "One group per zone, the most frequent first." },
}
ns.Localize(GROUPS)

local function FormatClock(seconds) return seconds and ns.FormatClock(math.floor(seconds + 0.5)) or "-" end

local function FormatGain(honor) return honor > 0 and ns.FormatChange(honor, 0) or "-" end

local function FormatCount(count, one, many) return ns.Format(count) .. " " .. L[count == 1 and one or many] end

local function FormatStreak(streak, win, wins, loss, losses)
    if not streak.result then
        return "-"
    end
    local isWin = streak.result == "win"
    return FormatCount(streak.count, isWin and win or loss, isWin and wins or losses)
end

local function FormatKills(sum) return ("%d / %d / %d"):format(sum.blows, sum.won, sum.lost) end

local function FormatFights(sum)
    return FormatCount(sum.won, "kill", "kills") .. ", " .. FormatCount(sum.lost, "death", "deaths")
end

local function FormatWonAndLost(sum) return ns.FormatRecord(sum.count, sum.won) end

-- What the two pages differ in ----------------------------------------------------------------

local KINDS = {
    duels = {
        GetEntries = ns.GetDuels, one = "duel", many = "duels", all = "All duels",
        filters = { { key = "all", label = "All" }, { key = "win", label = "Wins" }, { key = "loss", label = "Losses" },
            { key = "fled", label = "Fled", note = "Duels in which one of you ran away." } },
        value = "Time", result = "W/L",
        FormatSum = FormatWonAndLost,
        FormatGroup = function(sum) return FormatCount(sum.count, "duel", "duels"), FormatWonAndLost(sum) end,
        FormatGroupValue = function(sum) return sum.average and ns.AVERAGE .. " " .. FormatClock(sum.average) or "" end,
        FormatValue = function(entry) return FormatClock(entry.seconds) end,
        FormatNote = function(entry) return entry.hasFled and L["fled"] or "" end,
        results = { win = "|cff40d080VICTORY|r", loss = "|cffff6050DEFEAT|r" },
    },
    world = {
        GetEntries = ns.GetFights, one = "fight", many = "fights", all = "All zones",
        filters = { { key = "all", label = "All" }, { key = "kill", label = "Kills" },
            { key = "death", label = "Deaths" } },
        value = "Honor", result = "Result",
        FormatSum = FormatKills,
        FormatGroup = function(sum) return FormatFights(sum), "" end,
        FormatGroupValue = function(sum) return FormatGain(sum.honor) end,
        FormatValue = function(entry) return entry.isWin and FormatGain(entry.honor or 0) or "-" end,
        FormatNote = function(entry) return entry.isBlow and "KB" or "" end,
        results = { kill = "|cff40d080KILL|r", death = "|cffff6050DEATH|r" },
    },
}
ns.Localize(KINDS)

local function AddEntryTooltip(kind, entry)
    ui.SetTooltipTitle(entry.name or L["Unknown player"])
    GameTooltip:AddLine(ns.FormatDate("%A, %d %b, %H:%M", entry.stamp), 1, 1, 1)
    local owner = ns.GetOwnerName(entry.record)
    if owner then
        ui.AddTooltipValue(L["Character"], owner)
    end
    if entry.class then
        ui.AddTooltipValue(L["Class"], (entry.level and L["Level "] .. entry.level .. " " or "")
            .. ui.GetClassName(entry.class))
    end
    ui.AddTooltipValue(L["Where"], entry.place and entry.place ~= entry.zone and entry.place .. ", " .. entry.zone
        or entry.zone)
    ui.AddTooltipValue(L[kind.value], kind.FormatValue(entry))
    if not entry.name then
        GameTooltip:AddLine(ns.COLORS.muted:format(L["The game does not always tell who it was."]))
    end
end

local function AddOpenTooltip(kind, entry)
    AddEntryTooltip(kind, entry)
    GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to open it in the list."]))
end

-- Details: rows below each other, made when they are needed ------------------------------------

local function CreateColumn(panel, width)
    local LEFT, LINE_HEIGHT = 12, 18
    local rows, rules, strips = {}, {}, {}
    local used = { rows = 0, rules = 0, strips = 0 }
    local column = { y = 0 }

    function column.Begin(y)
        column.y = y
        used.rows, used.rules, used.strips = 0, 0, 0
    end

    -- info: { left, middle, right, icon, onClick, onTooltip }, all optional.
    function column.AddRow(info)
        used.rows = used.rows + 1
        local row = rows[used.rows]
        if not row then
            row = CreateFrame("Button", nil, panel)
            row:SetSize(width + 8, LINE_HEIGHT)
            row.light = ns.AddHover(row, 3)
            row.icon = ui.CreateIcon(row, "LEFT", 4, LINE_HEIGHT / 2, 14)
            row.left = CreateText(row, SMALL, "LEFT", 4, LINE_HEIGHT / 2)
            row.middle = CreateText(row, SMALL, "RIGHT", width - 62, LINE_HEIGHT / 2)
            row.right = CreateText(row, SMALL, "RIGHT", width + 4, LINE_HEIGHT / 2)
            rows[used.rows] = row
        end
        row:SetPoint("TOPLEFT", LEFT - 4, -column.y)
        row.left:SetPoint("LEFT", row, "TOPLEFT", info.icon and 23 or 4, -LINE_HEIGHT / 2)
        row.icon:SetShown(info.icon ~= nil)
        if info.icon then
            row.icon:SetTexture(info.icon)
        end
        row.left:SetText(info.left or "")
        row.middle:SetText(info.middle or "")
        row.right:SetText(info.right or "")
        row:SetScript("OnClick", info.onClick)
        row.light:SetAlpha(info.onClick and 1 or 0)
        if info.onTooltip then
            ui.SetTooltip(row, info.onTooltip)
        else
            row:SetScript("OnEnter", nil)
            row:EnableMouse(info.onClick ~= nil)
        end
        row:SetShown(true)
        column.y = column.y + LINE_HEIGHT
    end

    function column.AddValue(label, value) column.AddRow({ left = ns.COLORS.label:format(label), right = value }) end

    -- A thin line and the titles of a table.
    function column.AddSection(title, middle, right, onClick, onTooltip)
        used.rules = used.rules + 1
        local rule = rules[used.rules]
        if not rule then
            rule = panel:CreateTexture(nil, "BORDER")
            rule:SetSize(width, 1)
            ns.SetTone(rule, "raise", 0.1, true)
            rules[used.rules] = rule
        end
        rule:SetPoint("TOPLEFT", LEFT, -(column.y + 4))
        rule:SetShown(true)
        column.y = column.y + 9
        column.AddRow({ left = ns.COLORS.heading:format(title), middle = middle and ns.COLORS.heading:format(middle),
            right = right, onClick = onClick, onTooltip = onTooltip })
    end

    -- The latest results as boxes; a click opens one.
    function column.AddResults(kind, entries, open)
        used.strips = used.strips + 1
        local strip = strips[used.strips]
        if not strip then
            strip = { row = CreateFrame("Frame", nil, panel), boxes = {} }
            strip.row:SetSize(width, LINE_HEIGHT)
            strips[used.strips] = strip
        end
        strip.row:SetPoint("TOPLEFT", LEFT, -column.y)
        strip.row:SetShown(true)
        ns.ShowResults(strip, 0, math.floor(width / 17), kind, entries, open)
        column.y = column.y + LINE_HEIGHT + 2
    end

    function column.End()
        for index = used.rows + 1, #rows do rows[index]:SetShown(false) end
        for index = used.rules + 1, #rules do rules[index]:SetShown(false) end
        for index = used.strips + 1, #strips do strips[index].row:SetShown(false) end
    end
    return column
end

-- strip: { row, boxes }. Shows at most count results from x on.
function ns.ShowResults(strip, x, count, kind, entries, open)
    for index = 1, math.max(math.min(count, #entries), #strip.boxes) do
        local state = strip.boxes[index]
        if not state then
            state = {}
            state.Show, state.box = ui.CreateResultBox(strip.row, x + (index - 1) * 17, "Button")
            state.box:SetScript("OnClick", function() state.open(state.entry) end)
            ui.SetTooltip(state.box, function() AddOpenTooltip(state.kind, state.entry) end)
            strip.boxes[index] = state
        end
        local entry = index <= count and entries[index] or nil
        state.entry, state.kind, state.open = entry, kind, open
        state.box:SetShown(entry ~= nil)
        if entry then
            state.Show(entry.result)
        end
    end
end

-- The page ------------------------------------------------------------------------------------

local function CreatePage(page, kindKey)
    local kind = KINDS[kindKey]
    ns.db[kindKey] = ns.db[kindKey] or {}
    local settings = ns.db[kindKey]
    settings.group = settings.group or "date"

    -- Not saved: a new session begins with everything.
    local filter, query = "all", ""
    local exact -- "name" or "zone": the search came from a click, so only this very player or zone is meant
    local class -- only duels: the selected card
    local selected -- the record of the selected entry
    local toggled = {} -- groups the player has opened or closed, by key
    local offset = 0
    local all, shown, items = {}, {}, {} -- entries of the range, those behind the details, rows of the list
    local Update

    local function Refresh()
        offset = 0
        Update()
    end

    local function Search(text, field)
        query, exact, selected = text, field, nil
        toggled = {}
        Refresh()
    end

    local function IsWanted(entry)
        if class and entry.class ~= class then
            return false
        elseif query == "" then
            return true
        elseif exact then
            return entry[exact] == query
        end
        local wanted = ns.ToLower(query)
        for _, field in ipairs({ "name", "zone", "place" }) do
            if entry[field] and ns.ToLower(entry[field]):find(wanted, 1, true) then
                return true
            end
        end
        return false
    end

    local function IsListed(entry)
        return filter == "all" or filter == "fled" and entry.hasFled or filter == entry.result
    end

    -- The only player among the entries, or nil.
    local function GetOnlyPlayer(entries)
        local first = entries[1]
        for _, entry in ipairs(entries) do
            if not entry.name or entry.name ~= first.name then
                return nil
            end
        end
        return first
    end

    -- Rows of the list ------------------------------------------------------------------------

    local function AddGroup(key, group, label, depth, isOpenAtFirst, addContent)
        local isOpen = toggled[key]
        if isOpen == nil then
            isOpen = isOpenAtFirst
        end
        items[#items + 1] = { key = key, label = label, depth = depth, isOpen = isOpen, entries = group.entries }
        if isOpen then
            addContent(group.entries)
        end
    end

    local function BuildItems(entries, range)
        items = {}
        local function AddEntries(format, x)
            return function(list)
                for _, entry in ipairs(list) do
                    items[#items + 1] = { entry = entry, when = ns.FormatDate(format, entry.stamp), x = x }
                end
            end
        end
        local function AddDays(depth, isNewest)
            return function(list)
                for index, day in ipairs(ns.GroupEntriesByTime(list, "day")) do
                    AddGroup("day:" .. day.key, day, day.label, depth, isNewest and index == 1,
                        AddEntries("%H:%M", 88))
                end
            end
        end
        if settings.group ~= "date" then
            local groups = ns.GroupEntries(entries, settings.group)
            for _, group in ipairs(groups) do
                local label = group.key
                if settings.group == "name" then
                    label = ui.FormatClass(group.entries[1].class, label)
                end
                AddGroup(settings.group .. ":" .. group.key, group, label, 0, #groups == 1,
                    AddEntries("%d %b, %H:%M", 122))
            end
        elseif range == "day" or query ~= "" and GetOnlyPlayer(entries) then
            AddEntries("%d %b, %H:%M", 122)(entries)
        elseif range == "week" then
            AddDays(0, true)(entries)
        else
            for index, week in ipairs(ns.GroupEntriesByTime(entries, "week")) do
                AddGroup("week:" .. week.key, week, week.label, 0, index == 1, AddDays(1, index == 1))
            end
        end
        offset = math.max(0, math.min(offset, #items - ROW_COUNT))
    end

    -- Opens an entry in the list, whatever hid it before.
    local function Open(entry)
        if not IsWanted(entry) then
            query, exact, class = "", nil, nil
        end
        if not IsListed(entry) then
            filter = "all"
        end
        selected = entry.record
        local day = ns.GetHistoryDayOf(entry.stamp)
        toggled["day:" .. day], toggled["week:" .. math.floor(day / 7)] = true, true
        toggled["name:" .. (entry.name or ns.UNKNOWN)], toggled["zone:" .. entry.zone] = true, true
        Update()
        for index, item in ipairs(items) do
            if item.entry and item.entry.record == selected
                and (index <= offset or index > offset + ROW_COUNT) then
                offset = index - math.floor(ROW_COUNT / 2)
                Update()
                return
            end
        end
    end

    -- Cards -----------------------------------------------------------------------------------

    local function PaintCard(fill, edge, isSelected)
        if isSelected then
            ns.SetTone(fill, "selected", 0.35)
            ns.SetTone(edge, "selected")
        else
            ns.SetTone(fill, "panel")
            ns.SetTone(edge, "panelEdge")
        end
    end

    local function CreateStrip(card, y)
        local row = CreateFrame("Frame", nil, card)
        row:SetSize(card:GetWidth(), 14)
        row:SetPoint("TOPLEFT", 0, -y)
        return { row = row, boxes = {} }
    end

    local function CreateClassCard(index, key)
        local width = (784 - 6 * (#ui.CLASSES - 1)) / #ui.CLASSES
        local card, edge, fill = ui.CreatePanel(page, MARGIN + (index - 1) * (width + 6), CARD_TOP, width, CARD_HEIGHT,
            nil, "Button")
        ui.regions[kindKey .. ".card" .. index] = card
        local icon = ui.CreateIcon(card, "LEFT", 7, 15, 17)
        icon:SetTexture(ui.GetClassIcon(key))
        local name = CreateText(card, SMALL, "LEFT", 28, 15)
        -- The German name is wider than the card.
        local label = key == "WARLOCK" and L["Warlock@card"] or ui.GetClassName(key)
        local record = CreateText(card, SMALL, "LEFT", 8, 38, 10)
        local strip = CreateStrip(card, 53)
        local sum
        card:SetScript("OnClick", function()
            class, selected = class ~= key and key or nil, nil
            Refresh()
        end)
        ui.SetTooltip(card, function()
            ui.SetTooltipTitle(ui.GetClassName(key))
            ui.AddTooltipValue("W/L", FormatWonAndLost(sum))
            ui.AddTooltipValue(L["Time  "] .. ns.AVERAGE, FormatClock(sum.average))
            GameTooltip:AddLine(ns.COLORS.muted:format(class == key and L["Click to show all classes."]
                or L["Click to show only this class."]))
        end)
        return function()
            local entries = ns.FilterEntries(all, function(entry) return entry.class == key end)
            sum = ns.GetEntrySum(entries)
            PaintCard(fill, edge, class == key)
            icon:SetDesaturated(#entries == 0)
            icon:SetAlpha(#entries == 0 and 0.4 or 1)
            name:SetText(#entries > 0 and ui.FormatClass(key, label) or ns.COLORS.muted:format(label))
            record:SetText(#entries > 0 and FormatWonAndLost(sum) or ns.COLORS.muted:format(L["no duels"]))
            ns.ShowResults(strip, 7, 4, kind, entries, Open)
        end
    end

    -- index 0: all zones, then the zones with the most fights.
    local function CreateZoneCard(index)
        local width = (784 - HOT_SPOTS * GAP) / (HOT_SPOTS + 1)
        local card, edge, fill = ui.CreatePanel(page, MARGIN + index * (width + GAP), CARD_TOP, width, CARD_HEIGHT, nil,
            "Button")
        ui.regions[kindKey .. ".card" .. index + 1] = card
        local name = CreateText(card, "GameFontNormal", "LEFT", 10, 15)
        local kills = CreateText(card, "GameFontHighlight", "LEFT", 10, 32, 13)
        local honor = CreateText(card, "GameFontHighlight", "RIGHT", width - 10, 32, 12)
        -- Below the values, so that both have the whole width of the card between them.
        local killsNote = CreateText(card, SMALL, "LEFT", 10, 46, 9)
        local honorNote = CreateText(card, SMALL, "RIGHT", width - 10, 46, 9)
        local strip = CreateStrip(card, 57)
        local zone, sum
        card:SetScript("OnClick", function()
            if zone and not (exact == "zone" and query == zone) then
                Search(zone, "zone")
            else
                Search("")
            end
        end)
        ui.SetTooltip(card, function()
            ui.SetTooltipTitle(zone or kind.all)
            ui.AddTooltipValue("KB / HK / D", FormatKills(sum))
            ui.AddTooltipValue(L["Honor"], FormatGain(sum.honor))
            if zone then
                GameTooltip:AddLine(
                    ns.COLORS.muted:format(L["One of the zones with the most fights in this time range."]))
            end
            GameTooltip:AddLine(ns.COLORS.muted:format(
                (not zone or exact == "zone" and query == zone) and L["Click to show all zones."]
                or L["Click to show only this zone."]))
        end)
        return function(_, spots)
            local spot = spots[index]
            zone = spot and spot.key
            local entries = index == 0 and all or spot and spot.entries or {}
            sum = ns.GetEntrySum(entries)
            card:EnableMouse(index == 0 or spot ~= nil)
            PaintCard(fill, edge, index == 0 and query == "" or spot ~= nil and exact == "zone" and query == zone)
            name:SetText((index == 0 or spot) and ns.COLORS.label:format(zone or kind.all)
                or ns.COLORS.muted:format(L["No other zone yet"]))
            kills:SetText(#entries > 0 and FormatKills(sum) or index == 0 and "-" or "")
            honor:SetText(#entries > 0 and FormatGain(sum.honor) or "")
            killsNote:SetText(#entries > 0 and ns.COLORS.label:format("KB / HK / D") or "")
            honorNote:SetText(#entries > 0 and ns.COLORS.label:format(L["Honor"]) or "")
            ns.ShowResults(strip, 9, 10, kind, entries, Open)
        end
    end

    -- The list --------------------------------------------------------------------------------

    local function CreateRow(panel, index)
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(LIST_WIDTH - 24, ROW_HEIGHT - 1)
        row:SetPoint("TOPLEFT", 8, -(ROW_TOP + (index - 1) * ROW_HEIGHT - ROW_HEIGHT / 2))
        local middle = (ROW_HEIGHT - 1) / 2
        local surface = row:CreateTexture(nil, "BACKGROUND")
        surface:SetAllPoints()
        local arrow = row:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture("Interface\\AddOns\\ForeverPvPCompanion\\Media\\Arrow")
        arrow:SetSize(8, 8)
        ns.Paint(function(style)
            arrow:SetVertexColor(style.ornament[1], style.ornament[2], style.ornament[3], 1)
        end)
        local label = CreateText(row, SMALL, "LEFT", 0, middle)
        local when = CreateText(row, SMALL, "LEFT", 0, middle)
        local icon = ui.CreateIcon(row, "LEFT", 0, middle, 15)
        local name = CreateText(row, SMALL, "LEFT", 0, middle)
        -- The row begins 8 to the right of the panel.
        local value = CreateText(row, SMALL, "RIGHT", VALUE_RIGHT - 8, middle)
        local note = CreateText(row, SMALL, "RIGHT", NOTE_RIGHT - 8, middle)
        local record = CreateText(row, SMALL, "RIGHT", RESULT_X + 14 - 8, middle)
        local ShowResult, box = ui.CreateResultBox(row, RESULT_X - 8)
        ns.AddHover(row, 3)
        local where = CreateFrame("Button", nil, row)
        where:SetPoint("LEFT", WHERE_X - 8 - 4, 0)
        local zone = CreateText(where, SMALL, "LEFT", 4, middle)
        ns.AddHover(where, 3)

        local item
        where:SetScript("OnClick", function() Search(item.entry.zone, "zone") end)
        ui.SetTooltip(where, function()
            ui.SetTooltipTitle(item.entry.zone)
            GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to show only this zone."]))
        end)
        row:SetScript("OnClick", function()
            if item.key then
                toggled[item.key] = not item.isOpen
            else
                selected = selected ~= item.entry.record and item.entry.record or nil
            end
            Update()
        end)
        row:SetScript("OnEnter", function()
            if item.entry then
                GameTooltip:SetOwner(row, "ANCHOR_TOP")
                AddEntryTooltip(kind, item.entry)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        return function()
            item = items[offset + index]
            row:SetShown(item ~= nil)
            if not item then
                return
            end
            local entry = item.entry
            local isGroup = entry == nil
            arrow:SetShown(isGroup)
            where:SetShown(not isGroup)
            box:SetShown(not isGroup)
            icon:SetShown(not isGroup)
            for _, text in ipairs({ when, name, note }) do
                text:SetShown(not isGroup)
            end
            label:SetShown(isGroup)
            record:SetShown(isGroup)
            if isGroup then
                local sum = ns.GetEntrySum(item.entries)
                local count, result = kind.FormatGroup(sum)
                local x = 8 + item.depth * 14
                if item.depth == 0 and settings.group == "date" and ns.GetDashboardRange() == "season" then
                    ns.SetTone(surface, "selected", 0.35, true)
                else
                    ns.SetTone(surface, "raise", 0.08, true)
                end
                arrow:SetPoint("LEFT", x, 0)
                arrow:SetRotation(item.isOpen and 0 or math.pi / 2)
                label:SetPoint("LEFT", row, "TOPLEFT", x + 14, -middle)
                label:SetText(ns.COLORS.label:format(item.label) .. "   " .. ns.COLORS.muted:format(count))
                value:SetText(kind.FormatGroupValue(sum))
                record:SetText(result)
                return
            end
            if entry.record == selected then
                ns.SetTone(surface, "selected", 0.55, true)
            else
                ns.SetTone(surface, "raise", (offset + index) % 2 == 0 and 0.03 or 0, true)
            end
            when:SetPoint("LEFT", row, "TOPLEFT", item.x == 88 and 38 or 12, -middle)
            when:SetText(item.when)
            icon:SetPoint("LEFT", row, "TOPLEFT", item.x - 8, -middle)
            icon:SetTexture(ui.GetClassIcon(entry.class))
            name:SetPoint("LEFT", row, "TOPLEFT", item.x + 12, -middle)
            name:SetText(entry.name and ui.FormatClass(entry.class, entry.name) or ns.COLORS.muted:format(L["unknown"]))
            zone:SetText(entry.zone)
            where:SetSize(math.min(zone:GetStringWidth() + 8, 112), ROW_HEIGHT - 1)
            value:SetText(kind.FormatValue(entry))
            note:SetText(ns.COLORS.muted:format(kind.FormatNote(entry)))
            ShowResult(entry.result)
        end
    end

    -- Only zones are suggested: a player is quickly typed, and there may be hundreds.
    local function GetZoneTerms()
        local terms = {}
        for _, group in ipairs(ns.GroupEntries(all, "zone")) do
            if group.key ~= ns.UNKNOWN then
                terms[#terms + 1] = { label = group.key, kind = L["Zone"], count = #group.entries }
            end
        end
        return terms
    end

    local function CreateList()
        local panel = ui.CreatePanel(page, MARGIN, LIST_TOP, LIST_WIDTH, LIST_HEIGHT)
        ui.regions[kindKey .. ".list"] = panel
        local updaters = {
            ui.CreateChoice(panel, 10, 19, 20, kind.filters, function() return filter end, function(key)
                filter = key
                Refresh()
            end),
        }
        updaters[2], ui.regions[kindKey .. ".search"] = ui.CreateSearchBox(panel, LIST_WIDTH - 14, 19, 170,
            L["Search player or zone"], function() return query end, function(text) Search(text) end, GetZoneTerms,
            function(term) Search(term.label, "zone") end)
        local groupBy = ui.CreateCaption(panel, SMALL, "LEFT", 14, 45, "muted", L["Group by@fights"])
        updaters[3], ui.regions[kindKey .. ".groups"] = ui.CreateChoice(panel,
            math.max(68, 14 + groupBy:GetStringWidth() + 7), 45, 18, GROUPS,
            function() return settings.group end, function(key)
                settings.group, toggled = key, {}
                Refresh()
            end)
        ui.CreateCaption(panel, SMALL, "LEFT", WHERE_X, 45, "heading", L["Where"])
        ui.CreateCaption(panel, SMALL, "RIGHT", VALUE_RIGHT, 45, "heading", L[kind.value])
        ui.CreateCaption(panel, SMALL, "RIGHT", RESULT_X + 14, 45, "heading", L[kind.result])
        for index = 1, ROW_COUNT do
            updaters[#updaters + 1] = CreateRow(panel, index)
        end
        updaters[#updaters + 1] = ui.CreateScrollBar(panel, LIST_WIDTH - 13, ROW_TOP - ROW_HEIGHT / 2,
            ROW_COUNT * ROW_HEIGHT, ROW_COUNT, function() return #items end, function() return offset end,
            function(wanted)
                offset = wanted
                Update()
            end)
        local empty = CreateText(panel, SMALL, "CENTER", LIST_WIDTH / 2, 130)
        panel:EnableMouseWheel(true)
        panel:SetScript("OnMouseWheel", function(_, delta)
            offset = offset - 3 * delta
            Update()
        end)
        return function()
            for _, update in ipairs(updaters) do
                update()
            end
            empty:SetText(#items > 0 and "" or ns.COLORS.muted:format(#all == 0
                and (kindKey == "duels" and L["No duels recorded in this time range."]
                    or L["No fights recorded in this time range."]) or L["Nothing found."]))
        end
    end

    -- Details ---------------------------------------------------------------------------------

    local function CreateDetails()
        local panel = ui.CreatePanel(page, MARGIN + LIST_WIDTH + GAP, LIST_TOP, DETAILS_WIDTH, LIST_HEIGHT)
        ui.regions[kindKey .. ".details"] = panel
        local RIGHT = DETAILS_WIDTH - 12
        local icon = ui.CreateIcon(panel, "LEFT", 12, 25, 30)
        local title = CreateText(panel, "GameFontHighlight", "LEFT", 12, 19, 14)
        local subtitle = CreateText(panel, SMALL, "LEFT", 50, 35)
        local result = CreateText(panel, "GameFontHighlight", "RIGHT", RIGHT, 19, 13)
        local when = CreateText(panel, SMALL, "RIGHT", RIGHT, 35)
        local footer = CreateText(panel, SMALL, "LEFT", 12, LIST_HEIGHT - 14)
        local column = CreateColumn(panel, DETAILS_WIDTH - 24)

        local function AddPlayers(entries, caption, count)
            local named = ns.FilterEntries(entries, function(entry) return entry.name ~= nil end)
            local groups = ns.GroupEntries(named, "name")
            if #groups == 0 then
                return
            end
            column.AddSection(caption)
            for index = 1, math.min(count, #groups) do
                local group = groups[index]
                local player = group.entries[1]
                column.AddRow({ icon = ui.GetClassIcon(player.class), left = ui.FormatClass(player.class, group.key),
                    right = kindKey == "duels" and FormatWonAndLost(ns.GetEntrySum(group.entries))
                        or FormatFights(ns.GetEntrySum(group.entries)),
                    onClick = function() Search(group.key, "name") end })
            end
        end

        -- Kills and deaths by "zone" or "class".
        local function AddTable(entries, field, caption, count)
            local groups = ns.GroupEntries(entries, field)
            if #groups == 0 then
                return
            end
            column.AddSection(caption, L["Kills"], ns.COLORS.heading:format(L["Deaths"]))
            for index = 1, math.min(count, #groups) do
                local group = groups[index]
                local sum, isClass = ns.GetEntrySum(group.entries), field == "class"
                column.AddRow({
                    icon = isClass and ui.GetClassIcon(group.key) or nil,
                    left = isClass and ui.FormatClass(group.key ~= ns.UNKNOWN and group.key or nil,
                        ui.GetClassName(group.key)) or group.key,
                    middle = ns.Format(sum.won), right = ns.Format(sum.lost),
                    onClick = not isClass and function() Search(group.key, "zone") end or nil,
                })
            end
        end

        local function AddRival(entry)
            local name = entry.name
            local against = ns.FilterEntries(all, function(other) return other.name == name end)
            local sum = ns.GetEntrySum(against)
            column.AddSection(L["Against "] .. name, nil,
                kindKey == "duels" and FormatWonAndLost(sum) or FormatFights(sum),
                function() Search(name, "name") end, function()
                    ui.SetTooltipTitle(name)
                    GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to list only this player."]))
                end)
            column.AddResults(kind, against, Open)
            if kindKey == "duels" then
                column.AddValue(L["Time  "] .. ns.AVERAGE, FormatClock(sum.average))
            else
                column.AddValue(L["Honor"], FormatGain(sum.honor))
            end
            column.AddValue(L["First met"], ns.FormatDate("%d %b, %H:%M", against[#against].stamp))
        end

        local function AddClass(entry)
            if not entry.class then
                return
            end
            local same = ns.FilterEntries(all, function(other) return other.class == entry.class end)
            local sum = ns.GetEntrySum(same)
            column.AddSection(L["Against class %s"]:format(ui.GetClassName(entry.class)), nil,
                kindKey == "duels" and FormatWonAndLost(sum) or FormatFights(sum))
            if kindKey == "duels" then
                column.AddValue(L["Time  "] .. ns.AVERAGE, FormatClock(sum.average))
            end
            column.AddValue(L["Players"], ns.Format(#ns.GroupEntries(
                ns.FilterEntries(same, function(other) return other.name ~= nil end), "name")))
        end

        local function ShowEntry(entry)
            column.Begin(50)
            local average = ns.GetEntrySum(all).average
            if kindKey == "duels" then
                column.AddValue(L["Time"], FormatClock(entry.seconds) .. (average and "  " .. ns.COLORS.muted:format(
                    ns.AVERAGE .. " " .. FormatClock(average)) or ""))
                column.AddValue(L["Fled"], entry.hasFled and (entry.isWin and L["your opponent"] or L["you"])
                    or L["nobody"])
            elseif entry.isWin then
                column.AddValue(L["Honor"], FormatGain(entry.honor or 0))
                column.AddValue(L["Killing blow"], entry.isBlow and L["yours"] or "-")
            end
            column.AddRow({ left = ns.COLORS.label:format(L["Where"]), right = entry.zone,
                onClick = function() Search(entry.zone, "zone") end })
            if entry.place and entry.place ~= entry.zone then
                column.AddRow({ right = ns.COLORS.muted:format(entry.place) })
            end
            if entry.name then
                AddRival(entry)
            end
            AddClass(entry)
        end

        local function ShowDuels(entries, player)
            local sum = ns.GetEntrySum(entries)
            column.AddResults(kind, entries, Open)
            column.AddValue(L["Time  "] .. ns.AVERAGE, FormatClock(sum.average))
            local quickest = sum.quickestEntry
            column.AddRow({ left = ns.COLORS.label:format(L["Quickest win"]), right = FormatClock(sum.quickest),
                onClick = quickest and function()
                    GameTooltip:Hide() -- another row takes its place
                    Open(quickest)
                end or nil,
                onTooltip = quickest and function() AddOpenTooltip(kind, quickest) end or nil })
            local oldestFirst = {}
            for index = #entries, 1, -1 do
                oldestFirst[#oldestFirst + 1] = entries[index]
            end
            local wins, losses, current = ns.GetStreaks(oldestFirst)
            column.AddValue(L["In a row now"], FormatStreak(current, "win", "wins", "loss", "losses"))
            column.AddValue(L["Longest row"], FormatCount(wins.count, "win", "wins") .. ", "
                .. FormatCount(losses.count, "loss", "losses"))
            column.AddValue(L["Fled"], FormatCount(sum.fledFrom, "opponent", "opponents") .. L[", you "]
                .. FormatCount(sum.fled, "time", "times"))
            if player then
                AddClass(player)
            else
                AddPlayers(entries, L["Most often against"], 7)
            end
        end

        local function ShowFights(entries, player)
            local sum = ns.GetEntrySum(entries)
            column.AddValue(L["Honor"], FormatGain(sum.honor))
            column.AddValue(L["Honor per kill  "] .. ns.AVERAGE,
                sum.won > 0 and ns.FormatAverage(sum.honor / sum.won) or "-")
            if player then
                column.AddResults(kind, entries, Open)
                AddTable(entries, "zone", L["Zone"], 6)
                AddClass(player)
            elseif exact == "zone" then
                AddPlayers(entries, L["Most often against"], 5)
                AddTable(entries, "class", L["Class"], 6)
            else
                AddTable(entries, "zone", L["Zone"], 5)
                AddTable(entries, "class", L["Class"], 7)
            end
        end

        return function()
            local entry
            for _, other in ipairs(all) do
                if other.record == selected then
                    entry = other
                end
            end
            local player = entry or query ~= "" and #shown > 0 and GetOnlyPlayer(shown) or nil
            local hasIcon = player ~= nil
            icon:SetShown(hasIcon)
            title:SetPoint("LEFT", panel, "TOPLEFT", hasIcon and 50 or 12, hasIcon and -19 or -25)
            result:SetPoint("RIGHT", panel, "TOPLEFT", RIGHT, hasIcon and -19 or -25)
            if player then
                icon:SetTexture(ui.GetClassIcon(player.class))
                title:SetText(player.name and ui.FormatClass(player.class, player.name)
                    or ns.COLORS.muted:format(L["Unknown player"]))
                subtitle:SetText(ns.COLORS.muted:format((player.level and L["Level "] .. player.level .. " " or "")
                    .. (player.class and ui.GetClassName(player.class) or L["Class unknown"])))
            else
                local name = query ~= "" and query or class and ui.GetClassName(class) or kind.all
                title:SetText(class and query == "" and ui.FormatClass(class, name) or name)
                subtitle:SetText("")
            end
            footer:SetText("")
            if entry then
                result:SetText(ns.ForWindow(L[kind.results[entry.result]]))
                when:SetText(ns.COLORS.muted:format(ns.FormatDate("%d %b, %H:%M", entry.stamp)))
                ShowEntry(entry)
            else
                result:SetText(#shown > 0 and kind.FormatSum(ns.GetEntrySum(shown)) or "-")
                when:SetText(player and ns.COLORS.muted:format(FormatCount(#shown, kind.one, kind.many)) or "")
                column.Begin(46)
                if #shown > 0 then
                    (kindKey == "duels" and ShowDuels or ShowFights)(shown, player)
                end
                if query == "" and not class and not ns.GetShownCharacterLabel() then -- known only of the own one
                    local first = ns.ReadStatistic(kindKey == "duels" and ns.STAT_DUELS_WON or ns.STAT_WORLD_KILLS) or 0
                    local second = ns.ReadStatistic(kindKey == "duels" and ns.STAT_DUELS_LOST
                        or ns.STAT_DEATHS_BY_PLAYERS) or 0
                    footer:SetText(ns.COLORS.muted:format(kindKey == "duels" and L["All duels of this character"]
                        or L["All fights of this character"]) .. "  "
                        .. (kindKey == "duels" and ns.FormatRecord(first + second, first)
                            or FormatFights({ won = first, lost = second })))
                end
            end
            column.End()
        end
    end

    local cards = {}
    if kindKey == "duels" then
        for index, key in ipairs(ui.CLASSES) do
            cards[index] = CreateClassCard(index, key)
        end
    else
        for index = 0, HOT_SPOTS do
            cards[#cards + 1] = CreateZoneCard(index)
        end
    end
    local ShowList, ShowDetails = CreateList(), CreateDetails()

    Update = function()
        local range = ns.GetDashboardRange()
        all = kind.GetEntries(range)
        shown = ns.FilterEntries(all, IsWanted)
        BuildItems(ns.FilterEntries(shown, IsListed), range)
        local spots = kindKey == "world" and ns.GroupEntries(all, "zone") or nil
        for _, update in ipairs(cards) do
            update(range, spots)
        end
        ShowList()
        ShowDetails()
    end
    return { Update = Update, followsCharacter = true }
end

function ns.pages.duels(page) return CreatePage(page, "duels") end

function ns.pages.world(page) return CreatePage(page, "world") end
