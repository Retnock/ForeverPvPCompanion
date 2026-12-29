-- The page "History" of the dashboard with two views. The numbers come from History.lua.
--   Calendar  every day of a season; the chosen days stand on the right, compared with others
--   Records   the best days, weeks and games, rows of wins and losses, duels and open world
-- The switches at the top right decide for both what counts. Day, Week and Season of the dashboard change nothing here.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui
local CreateText = ui.CreateText

local MARGIN, CONTENT = 18, 784
local BAR_Y, TOP, HEIGHT = 100, 118, 444
local SMALL = "GameFontHighlightSmall"
local ROW_HEIGHT = 19
local RED = ns.CreateShade("|cffff8060%s|r")

local VIEWS = {
    { key = "calendar", label = "Calendar", note = "Every day at a glance. Click on what you want to compare." },
    { key = "records", label = "Records", note = "Your best days, weeks and games." },
}
ns.Localize(VIEWS)
local MODES = {
    { key = "total", label = "Total", note = "The sum of all chosen days." },
    { key = "day", label = "Ø per day", note = "Counts only days with PvP, so a running week can be compared, too." },
}
ns.Localize(MODES)

local settings
local Update

-- Not saved: a new session begins with the current week.
local seasonIndex = 1
local offset = 0        -- weeks scrolled past
local chosen            -- sorted days; nil: the newest week of the season
local compared          -- sorted days the player chose to compare with; nil: what settings.compare says
local anchors = {}      -- the days clicked last, for Shift
local isPicking = false -- the next click chooses what to compare with

-- What counts: { [key of a source] = true }, never empty.
local function GetLit()
    return settings.sources
end

-- Numbers --------------------------------------------------------------------------------------

local function FormatSeconds(seconds)
    if seconds < 60 then
        return ("%ds"):format(seconds + 0.5)
    elseif seconds < 600 then
        return L["%dm %02ds"]:format(math.floor(seconds / 60), seconds % 60)
    end
    return ns.FormatDuration(seconds)
end

local function FormatPercent(value) return ("%d%%"):format(value) end

local function FormatLarge(value) return value < 10000 and ns.Format(value) or ns.FormatShort(value) end

local function FormatKills(blows, kills, deaths, divisor)
    if divisor == 0 then
        return "-"
    end
    local Format = divisor == 1 and ns.Format or ns.FormatAverage
    return ("%s / %s / %s"):format(Format(blows / divisor), Format(kills / divisor), Format(deaths / divisor))
end

local function GetRate(sum)
    return sum.ratedSeconds >= 60 and sum.ratedHonor * 3600 / sum.ratedSeconds or nil
end

local VALUES, GAMES_ONLY = {}, {}
for _, value in ipairs(ns.HISTORY_VALUES) do
    VALUES[value.key] = value
end
for _, bg in ipairs(ns.BATTLEGROUNDS) do
    GAMES_ONLY[bg.key] = true
end

-- The rows of the comparison, always in this order; those that nothing switched on has are left out.
-- Get(sum) returns a number or nil. isRate: never divided by days. better: 1 if more is better.
-- Show(sum) replaces the number by a text; the difference still comes from Get.
local ROWS = {
    { key = "record", label = "W/L", better = 1, isRate = true, sources = VALUES.record.sources,
        Format = FormatPercent, Show = function(sum) return ns.FormatRecord(sum.played, sum.won) end,
        Get = function(sum) return sum.played > 0 and math.floor(sum.won / sum.played * 100 + 0.5) or nil end },
    { key = "honor", label = "Honor", better = 1, sources = VALUES.honor.sources, Get = VALUES.honor.Get },
    { key = "honorRate", label = "Honor/h", better = 1, isRate = true, sources = GAMES_ONLY, Get = GetRate },
    { key = "rank", label = "Rank points", better = 1, sources = VALUES.rank.sources, Get = VALUES.rank.Get },
    { key = "marks", label = "Marks", better = 1, sources = GAMES_ONLY, Get = function(sum) return sum.marks end },
    { key = "time", label = "Time", sources = VALUES.time.sources, Get = VALUES.time.Get, Format = FormatSeconds },
    { key = "kills", label = "Honorable kills", better = 1, sources = VALUES.kills.sources, Get = VALUES.kills.Get },
}
ns.Localize(ROWS)

-- divisor: nil for the sum, a number of days for an average.
local function GetValue(row, sum, divisor)
    local value = row.Get(sum)
    if not value or row.isRate or not divisor then
        return value
    end
    return divisor > 0 and value / divisor or nil
end

local function FormatValue(row, sum, divisor)
    if row.Show then
        return row.Show(sum)
    end
    local value = GetValue(row, sum, divisor)
    return value and (row.Format or divisor and ns.FormatAverage or ns.Format)(value) or "-"
end

-- What the chosen days have more or less, green if that is better.
local function FormatDifference(row, sum, divisor, otherSum, otherDivisor)
    local a, b = GetValue(row, sum, divisor), GetValue(row, otherSum, otherDivisor)
    if not a or not b then
        return ""
    end
    local isWhole = row.isRate or not divisor or math.max(a, b) >= 10 -- decimals only where the values have them
    local Format = row.Format or isWhole and ns.Format or ns.FormatAverage
    if Format == FormatSeconds and math.max(a, b) >= 600 then -- seconds only where the values have them
        Format = ns.FormatDuration
    end
    local text = Format(math.abs(a - b))
    if not text:find("[1-9]") then
        return "0"
    end
    text = (a > b and "+" or "-") .. text
    local better = (a - b) * (row.better or 0)
    return better > 0 and ui.GREEN:format(text) or better < 0 and RED:format(text) or text
end

-- Choosing days --------------------------------------------------------------------------------

local function GetSeason() return ns.GetHistorySeasons()[seasonIndex] end

local function GetWeek(day, season)
    local first = math.floor(day / 7) * 7
    return ns.GetHistoryRow(math.max(first, season.first), math.min(first + 6, season.last))
end

local function GetChosen()
    local season = GetSeason()
    return chosen or GetWeek(season.last, season)
end

local function HasAll(list, wanted)
    local known = {}
    for _, day in ipairs(list) do
        known[day] = true
    end
    for _, day in ipairs(wanted) do
        if not known[day] then
            return false
        end
    end
    return true
end

-- With Ctrl the days are added, or taken away if all of them were there.
local function Combine(list, clicked)
    local isRemoving, known, result = HasAll(list, clicked), {}, {}
    for _, day in ipairs(list) do
        known[day] = true
    end
    for _, day in ipairs(clicked) do
        known[day] = not isRemoving or nil
    end
    for day in pairs(known) do
        result[#result + 1] = day
    end
    table.sort(result)
    return #result > 0 and result or nil
end

-- days: a single day, a week or all days of a weekday. The left button chooses them, the right one compares with them.
-- The same click again takes the choice back.
local function ClickDays(days, mouseButton)
    if #days == 0 then
        return
    end
    local side = (mouseButton == "RightButton" or isPicking) and "compared" or "chosen"
    local current = compared
    if side == "chosen" then
        current = GetChosen()
    end
    local result
    if IsShiftKeyDown() and anchors[side] then
        local anchor = anchors[side]
        result = ns.GetHistoryRow(math.min(anchor[1], days[1]), math.max(anchor[#anchor], days[#days]))
    else
        anchors[side] = days
        if IsControlKeyDown() then
            result = Combine(current or {}, days)
        elseif not (current and #current == #days and HasAll(current, days)) then
            result = days
        end
    end
    if side == "chosen" then
        chosen = result
    else
        compared = result
    end
    isPicking = false
    Update()
end

local function SetSeason(index)
    seasonIndex, offset, chosen, compared, anchors, isPicking = index, 0, nil, nil, {}, false
end

-- The calendar ---------------------------------------------------------------------------------

local WEEKS_SHOWN = 8
local LEFT_WIDTH = 392
local CELL_X, CELL_Y, STEP_X, STEP_Y, CELL_WIDTH, CELL_HEIGHT = 52, 80, 41, 40, 37, 34

local function FormatCell(value, sum)
    local amount = value.Get(sum)
    if amount <= 0 then
        return ns.COLORS.muted:format("-")
    end
    return value.Format and value.Format(amount, sum) or ns.FormatShort(amount)
end

-- Every value of some days in a tooltip.
local function AddValues(lit, days)
    local sum = ns.GetHistorySum(lit, days)
    for _, row in ipairs(ROWS) do
        if ns.HasHistorySource(row.sources, lit) then
            ui.AddTooltipValue(row.label, FormatValue(row, sum))
        end
    end
end

local function CreateCalendar(page, frame)
    local panel = ui.CreatePanel(frame, MARGIN, TOP, LEFT_WIDTH, HEIGHT)
    ui.regions["history.calendar"] = panel
    local ShowSeason = ui.CreateDropdown(page, panel, 104, 17, 94, function()
        local choices = {}
        for index, season in ipairs(ns.GetHistorySeasons()) do
            choices[index] = { key = index, label = season.label }
        end
        return choices
    end, function() return seasonIndex end, function(index)
        SetSeason(index)
        Update()
    end)
    local ShowValues = ui.CreateChoice(panel, 10, 44, 22, ns.HISTORY_VALUES,
        function() return ns.GetHistoryValue(settings.value, GetLit()).key end,
        function(key)
            settings.value = key
            Update()
        end, nil, function(key) return ns.HasHistorySource(VALUES[key].sources, GetLit()) end)

    local function GetFirst(row) -- first day of a week
        return (math.floor(GetSeason().last / 7) - offset - row + 1) * 7
    end
    local function CreateClickable(x, y, width, height, radius, getDays, getTitle)
        local button = CreateFrame("Button", nil, panel)
        button:SetSize(width, height)
        button:SetPoint("TOPLEFT", x, -y)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        ns.AddHover(button, radius)
        button:SetScript("OnClick", function(_, mouseButton) ClickDays(getDays(), mouseButton) end)
        ui.SetTooltip(button, function()
            ui.SetTooltipTitle(getTitle())
            AddValues(GetLit(), getDays())
        end)
        return button
    end

    -- In the corner of the table: everything at once.
    local corner = CreateClickable(5, 59, CELL_X - 8, 17, 3, function()
        local season = GetSeason()
        return ns.GetHistoryRow(season.first, season.last)
    end, function() return L["The whole "] .. ns.ToSentence(GetSeason().label) end)
    ui.CreateCaption(corner, SMALL, "CENTER", (CELL_X - 8) / 2, 8.5, "heading", L["Season"])

    local heads, cells, weeks = {}, {}, {}
    for weekday = 1, 7 do
        local x = CELL_X + (weekday - 1) * STEP_X
        local head = CreateClickable(x, 59, CELL_WIDTH, 17, 3, function()
            local season, days = GetSeason(), {}
            for day = season.first, season.last do
                if day % 7 == weekday - 1 then
                    days[#days + 1] = day
                end
            end
            return days
        end, function() return L["All %ss"]:format(ns.FormatDate("%A", ns.GetHistoryTime(weekday - 1))) end)
        heads[weekday] = CreateText(head, SMALL, "CENTER", CELL_WIDTH / 2, 8.5)
        for row = 1, WEEKS_SHOWN do
            local function GetNumber() return GetFirst(row) + weekday - 1 end
            local cell = CreateClickable(x, CELL_Y + (row - 1) * STEP_Y, CELL_WIDTH, CELL_HEIGHT, 3,
                function() return { GetNumber() } end,
                function() return ns.FormatDate("%A, %d %B", ns.GetHistoryTime(GetNumber())) end)
            local fill, edge = ns.CreateBox(cell, 3, "BACKGROUND", 0)
            local inner, thick = ns.CreateBox(cell, 3, "BORDER", 0) -- a second line, so that a choice is easy to see
            ns.SetTone(inner, "raise", 0)
            thick:ClearAllPoints()
            thick:SetPoint("TOPLEFT", -1, 1)
            thick:SetPoint("BOTTOMRIGHT", 1, -1)
            cells[#cells + 1] = { button = cell, fill = fill, edge = edge, thick = thick, GetNumber = GetNumber,
                text = CreateText(cell, SMALL, "CENTER", CELL_WIDTH / 2, CELL_HEIGHT / 2) }
        end
    end
    local sumX = CELL_X + 7 * STEP_X + 21
    ui.CreateCaption(panel, SMALL, "CENTER", sumX, 67.5, "heading", L["Week"])
    for row = 1, WEEKS_SHOWN do
        local y = CELL_Y + (row - 1) * STEP_Y + CELL_HEIGHT / 2
        local function GetDays() return GetWeek(GetFirst(row), GetSeason()) end
        local button = CreateClickable(5, y - 15, CELL_X - 8, 30, 3, GetDays, function()
            local first = GetFirst(row)
            return ns.FormatDates(ns.GetHistoryTime(first), ns.GetHistoryTime(first + 6))
        end)
        weeks[row] = { button = button, name = CreateText(button, SMALL, "CENTER", (CELL_X - 8) / 2, 9),
            date = CreateText(button, SMALL, "CENTER", (CELL_X - 8) / 2, 22),
            sum = CreateText(panel, SMALL, "CENTER", sumX, y), GetDays = GetDays, row = row }
    end

    local function CountWeeks()
        local season = GetSeason()
        return math.floor(season.last / 7) - math.floor(season.start / 7) + 1
    end
    local function Scroll(wanted)
        offset = math.max(0, math.min(wanted, CountWeeks() - WEEKS_SHOWN))
        Update()
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta) Scroll(offset - delta) end)
    local ShowScrollBar = ui.CreateScrollBar(panel, LEFT_WIDTH - 11, CELL_Y, WEEKS_SHOWN * STEP_Y - 6, WEEKS_SHOWN,
        CountWeeks, function() return offset end, Scroll)
    local hint = CreateText(panel, SMALL, "LEFT", 10, 413)
    ui.CreateCaption(panel, SMALL, "LEFT", 10, 429, "muted",
        L["Right-click = compare with this     Ctrl = one more     Shift = up to there"])

    return function(lit, value, days, others)
        local season = GetSeason()
        offset = math.max(0, math.min(offset, CountWeeks() - WEEKS_SHOWN))
        ShowSeason()
        ShowValues()
        local sums, highest = {}, 0
        for day = season.first, season.last do
            sums[day] = ns.GetHistorySum(lit, { day })
            highest = math.max(highest, value.Get(sums[day]))
        end
        local isChosen, isOther = {}, {}
        for _, day in ipairs(days) do
            isChosen[day] = true
        end
        for _, day in ipairs(others or {}) do
            isOther[day] = true
        end
        local selected = ns.style.selected
        for _, cell in ipairs(cells) do
            local day = cell.GetNumber()
            local sum = sums[day]
            local share = sum and highest > 0 and value.Get(sum) / highest or 0
            local color = isChosen[day] and ns.style.chartLine or isOther[day] and ns.style.chartBar
            cell.button:EnableMouse(sum ~= nil)
            cell.button:SetAlpha(sum and 1 or 0.35)
            cell.fill:SetVertexColor(selected[1] * 1.2, selected[2] * 1.2, selected[3] * 1.2, 0.12 + 0.8 * share)
            cell.thick:SetShown(sum ~= nil and color ~= nil and color ~= false)
            if sum and color then
                -- Lighter than the brightest day, so that the line is visible on every cell.
                local r, g, b = 0.5 + color[1] / 2, 0.5 + color[2] / 2, 0.5 + color[3] / 2
                if not isChosen[day] then
                    r, g, b = color[1], color[2], color[3]
                end
                cell.edge:SetVertexColor(r, g, b, 1)
                cell.thick:SetVertexColor(r, g, b, 1)
            else
                ns.SetTone(cell.edge, "raise", 0.06)
            end
            ns.SetBrightness(cell.text, 1, share > 0.85)
            cell.text:SetText(sum and FormatCell(value, sum) or "")
        end
        for weekday, text in ipairs(heads) do
            text:SetText(ns.COLORS.heading:format(ns.FormatDate("%a", ns.GetHistoryTime(weekday - 1))))
        end
        for _, week in ipairs(weeks) do
            local list = week.GetDays()
            local first = GetFirst(week.row)
            -- Weeks from before the installation belong to the season, but nothing is known about them.
            week.button:EnableMouse(#list > 0)
            local number = first / 7 - math.floor(season.start / 7) + 1 -- of the season, as the game counts them
            week.name:SetText(number > 0
                and ns.COLORS.heading:format(L["Week %d"]:format(number)) or "")
            week.date:SetText(number > 0 and ns.COLORS.muted:format(ns.FormatDate("%d %b", ns.GetHistoryTime(first)))
                or "")
            week.sum:SetText(#list > 0 and FormatCell(value, ns.GetHistorySum(lit, list)) or "")
        end
        ShowScrollBar()
        hint:SetText(isPicking and L["Now click on the day, week or weekday to compare with"]
            or ns.COLORS.muted:format(L["Click = a day, a week (left), a weekday (top) or the season"]))
    end
end

-- Tables and boxes -----------------------------------------------------------------------------

-- A table that begins anywhere. right: right edges of the columns after the name. Returns
-- function(y, head, list), y: middle of the head, which returns the y after the last row.
-- head and the entries of the list: { name, value, ... , onTooltip }.
local function CreateTable(panel, right)
    local width = right[#right] + 5
    local rows = {}
    local function GetRow(index)
        if not rows[index] then
            local holder = CreateFrame("Frame", nil, panel)
            holder:SetSize(width - 1, ROW_HEIGHT)
            local shade = holder:CreateTexture(nil, "BACKGROUND")
            shade:SetAllPoints()
            ns.SetTone(shade, "raise", 0.03, true)
            local row = { holder = holder, shade = shade, CreateText(holder, SMALL, "LEFT", 6, ROW_HEIGHT / 2) }
            for column, edge in ipairs(right) do
                row[column + 1] = CreateText(holder, SMALL, "RIGHT", edge - 6, ROW_HEIGHT / 2)
            end
            rows[index] = row
        end
        return rows[index]
    end
    return function(y, head, list)
        local count = head and #list + 1 or 0
        for index = 1, math.max(count, #rows) do
            local row = GetRow(index)
            row.holder:SetShown(index <= count)
            if index <= count then
                local entry = index == 1 and head or list[index - 1]
                row.holder:SetPoint("TOPLEFT", 6, -(y - ROW_HEIGHT / 2))
                row.shade:SetShown(index % 2 == 0)
                row[1]:SetText(ns.COLORS[index == 1 and "heading" or "label"]:format(entry[1]))
                for column = 2, #right + 1 do
                    local text = entry[column] or ""
                    row[column]:SetText(index == 1 and ns.COLORS.heading:format(text) or text)
                end
                if entry.onTooltip then
                    ui.SetTooltip(row.holder, entry.onTooltip)
                else
                    row.holder:EnableMouse(false)
                end
                y = y + ROW_HEIGHT
            end
        end
        return y
    end
end

local function GetClass(key) return ns.GetClassName(key) or L["Unknown"] end

local function GetPlayer(name) return name:match("^[^-]+") end

local function AddGameTooltip(match)
    local score, gains = match.score, match.gains
    ui.SetTooltipTitle(L[match.name])
    GameTooltip:AddLine(ns.FormatDate("%A, %d %b %H:%M", match.start), 1, 1, 1)
    local owner = ns.GetOwnerName(match)
    if owner then
        ui.AddTooltipValue(L["Character"], owner)
    end
    ui.AddTooltipValue(L["Time"], ns.FormatClock(match.finish - match.start))
    ui.AddTooltipValue(L["Honor"], ns.Format(gains.honor or 0))
    ui.AddTooltipValue(L["Rank points"], ns.Format(gains.rank or 0))
    if score then
        ui.AddTooltipValue("KB / HK / D",
            FormatKills(score.killingBlows or 0, score.honorableKills or 0, score.deaths or 0, 1))
    end
end

local function AddDuelTooltip(duel)
    ui.SetTooltipTitle(GetPlayer(duel.opponent))
    GameTooltip:AddLine(ns.FormatDate("%A, %d %b %H:%M", duel.finish), 1, 1, 1)
    local owner = ns.GetOwnerName(duel)
    if owner then
        ui.AddTooltipValue(L["Character"], owner)
    end
    ui.AddTooltipValue(L["Class"], GetClass(duel.class))
    if duel.seconds then
        ui.AddTooltipValue(L["Time"], ns.FormatClock(duel.seconds))
    end
end

-- Rows of W and L boxes. A game opens with a click, a duel has only a tooltip.
-- Returns function(y, groups), y: middle of the first row; groups: { label, list, isDuels }.
local function CreateBoxes(panel, x, right, bottom)
    local STEP, LINE = 16, 20
    local perLine = math.floor((right - x) / STEP)
    local pools = { game = {}, duel = {} }
    local labels, notes = {}, {}
    local function GetBox(kind, index)
        local pool = pools[kind]
        if not pool[index] then
            local Show, box = ui.CreateResultBox(panel, 0, kind == "game" and "Button" or nil)
            local state = {}
            ui.SetTooltip(box, function()
                (kind == "game" and AddGameTooltip or AddDuelTooltip)(state.entry)
            end)
            if kind == "game" then
                box:SetScript("OnClick", function() ns.OpenGame(state.entry) end)
            end
            pool[index] = { Show = Show, box = box, state = state }
        end
        return pool[index]
    end
    return function(y, groups)
        local used = { game = 0, duel = 0 }
        for index, group in ipairs(groups) do
            local rest = #groups - index -- the groups below need a line each
            local lines = math.max(1, math.floor((bottom - y) / LINE) - rest)
            local count = math.min(#group[2], lines * perLine)
            labels[index] = labels[index] or CreateText(panel, SMALL, "LEFT", 12, 0)
            notes[index] = notes[index] or CreateText(panel, SMALL, "LEFT", 12, 0)
            labels[index]:SetPoint("LEFT", panel, "TOPLEFT", 12, -y)
            labels[index]:SetText(ns.COLORS.label:format(group[1]))
            notes[index]:SetPoint("LEFT", panel, "TOPLEFT", 12, -(y + LINE - 4))
            notes[index]:SetText(count < #group[2] and ns.COLORS.muted:format(L["last "] .. count) or "")
            for position = 1, count do
                local kind = group.isDuels and "duel" or "game"
                used[kind] = used[kind] + 1
                local item = GetBox(kind, used[kind])
                item.state.entry = group[2][#group[2] - count + position]
                item.Show(item.state.entry.result)
                item.box:ClearAllPoints()
                item.box:SetPoint("LEFT", panel, "TOPLEFT", x + (position - 1) % perLine * STEP,
                    -(y + math.floor((position - 1) / perLine) * LINE))
            end
            y = y + math.max(1, math.ceil(count / perLine)) * LINE
        end
        for index = #groups + 1, #labels do
            labels[index]:SetText("")
            notes[index]:SetText("")
        end
        for kind, pool in pairs(pools) do
            for index, item in ipairs(pool) do
                item.box:SetShown(index <= used[kind])
            end
        end
        return y
    end
end

-- The chosen days ------------------------------------------------------------------------------

-- One row per switch that is on. divisor: days, or nil for sums.
local function GetSourceRows(lit, days, divisor)
    local rows, sums = {}, {}
    for _, source in ipairs(ns.HISTORY_SOURCES) do
        if lit[source.key] then
            sums[#sums + 1] = { source, ns.GetHistorySum({ [source.key] = true }, days) }
        end
    end
    local function FormatSum(amount)
        if amount <= 0 or divisor == 0 then
            return "-"
        end
        return divisor and ns.FormatAverage(amount / divisor) or ns.Format(amount)
    end
    for index, entry in ipairs(sums) do
        local source, sum = entry[1], entry[2]
        local rate = GetRate(sum)
        rows[index] = { source.label, ns.FormatRecord(sum.played, sum.won), FormatSum(sum.honor),
            rate and ns.Format(rate) or "-",
            FormatSum(sum.rep), sum.queued > 0 and ns.FormatQueue(sum.queue / sum.queued) or "-",
            source.bg and FormatKills(sum.kb, sum.hk, sum.deaths, sum.scored) or "-",
            onTooltip = function()
                ui.SetTooltipTitle(source.name or source.label)
                AddValues({ [source.key] = true }, days)
                if sum.scored > 0 then
                    ui.AddTooltipValue(L["Ø Damage"], FormatLarge(sum.damage / sum.scored))
                    ui.AddTooltipValue(L["Ø Healing"], FormatLarge(sum.healing / sum.scored))
                elseif source.key == "world" then
                    ui.AddTooltipValue("KB / HK / D", FormatKills(sum.world.kb, sum.world.hk, sum.world.death, 1))
                end
            end }
    end
    return rows
end

local function GetClassRows(sum, otherSum)
    local rows, keys = {}, {}
    for key in pairs(sum.classes) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
        local countA, countB = sum.classes[a].played, sum.classes[b].played
        return countA > countB or countA == countB and a < b
    end)
    for index, key in ipairs(keys) do
        local part, other = sum.classes[key], otherSum.classes[key]
        rows[index] = { GetClass(key), ns.FormatRecord(part.played, part.won),
            ns.COLORS.muted:format(other and ns.FormatRecord(other.played, other.won) or "-"),
            part.timed > 0 and ns.FormatClock(math.floor(part.seconds / part.timed + 0.5)) or "-" }
    end
    return rows
end

local function GetZoneRows(sum)
    local rows, maps = {}, {}
    for map in pairs(sum.zones) do
        maps[#maps + 1] = map
    end
    table.sort(maps, function(a, b)
        local countA, countB = sum.zones[a].hk, sum.zones[b].hk
        return countA > countB or countA == countB and a < b
    end)
    for index, map in ipairs(maps) do
        local info, zone = C_Map.GetMapInfo(map), sum.zones[map]
        rows[index] = { info and info.name or L["Unknown"], "", zone.hk > 0 and ns.Format(zone.hk) or "-",
            zone.death > 0 and ns.Format(zone.death) or "-" }
    end
    return rows
end

-- "Playerone 5x     Playertwo 3x"
local function GetFavorites(sum)
    local names, parts = {}, {}
    for name in pairs(sum.opponents) do
        names[#names + 1] = name
    end
    table.sort(names, function(a, b)
        local countA, countB = sum.opponents[a], sum.opponents[b]
        return countA > countB or countA == countB and a < b
    end)
    for index = 1, math.min(3, #names) do
        parts[index] = ("%s %dx"):format(GetPlayer(names[index]), sum.opponents[names[index]])
    end
    return table.concat(parts, "     ")
end

local MAX_ROWS = 10 -- of classes and zones

local function CreateDetails(page, frame)
    local WIDTH = CONTENT - LEFT_WIDTH - 8
    local RIGHT = WIDTH - 10
    local panel = ui.CreatePanel(frame, MARGIN + LEFT_WIDTH + 8, TOP, WIDTH, HEIGHT)
    ui.regions["history.details"] = panel
    local title = CreateText(panel, "GameFontHighlight", "LEFT", 12, 18)
    local subtitle = ns.CreateFontString(panel, SMALL)
    subtitle:SetPoint("LEFT", title, "RIGHT", 10, 0)
    local label = CreateFrame("Frame", nil, panel)
    label:SetPoint("LEFT", panel, "TOPLEFT", 12, -47)
    local labelText = CreateText(label, SMALL, "LEFT", 0, 10)
    ns.Paint(function() labelText:SetText(ns.COLORS.muted:format(L["Compared with"])) end)
    label:SetSize(labelText:GetStringWidth(), 20)
    ui.SetTooltip(label, function()
        ui.SetTooltipTitle(L["Compared with"])
        GameTooltip:AddLine(L["Average: all other days of the season with PvP, for as many days as you have chosen."],
            1, 1, 1, true)
        GameTooltip:AddLine(L["Or right-click on any day, week or weekday."], 1, 1, 1, true)
    end)

    local lit, days -- of the last update, for the dropdown
    local ShowCompare = ui.CreateDropdown(page, panel, 250, 47, 156, function()
        local choices = ns.GetHistoryComparisons(days, seasonIndex)
        if compared then
            choices[#choices + 1] = { key = "own", label = ns.FormatHistoryDays(compared) }
        end
        choices[#choices + 1] = { key = "pick", label = L["Choose in the calendar"] }
        return choices
    end, function()
        if isPicking then
            return "pick"
        elseif compared then
            return "own"
        end
        for _, choice in ipairs(ns.GetHistoryComparisons(days, seasonIndex)) do
            if choice.key == settings.compare then
                return choice.key
            end
        end
        return "average"
    end, function(key)
        isPicking = key == "pick"
        if key ~= "pick" and key ~= "own" then
            compared, settings.compare = nil, key
        end
        Update()
    end)
    local ShowModes, modes = ui.CreateChoice(panel, RIGHT, 47, 22, MODES, function() return settings.mode end,
        function(key)
            settings.mode = key
            Update()
        end, true)
    local ShowSummary = CreateTable(panel, { 196, 296, RIGHT })
    local ShowSources = CreateTable(panel, { 130, 170, 214, 249, 298, RIGHT })
    local ShowOthers = CreateTable(panel, { 206, 300, RIGHT })
    local ShowBoxes = CreateBoxes(panel, 66, RIGHT, HEIGHT - 10)
    local rule = panel:CreateTexture(nil, "BORDER")
    rule:SetSize(RIGHT - 12, 1)
    ns.SetTone(rule, "raise", 0.12, true)
    local favorites = CreateText(panel, SMALL, "LEFT", 12, 0)

    -- The boxes below the table: the games of one or two battlegrounds, of a single day, or the duels.
    local function GetGroups(sum)
        local groups, bgs = {}, {}
        for _, bg in ipairs(ns.BATTLEGROUNDS) do
            if lit[bg.key] then
                bgs[#bgs + 1] = bg
            end
        end
        if #bgs <= 2 then
            for _, bg in ipairs(bgs) do
                local group = { bg.key:upper(), ns.GetHistorySum({ [bg.key] = true }, days).matches }
                groups[#groups + 1] = #group[2] > 0 and group or nil
            end
        elseif #days == 1 and #sum.matches > 0 then
            groups[1] = { "BGs", sum.matches }
        end
        if lit.duels and #sum.duels > 0 and (#bgs == 0 or #days == 1) then
            groups[#groups + 1] = { L["Duels"], sum.duels, isDuels = true }
        end
        return groups
    end

    return function(newLit, newDays, others, name, isAverage)
        lit, days = newLit, newDays
        local isSeveral = #days > 1
        local heading = ns.FormatHistoryDays(days)
        local time = ns.GetHistoryTime(days[1])
        local dates = ns.FormatDates(time, ns.GetHistoryTime(days[#days]))
        title:SetText(isSeveral and heading or ns.FormatDate("%A %d %B", time))
        subtitle:SetText(heading == L["This week"] and ns.COLORS.muted:format(dates) or "")
        ShowCompare()
        modes:SetShown(isSeveral)
        ShowModes()

        local sum, otherSum = ns.GetHistorySum(lit, days), ns.GetHistorySum(lit, others)
        local isPerDay = isSeveral and settings.mode == "day"
        local divisor = isPerDay and sum.days or nil
        -- An average for as many days as are chosen, or for one.
        local otherDivisor = isPerDay and otherSum.days
            or isAverage and otherSum.days / math.max(1, sum.days) or nil
        local rows = {}
        for _, row in ipairs(ROWS) do
            if ns.HasHistorySource(row.sources, lit) then
                rows[#rows + 1] = { row.label, FormatValue(row, sum, divisor),
                    ns.COLORS.muted:format(FormatValue(row, otherSum, otherDivisor)),
                    FormatDifference(row, sum, divisor, otherSum, otherDivisor) }
            end
        end
        local y = ShowSummary(74, { "", heading, name, L["Difference"] }, rows)
        rule:SetPoint("TOPLEFT", 12, -(y + 2))
        y = y + 16

        local isOnlyDuels = lit.duels and next(lit) == "duels" and next(lit, "duels") == nil
        local isOnlyWorld = lit.world and next(lit) == "world" and next(lit, "world") == nil
        local head, list
        if isOnlyDuels then
            head, list = { L["Against"], "W/L", name, L["Ø Duration"] }, GetClassRows(sum, otherSum)
        elseif isOnlyWorld then
            head, list = { L["Zone"], "", L["Kills"], L["Deaths"] }, GetZoneRows(sum)
        end
        if list then
            for index = #list, MAX_ROWS + 1, -1 do
                list[index] = nil
            end
            if #list == 0 then
                list[1] = { L["Nothing recorded"] }
            end
            y = ShowOthers(y, head, list)
            ShowSources(y)
        else
            ShowOthers(y)
            y = ShowSources(y, { "", "W/L", L["Honor"], L["Honor/h"], L["Rep"], L["Ø Queue"], L["Ø KB / HK / D"] },
                GetSourceRows(lit, days, divisor))
        end
        local text = isOnlyDuels and GetFavorites(sum) or ""
        if text ~= "" then
            favorites:SetPoint("LEFT", panel, "TOPLEFT", 12, -(y + 4))
            text = ns.COLORS.label:format(L["Most often"]) .. "     " .. text
            y = y + 20
        end
        favorites:SetText(text)
        ShowBoxes(y + 6, GetGroups(sum))
    end
end

local function CreateCalendarView(page, frame)
    local ShowCalendar, ShowDetails = CreateCalendar(page, frame), CreateDetails(page, frame)
    return function(lit)
        local value, days = ns.GetHistoryValue(settings.value, lit), GetChosen()
        local others, name, isAverage
        if compared then
            others, name, isAverage = compared, ns.FormatHistoryDays(compared), false
        else
            others, name, isAverage = ns.GetHistoryComparison(settings.compare, days, seasonIndex, lit, value)
        end
        ShowCalendar(lit, value, days, not isAverage and others)
        ShowDetails(lit, days, others, name, isAverage)
    end
end

-- Records --------------------------------------------------------------------------------------

local MIN_GAMES = 5 -- before a W/L or an honor per hour counts as the best one

-- list: { label, value, note, onClick }; an entry without a value shows a dash.
local function CreateRecordBox(frame, x, y, width, height, valueRight)
    local panel = ui.CreatePanel(frame, x, y, width, height)
    local title = CreateText(panel, "GameFontNormal", "LEFT", 14, 17)
    local note = CreateText(panel, SMALL, "RIGHT", width - 14, 17)
    local rows = {}
    for index = 1, math.floor((height - 34) / 22) do
        local button = CreateFrame("Button", nil, panel)
        button:SetSize(width - 12, 22)
        button:SetPoint("TOPLEFT", 6, -(30 + (index - 1) * 22))
        if index % 2 == 1 then
            local shade = button:CreateTexture(nil, "BACKGROUND")
            shade:SetAllPoints()
            ns.SetTone(shade, "raise", 0.03, true)
        end
        rows[index] = { button = button, hover = ns.AddHover(button, 3),
            label = CreateText(button, SMALL, "LEFT", 8, 11),
            value = CreateText(button, SMALL, "RIGHT", valueRight, 11),
            note = CreateText(button, SMALL, "RIGHT", width - 20, 11) }
    end
    return function(name, list, explanation)
        title:SetText(ns.COLORS.heading:format(name)) -- the names in the rows are golden already
        note:SetText(ns.COLORS.muted:format(explanation or ""))
        for index, row in ipairs(rows) do
            local entry = list[index]
            row.button:SetShown(entry ~= nil)
            if entry then
                row.label:SetText(ns.COLORS.label:format(entry[1]))
                row.value:SetText(entry[2] or "-")
                row.note:SetText(ns.COLORS.muted:format(entry[2] and entry[3] or ""))
                local onClick = entry[2] and entry.onClick or nil
                row.button:EnableMouse(onClick ~= nil)
                row.button:SetScript("OnClick", onClick)
                row.hover:SetShown(onClick ~= nil)
            end
        end
    end
end

-- Shows days of a record in the calendar.
local function OpenDays(days)
    for index, season in ipairs(ns.GetHistorySeasons()) do
        if days[1] >= season.first and days[1] <= season.last then
            SetSeason(index)
            offset = math.max(0, math.floor(season.last / 7) - math.floor(days[1] / 7) - WEEKS_SHOWN + 1)
        end
    end
    chosen, settings.view = days, "calendar"
    Update()
end

-- parts: lists of days, sums: what they brought. The best one for every value.
local function GetBestDays(lit, parts, sums)
    local list = {}
    for _, row in ipairs(ROWS) do
        if ns.HasHistorySource(row.sources, lit) then
            local best, highest = nil, 0
            for index, sum in ipairs(sums) do
                local isEnough = not row.isRate or sum.played >= MIN_GAMES
                local amount = isEnough and row.Get(sum) or 0
                if amount > highest then
                    best, highest = index, amount
                end
            end
            list[#list + 1] = { row.label .. (row.isRate and "*" or ""), best and (row.Format or ns.Format)(highest),
                best and ns.FormatHistoryDays(parts[best]), onClick = function() OpenDays(parts[best]) end }
        end
    end
    return list
end

local function GetGameTime(match) return match.finish - match.start end

local GAME_RECORDS = {
    { "Honor", function(match) return match.gains.honor end },
    { "Killing blows", function(match) return match.score and match.score.killingBlows end },
    { "Honorable kills", function(match) return match.score and match.score.honorableKills end },
    { "Damage", function(match) return match.score and match.score.damageDone end, Format = FormatLarge },
    { "Healing", function(match) return match.score and match.score.healingDone end, Format = FormatLarge },
    { "Quickest win", function(match) return match.result == "win" and match.duration end, isLowest = true,
        Format = ns.FormatClock },
    { "Longest game", GetGameTime, Format = ns.FormatClock },
}
ns.Localize(GAME_RECORDS)

local function GetBestGames(matches)
    local list = {}
    for _, record in ipairs(GAME_RECORDS) do
        local best, value = nil, nil
        for _, match in ipairs(matches) do
            local amount = record[2](match)
            if amount and amount > 0 and (not value or record.isLowest and amount < value
                or not record.isLowest and amount > value) then
                best, value = match, amount
            end
        end
        local bg = best and ns.GetBattlegroundByName(best.name)
        list[#list + 1] = { record[1], best and (record.Format or ns.Format)(value),
            best and bg.key:upper() .. ", " .. ns.FormatDate("%d %b", best.start),
            onClick = function() ns.OpenGame(best) end }
    end
    return list
end

-- One row per battleground and one for duels: the longest rows of wins and losses, and the current one.
local function GetStreakRows(everything)
    local rows = {}
    local function Add(name, list, explanation)
        local wins, losses, current = ns.GetStreaks(list)
        local now = current.count > 0 and current.count .. " " .. (current.result == "win"
            and (current.count == 1 and L["win"] or L["wins"]) or current.count == 1 and L["loss"] or L["losses"])
                or "-"
        local function When(streak)
            local first, last = streak.first, streak.last
            return first and ns.FormatDates(first.start or first.finish, last.start or last.finish) or "-"
        end
        rows[#rows + 1] = { name, wins.count > 0 and tostring(wins.count) or "-",
            losses.count > 0 and tostring(losses.count) or "-", now, onTooltip = function()
                ui.SetTooltipTitle(name)
                ui.AddTooltipValue(L["Most wins"], When(wins))
                ui.AddTooltipValue(L["Most losses"], When(losses))
                ui.AddTooltipValue(L["Now, since"], When({ first = current.first, last = current.first }))
                if explanation then
                    GameTooltip:AddLine(ns.COLORS.muted:format(explanation), 1, 1, 1, true)
                end
            end }
    end
    Add(L["All BGs"], ns.GetHistorySum(GAMES_ONLY, everything).matches,
        L["In the order you played them: a loss in another battleground ends the row, "
            .. "so it can be shorter than below."])
    for _, source in ipairs(ns.HISTORY_SOURCES) do
        if source.bg then
            Add(source.label, ns.GetHistorySum({ [source.key] = true }, everything).matches)
        elseif source.key == "duels" then
            Add(L["Duels"], ns.GetHistorySum({ duels = true }, everything).duels)
        end
    end
    return rows
end

local function GetOtherRecords(everything)
    local list = {}
    do
        local sum, quickest, class = ns.GetHistorySum({ duels = true }, everything), nil, nil
        for _, duel in ipairs(sum.duels) do
            if duel.result == "win" and duel.seconds and (not quickest or duel.seconds < quickest.seconds) then
                quickest = duel
            end
        end
        for key, part in pairs(sum.classes) do
            if key ~= "?" and part.won > 0 and (not class or part.won > sum.classes[class].won) then
                class = key
            end
        end
        list[1] = { L["Quickest duel won"], quickest and ns.FormatClock(quickest.seconds),
            quickest and GetPlayer(quickest.opponent) .. ", " .. ns.FormatDate("%d %b", quickest.finish) }
        list[2] = { L["Most wins against"], class and tostring(sum.classes[class].won), class and GetClass(class) }
    end
    do
        local best, kills, zone = nil, 0, nil
        for _, day in ipairs(everything) do
            local count = ns.GetHistorySum({ world = true }, { day }).world.hk
            if count > kills then
                best, kills = day, count
            end
        end
        local zones = ns.GetHistorySum({ world = true }, everything).zones
        for map, count in pairs(zones) do
            zone = count.hk > (zone and zones[zone].hk or 0) and map or zone
        end
        local info = zone and C_Map.GetMapInfo(zone)
        list[#list + 1] = { L["World kills in a day"], best and ns.Format(kills), best
            and ns.FormatHistoryDays({ best }),
            onClick = function() OpenDays({ best }) end }
        list[#list + 1] = { L["World kills in a zone"], zone and ns.Format(zones[zone].hk), info and info.name or "" }
    end
    return list
end

local function CreateRecords(_, frame)
    local GAP, UPPER = 8, 192
    local third = (CONTENT - 2 * GAP) / 3
    local lowerTop, lower = TOP + UPPER + GAP, HEIGHT - UPPER - GAP
    local half = (CONTENT - GAP) / 2
    local ShowDays = CreateRecordBox(frame, MARGIN, TOP, third, UPPER, 156)
    local ShowWeeks = CreateRecordBox(frame, MARGIN + third + GAP, TOP, third, UPPER, 156)
    local ShowGames = CreateRecordBox(frame, MARGIN + 2 * (third + GAP), TOP, third, UPPER, 156)
    local streaks = ui.CreatePanel(frame, MARGIN, lowerTop, half, lower)
    ui.regions["history.records"], ui.regions["history.streaks"] = frame, streaks
    ui.CreateCaption(streaks, "GameFontNormal", "LEFT", 14, 17, "heading", L["In a row"])
    local ShowStreaks = CreateTable(streaks, { 180, 270, half - 12 })
    local ShowOthers = CreateRecordBox(frame, MARGIN + half + GAP, lowerTop, half, lower, 210)
    -- The switches decide what counts for the best days, weeks and games; the lower half is always complete.
    return function(lit)
        local seasons = ns.GetHistorySeasons()
        local everything = { first = seasons[#seasons].first, last = seasons[1].last }
        local all = ns.GetHistoryRow(everything.first, everything.last)
        local days, weeks, daySums, weekSums = {}, {}, {}, {}
        for index, day in ipairs(all) do
            days[index] = { day }
            daySums[index] = ns.GetHistorySum(lit, days[index])
        end
        for week = math.floor(everything.first / 7), math.floor(everything.last / 7) do
            weeks[#weeks + 1] = GetWeek(week * 7, everything)
            weekSums[#weeks] = ns.GetHistorySum(lit, weeks[#weeks])
        end
        local star = ns.HasHistorySource(VALUES.record.sources, lit) and L["* from %d games on"]:format(MIN_GAMES) or ""
        ShowDays(L["Best day"], GetBestDays(lit, days, daySums), star)
        ShowWeeks(L["Best week"], GetBestDays(lit, weeks, weekSums), star)
        ShowGames(L["Best game"], GetBestGames(ns.GetHistorySum(lit, all).matches))
        local rows = GetStreakRows(all)
        ShowStreaks(42, { "", L["Most wins"], L["Most losses"], L["Now"] }, rows)
        ShowOthers(L["Duels and open world"], GetOtherRecords(all))
    end
end

-- The page -------------------------------------------------------------------------------------

local CREATORS = { calendar = CreateCalendarView, records = CreateRecords }

local function LoadSettings()
    if not ns.db.history or ns.db.history.topics then -- topics: of the first version of the page, never published
        ns.db.history = {}
    end
    settings = ns.db.history
    settings.view = settings.view or "calendar"
    settings.value = settings.value or "record"
    settings.compare = settings.compare or "average"
    settings.mode = settings.mode or "day"
    if not settings.sources then
        settings.sources = {}
        for _, bg in ipairs(ns.BATTLEGROUNDS) do
            settings.sources[bg.key] = true
        end
    end
end

local shownForHelp -- the view the bubbles of Help.lua explain
local function GetView() return shownForHelp or settings.view end

-- view: "calendar" or "records", nil for the choice of the player.
function ns.SetHistoryHelpView(view)
    shownForHelp = view
end

function ns.pages.history(page)
    LoadSettings()
    local ShowViews, viewBox = ui.CreateChoice(page, MARGIN, BAR_Y, 22, VIEWS, GetView,
        function(key)
            settings.view, isPicking = key, false
            Update()
        end)
    ui.regions["history.views"], ui.regions["history.page"] = viewBox, page
    local ShowSwitches = ui.CreateSwitches(page, MARGIN + CONTENT, BAR_Y, ns.HISTORY_SOURCES,
        function(key) return GetLit()[key] == true end,
        function(key, isOnly)
            local lit = GetLit()
            if isOnly then
                settings.sources = { [key] = true }
            elseif not lit[key] then
                settings.sources[key] = true
            elseif next(lit, next(lit)) then -- the last one stays on
                settings.sources[key] = nil
            end
            Update()
        end, function()
            for _, source in ipairs(ns.HISTORY_SOURCES) do
                settings.sources[source.key] = true
            end
            Update()
        end)

    local views = {}
    Update = function()
        seasonIndex = math.min(seasonIndex, #ns.GetHistorySeasons())
        if not views[GetView()] then
            local frame = CreateFrame("Frame", nil, page)
            frame:SetAllPoints()
            views[GetView()] = { frame = frame, Update = CREATORS[GetView()](page, frame) }
        end
        for key, view in pairs(views) do
            view.frame:SetShown(key == GetView())
        end
        ShowViews()
        ShowSwitches()
        views[GetView()].Update(GetLit())
    end
    return {
        Update = function() Update() end,
        hasNoRanges = true,
        followsCharacter = true,
        GetFootnote = function() return L["Recorded since "] .. ns.FormatDate("%d %b %Y",
            ns.GetShownData().firstSeen) end,
    }
end
