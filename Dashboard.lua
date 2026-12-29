-- The dashboard: a large window with pages. This file has the window itself and the overview: four tiles,
-- two charts, a preview of the goals and the last battlegrounds. Pages that do not exist yet are grey.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui
local CreateText, CreateCaption, CreateIcon = ui.CreateText, ui.CreateCaption, ui.CreateIcon
local SetTooltip, SetTooltipTitle, AddTooltipValue = ui.SetTooltip, ui.SetTooltipTitle, ui.AddTooltipValue

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local WIDTH, HEIGHT = 820, 588
local MARGIN, GAP = 18, 10
local CONTENT = WIDTH - 2 * MARGIN
local HALF = (CONTENT - GAP) / 2
local HEADER_LEFT = 98 -- right of the book
local MAX_STEPS = 26 -- weeks of a season
local MAX_GRID_LINES = 8
local GRID_LINE_GAP = 14 -- closer lines would make their labels overlap
local LAST_GAMES = 4
local SHOWN_GOALS = 3
local STRIP_WIDTH = 2 -- of the area below the rank line
local UPDATE_SECONDS = 5
local NORMAL_SCALE = 1.1 -- shown as 100 %

-- Pages with a key exist. ns.pages[key](page, settings) fills the frame of a page when it is first opened and
-- returns { Update = function(range), GetFootnote = optional function(range), also an indent,
-- hasNoRanges = true if the time range changes nothing there, followsCharacter = true if it can show the games of
-- other characters, see Characters.lua }.
local PAGES = {
    { key = "overview", label = "Overview" },
    { key = "goals", label = "Goals" },
    { key = "gear", label = "Gear" },
    { key = "quests", label = "Quests & Legacy" },
    { key = "battlegrounds", label = "Battlegrounds" },
    { key = "duels", label = "Duels" },
    { key = "world", label = "Open world" },
    { key = "history", label = "History" },
}
ns.Localize(PAGES)
ns.pages = {}
ns.DASHBOARD_PAGES = PAGES
ns.OPTIONS_PAGE = "options" -- behind the gear, not a tab
ns.GUIDE_PAGE = "guide" -- behind the question mark
ns.REPORT_PAGE = "report" -- behind the bug
ns.CHANGELOG_PAGE = "changelog" -- behind a right-click on the gear
local NO_TABS = {
    [ns.OPTIONS_PAGE] = true, [ns.GUIDE_PAGE] = true, [ns.REPORT_PAGE] = true, [ns.CHANGELOG_PAGE] = true,
}

-- The parts of the overview, row by row. Each can be switched off; the others of its row move together.
ns.OVERVIEW_PARTS = {
    { key = "rank", label = "Rank", row = 1 },
    { key = "honor", label = "Honor", row = 1 },
    { key = "record", label = "BG W/L", row = 1 },
    { key = "marks", label = "Marks", row = 1 },
    { key = "rankChart", label = "Chart: rank points", row = 2 },
    { key = "honorChart", label = "Chart: honor", row = 2 },
    { key = "goals", label = "Goals", row = 3 },
    { key = "lastGames", label = "Last battlegrounds", row = 3 },
}
ns.Localize(ns.OVERVIEW_PARTS)
ns.HONOR_CHARTS = { { key = "line", label = "Line" }, { key = "bars", label = "Bars" } }
ns.Localize(ns.HONOR_CHARTS)

local settings
local frame
local footnote
local FOOTNOTE_X, FOOTNOTE_Y = MARGIN + 2, HEIGHT - 14
ns.FOOTNOTE_X, ns.FOOTNOTE_Y = FOOTNOTE_X, FOOTNOTE_Y -- its left edge and middle
local overview -- the frame of the first page
local headerUpdaters = {} -- each shows its part of the header
local updaters = {} -- each shows its part of the overview for the selected range
local pages = {} -- by key: { frame, page = what ns.pages returned }
local openKey = "overview"
local lastTab = "overview" -- the page to return to from those that are no tabs
local parts = {} -- the panels of the overview, by key

-- key: of ns.OVERVIEW_PARTS, which also decides about the place.
local function CreatePanel(key, width, height, title)
    local panel = ui.CreatePanel(overview, 0, 0, width, height, title)
    parts[key], ui.regions["overview." .. key] = panel, panel
    return panel
end

local function IsTab(key) return not NO_TABS[key] end

local function IsPageShown(key)
    return key == "overview" or not IsTab(key) or ns.pages[key] ~= nil and not settings.hiddenPages[key]
end

-- ns.helpRange: what the bubbles of Help.lua need on a page, never saved.
function ns.GetDashboardRange() return ns.helpRange or settings.range end

local function Update()
    local range = ns.GetDashboardRange()
    for _, update in ipairs(headerUpdaters) do
        update(range)
    end
    local page = pages[openKey].page
    page.Update(range)
    local text, indent = nil, nil
    if page.GetFootnote then
        text, indent = page.GetFootnote(range)
    end
    footnote:SetPoint("LEFT", frame, "TOPLEFT", FOOTNOTE_X + (indent or 0), -FOOTNOTE_Y)
    text = text and ns.COLORS.muted:format(text)
    local character = page.followsCharacter and ns.GetShownCharacterLabel()
    if character then
        character = ns.FormatLabeled(L["Games of"], character)
        text = text and character .. "     " .. text or character
    end
    if ns.IsHelpExample() then
        text = ns.COLORS.link:format(L["Example values"])
    end
    footnote:SetText(text or "")
end

local function OpenPage(key)
    if not IsPageShown(key) then
        key = "overview"
    end
    ns.ShowOwnCharacterForNow(false)
    ns.CloseHelp()
    if IsTab(key) then
        settings.lastPage, lastTab = key, key
    end
    if not pages[key] then
        local pageFrame = CreateFrame("Frame", nil, frame)
        pageFrame:SetAllPoints()
        pages[key] = { frame = pageFrame, page = ns.pages[key](pageFrame, settings) }
    end
    openKey = key
    for other, page in pairs(pages) do
        page.frame:SetShown(other == key)
    end
    Update()
end

-- Header -------------------------------------------------------------------------------------

local function CreateTabs()
    local x
    headerUpdaters[#headerUpdaters + 1] = function() x = HEADER_LEFT end
    for _, page in ipairs(PAGES) do
        local button = CreateFrame("Button", nil, frame)
        local text = CreateText(button, "GameFontNormal", "LEFT", 0, 10)
        ns.RegisterText(text, false)
        text:SetText(page.label)
        local width = text:GetStringWidth()
        button:SetSize(width, 20)
        local line = button:CreateTexture(nil, "ARTWORK")
        line:SetPoint("BOTTOMLEFT", 0, -8)
        line:SetPoint("BOTTOMRIGHT", 0, -8)
        line:SetHeight(3)
        ns.Paint(function(style)
            line:SetColorTexture(style.ornament[1], style.ornament[2], style.ornament[3], 1)
        end)
        if page.key then
            button:SetScript("OnClick", function() OpenPage(page.key) end)
            ns.AddHover(button, 5, 8)
        else
            SetTooltip(button, function()
                SetTooltipTitle(page.label)
                GameTooltip:AddLine(ns.COLORS.muted:format(L["Planned"]))
            end)
        end
        headerUpdaters[#headerUpdaters + 1] = function()
            local isOpen = page.key == openKey
            local role = isOpen and ns.COLORS.heading or page.key and "%s" or ns.COLORS.muted
            text:SetText(role:format(page.label))
            line:SetShown(isOpen)
            local isShown = not page.key or IsPageShown(page.key)
            button:SetShown(isShown)
            if isShown then
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", x, -52)
                x = x + width + 26
            end
        end
    end
end

-- The time ranges side by side in one box, the same on every page; the tooltip explains when they begin and says so
-- where they change nothing. They always look the same, as mini view and summary may follow them.
local function CreateRanges()
    local RIGHT, TOP, BUTTON_HEIGHT = 122, 18, 24
    local holder = CreateFrame("Frame", nil, frame)
    ui.regions.ranges = holder
    local fill, edge = ns.CreateBox(holder, 5, "BACKGROUND", 0)
    ns.SetTone(fill, "well", 0.35)
    ns.SetTone(edge, "raise", 0.08)
    local x = 0
    for _, range in ipairs(ns.RANGES) do
        local button = CreateFrame("Button", nil, holder)
        local selection, selectionEdge = ns.CreateBox(button, 5, "BORDER", 0)
        ns.SetTone(selection, "selected")
        ns.SetTone(selectionEdge, "selectedEdge", 0.12)
        local text = ns.CreateFontString(button, "GameFontHighlight")
        text:SetPoint("CENTER")
        text:SetText(range.label .. "*") -- room for the star
        local width = text:GetStringWidth() + 26
        button:SetSize(width, BUTTON_HEIGHT)
        button:SetPoint("TOPLEFT", x, 0)
        x = x + width
        ns.AddHover(button, 5)
        button:SetScript("OnClick", function()
            ns.SetDashboardRange(range.key)
        end)
        SetTooltip(button, function()
            SetTooltipTitle(range.label)
            GameTooltip:AddLine(ns.GetRangeNote(range.key), 1, 1, 1, true)
            if ns.IsRangePartial(range.key) then
                GameTooltip:AddLine(ns.COLORS.muted:format(ns.GetStarNote()))
            end
            if pages[openKey].page.hasNoRanges then
                GameTooltip:AddLine(ns.COLORS.muted:format(L["Changes nothing on this page."]))
            end
        end)
        headerUpdaters[#headerUpdaters + 1] = function(selected)
            text:SetText(range.label .. ns.GetRangeStar(range.key))
            local isSelected = selected == range.key
            selection:SetShown(isSelected)
            selectionEdge:SetShown(isSelected)
            local brightness = isSelected and 1 or 0.65
            ns.SetBrightness(text, brightness, isSelected)
        end
    end
    holder:SetSize(x, BUTTON_HEIGHT)
    holder:SetPoint("TOPRIGHT", -RIGHT, -TOP)
end

local function CreateHeader()
    local book = frame:CreateTexture(nil, "OVERLAY")
    book:SetTexture(MEDIA .. "Book")
    book:SetSize(66, 66)
    book:SetPoint("TOPLEFT", 20, -11)

    local title = CreateText(frame, "GameFontNormal", "LEFT", HEADER_LEFT, 31)
    ns.SetTitleFont(title, 26)
    ns.Paint(function() title:SetText(ns.GetTitle()) end)

    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -80)
    line:SetPoint("TOPRIGHT", -1, -80)
    line:SetHeight(1)
    ns.Paint(function(style)
        local color = style.ringColor or style.windowEdge
        line:SetColorTexture(color[1], color[2], color[3], 1)
    end)

    CreateTabs()
    CreateRanges()
    local close = ns.AddButton(frame, {
        symbol = "Close", tooltip = L["Close"], onClick = function() frame:Hide() end,
    }, 18, 23)
    local gear = ns.AddButton(frame, {
        symbol = "Gear", tooltip = L["Options"], note = L["Left-click: options\nRight-click: changelog"],
        isActive = function() return openKey == ns.OPTIONS_PAGE or openKey == ns.CHANGELOG_PAGE end,
        onClick = function(_, mouseButton)
            local key = mouseButton == "RightButton" and ns.CHANGELOG_PAGE or ns.OPTIONS_PAGE
            OpenPage(openKey == key and lastTab or key)
        end,
    }, 42, 23)
    gear:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- A right-click explains the open page; options and guide have no bubbles.
    local help = ns.AddButton(frame, {
        symbol = "Help", tooltip = L["Guide"], note = L["Left-click opens it, right-click explains this page"],
        isActive = function() return openKey == ns.GUIDE_PAGE or ns.IsHelpOpen() end,
        onClick = function(_, mouseButton)
            if mouseButton == "RightButton" and ns.ToggleHelp(openKey) then
                return
            end
            OpenPage(openKey == ns.GUIDE_PAGE and lastTab or ns.GUIDE_PAGE)
        end,
    }, 66, 23)
    help:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local report = ns.AddButton(frame, {
        symbol = "Bug", tooltip = L["Report"], note = L["Report a bug or share an idea"],
        isActive = function() return openKey == ns.REPORT_PAGE end,
        onClick = function() OpenPage(openKey == ns.REPORT_PAGE and lastTab or ns.REPORT_PAGE) end,
    }, 90, 23)
    for _, button in ipairs({ close, gear, help, report }) do
        button:SetFrameLevel(frame:GetFrameLevel() + ns.HELP_LEVEL + 10) -- they work while a page is explained
    end
    headerUpdaters[#headerUpdaters + 1] = gear.ShowNormal
    headerUpdaters[#headerUpdaters + 1] = help.ShowNormal
    headerUpdaters[#headerUpdaters + 1] = report.ShowNormal
end

-- Tiles --------------------------------------------------------------------------------------

local TILE_WIDTH, TILE_HEIGHT = (CONTENT - 3 * GAP) / 4, 86

local function CreateTile(key, label)
    local tile = CreatePanel(key, TILE_WIDTH, TILE_HEIGHT)
    ui.CreateBoxTitle(tile, label)
    return tile
end

local function CreateRankTile()
    local tile = CreateTile("rank", L["Rank"])
    local forecast = CreateText(tile, "GameFontHighlightSmall", "RIGHT", TILE_WIDTH - 14, 17)
    local name = CreateText(tile, "GameFontHighlight", "LEFT", 14, 43, 22)
    local ShowBar = ns.CreateGainBar(tile, 14, -68, TILE_WIDTH - 28, 15, "GameFontHighlightSmall")
    updaters[#updaters + 1] = function(range)
        local info = ns.GetRankInfo()
        if not info then
            return
        end
        ui.FitText(name, ns.GetRankName(info.renownLevel), TILE_WIDTH - 28)
        if info.renownLevel >= info.maxLevel then
            forecast:SetText("")
            ShowBar({ fraction = 1, text = L["highest rank"], color = ns.style.rank })
            return
        end
        local text = ns.FormatRankForecast(info)
        forecast:SetText(text or "")
        local change = ns.GetRangeTotals(range).rank
        local gain = change and change[1] or 0
        local bar = ns.GetRankBar(info)
        if gain > 0 then
            bar.text = ("%s (%s)"):format(bar.text, ns.FormatChange(gain))
        end
        ShowBar(bar, info.renownLevelThreshold, gain)
    end
end

local function CreateHonorTile()
    local tile = CreateTile("honor", L["Honor"])
    local amount = CreateText(tile, "GameFontHighlight", "LEFT", 14, 43, 22)
    local details = CreateText(tile, "GameFontHighlightSmall", "LEFT", 14, 68)
    updaters[#updaters + 1] = function(range)
        amount:SetText(ns.Format(ns.char.last.honor or 0))
        local change = ns.GetRangeTotals(range).honor or {}
        local text = ns.FormatChange(change[1], change[2])
        local texts = { text ~= "" and text or nil }
        local rate = ns.GetHonorPerHour(range, ns.db.mini.honorRateBasis)
        texts[#texts + 1] = rate and ns.Format(rate) .. "/h" or nil
        details:SetText(table.concat(texts, "    "))
    end
end

local function CreateRecordTile()
    local tile = CreateTile("record", L["BG W/L"])
    local record = CreateText(tile, "GameFontHighlight", "LEFT", 14, 43, 22)
    local details = CreateText(tile, "GameFontHighlightSmall", "LEFT", 14, 68)
    updaters[#updaters + 1] = function(range)
        local played, won = ns.GetRecord(range)
        ui.FitText(record, ns.FormatRecord(played, won), TILE_WIDTH - 28)
        details:SetText(ns.FormatDuration(ns.GetBattlegroundTime(range))
            .. ns.COLORS.muted:format(L[" in battlegrounds"]))
    end
end

local function CreateMarksTile()
    local tile = CreateTile("marks", L["Marks"])
    local amounts = {}
    local width = (TILE_WIDTH - 28) / #ns.BATTLEGROUNDS
    for index, bg in ipairs(ns.BATTLEGROUNDS) do
        local x = 14 + (index - 0.5) * width
        CreateIcon(tile, "CENTER", x, 43, 24):SetTexture(C_Item.GetItemIconByID(bg.mark))
        amounts[index] = CreateText(tile, "GameFontHighlight", "CENTER", x, 68)
    end
    updaters[#updaters + 1] = function()
        for index, bg in ipairs(ns.BATTLEGROUNDS) do
            amounts[index]:SetText(ns.Format(ns.char.last["mark:" .. bg.key] or 0))
        end
    end
    SetTooltip(tile, function()
        local totals = ns.GetRangeTotals(settings.range)
        SetTooltipTitle(L["Marks   %s"]:format(ns.GetRangeLabel(settings.range)))
        for _, bg in ipairs(ns.BATTLEGROUNDS) do
            local change = totals["mark:" .. bg.key] or {}
            local text = ns.FormatChange(change[1], change[2])
            AddTooltipValue(L[bg.name], text ~= "" and text or "0")
        end
        GameTooltip:AddLine(ns.COLORS.muted:format(
            L["Gained and spent. You can hold %d of each."]:format(ns.MARK_CAP)))
    end)
end

-- Charts -------------------------------------------------------------------------------------

local CHART_HEIGHT = 216
local PLOT_LEFT, PLOT_TOP, PLOT_BOTTOM = 50, 44, 26

local STEP_NAMES = {
    hour = function(step) return L["%s to %s"]:format(date("%H:%M", step.start), date("%H:%M", step.finish)) end,
    day = function(step) return ns.FormatDate("%A, %d %b", step.start) end,
    week = function(step) return L["Week from "] .. ns.FormatDate("%d %b", step.start) end,
}

-- The label below a step, or nil to keep the axis readable.
local function GetStepLabel(steps, index, unit)
    if unit == "hour" then
        return (index - 1) % 4 == 0 and date("%H:%M", steps[index].start) or nil
    elseif unit == "day" and #steps <= 7 then
        return ns.FormatDate("%a", steps[index].start)
    end
    local every = unit == "day" and 7 or math.ceil(#steps / 6)
    return (index - 1) % every == 0 and ns.FormatDate("%d %b", steps[index].start) or nil
end

-- What both charts have in common: grid lines, labels and, below the mouse, a vertical line with a tooltip per step.
-- getTooltip(step) returns the text below the name of the step.
local function CreateChart(key, title, plotRight, getTooltip)
    local panel = CreatePanel(key, HALF, CHART_HEIGHT, title)
    local chart = {
        panel = panel,
        width = HALF - PLOT_LEFT - plotRight,
        height = CHART_HEIGHT - PLOT_TOP - PLOT_BOTTOM,
        subtitle = CreateText(panel, "GameFontHighlightSmall", "RIGHT", HALF - 14, 17),
    }
    chart.heights = {} -- by step: where the line of the chart is, above the bottom of the plot
    local grid, labels, areas = {}, {}, {}
    local marker = panel:CreateTexture(nil, "ARTWORK", nil, 2)
    marker:SetSize(1, chart.height)
    ns.SetTone(marker, "raise", 0.45, true)
    marker:SetShown(false)
    local point = CreateFrame("Frame", nil, panel)
    point:SetSize(9, 9)
    point:SetShown(false)
    local pointDot = point:CreateTexture(nil, "OVERLAY")
    pointDot:SetAllPoints()
    pointDot:SetTexture(MEDIA .. "Dot")
    for index = 1, MAX_GRID_LINES do
        local line = panel:CreateTexture(nil, "BORDER")
        line:SetSize(chart.width, 1)
        ns.SetTone(line, "raise", 0.08, true)
        grid[index] = {
            line = line,
            left = ns.CreateFontString(panel, "GameFontHighlightSmall"),
            right = ns.CreateFontString(panel, "GameFontHighlightSmall"),
        }
    end
    for index = 1, MAX_STEPS do
        labels[index] = ns.CreateFontString(panel, "GameFontHighlightSmall")
        local area = CreateFrame("Frame", nil, panel)
        area:EnableMouse(true)
        area:SetScript("OnEnter", function()
            local x, height = chart.GetX(index), chart.heights[index]
            marker:ClearAllPoints()
            marker:SetPoint("BOTTOM", panel, "BOTTOMLEFT", x, PLOT_BOTTOM)
            marker:SetShown(true)
            point:SetShown(height ~= nil)
            if height then
                point:ClearAllPoints()
                point:SetPoint("CENTER", panel, "BOTTOMLEFT", x, PLOT_BOTTOM + height)
            end
            GameTooltip:SetOwner(height and point or area, height and "ANCHOR_RIGHT" or "ANCHOR_TOP")
            SetTooltipTitle(STEP_NAMES[area.unit](area.step))
            GameTooltip:AddLine(getTooltip(area.step), 1, 1, 1)
            GameTooltip:Show()
        end)
        area:SetScript("OnLeave", function()
            marker:SetShown(false)
            point:SetShown(false)
            GameTooltip:Hide()
        end)
        areas[index] = area
    end

    -- Middle of a step, from the left edge of the panel.
    function chart.GetX(index)
        return PLOT_LEFT + (index - 0.5) * chart.width / #chart.steps
    end

    function chart.SetSteps(steps, unit)
        chart.steps = steps
        local stepWidth = chart.width / #steps
        for index = 1, MAX_STEPS do
            local step = steps[index]
            local label = step and GetStepLabel(steps, index, unit)
            labels[index]:SetText(label and ns.COLORS.muted:format(label) or "")
            areas[index]:SetShown(step ~= nil and step.start <= time())
            if step then
                labels[index]:ClearAllPoints()
                labels[index]:SetPoint("CENTER", panel, "BOTTOMLEFT", chart.GetX(index), PLOT_BOTTOM - 12)
                areas[index].step, areas[index].unit = step, unit
                areas[index]:ClearAllPoints()
                areas[index]:SetPoint("BOTTOMLEFT", PLOT_LEFT + (index - 1) * stepWidth, PLOT_BOTTOM)
                areas[index]:SetSize(stepWidth, chart.height)
            end
        end
    end

    -- lines: { y = pixels above the bottom of the plot, left = text, right = text }
    function chart.SetGrid(lines)
        for index, entry in ipairs(grid) do
            local content = lines[index]
            entry.line:SetShown(content ~= nil)
            entry.left:SetText(content and ns.COLORS.muted:format(content.left) or "")
            entry.right:SetText(content and content.right and ns.COLORS.label:format(content.right) or "")
            if content then
                local y = PLOT_BOTTOM + content.y
                entry.line:ClearAllPoints()
                entry.line:SetPoint("BOTTOMLEFT", PLOT_LEFT, y)
                entry.left:ClearAllPoints()
                entry.left:SetPoint("RIGHT", panel, "BOTTOMLEFT", PLOT_LEFT - 6, y)
                entry.right:ClearAllPoints()
                entry.right:SetPoint("LEFT", panel, "BOTTOMLEFT", PLOT_LEFT + chart.width + 6, y)
            end
        end
    end
    return chart
end

local function GetRankTotal(rank)
    return rank > 0 and C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, rank) or 0
end

-- From the rank below the lowest value to the one above the highest.
-- Returns both totals and a grid line per rank, as far as the labels have room.
local function GetRankScale(info, lowest, highest, height)
    local first, last = 0, nil
    for rank = 1, info.maxLevel do
        local total = GetRankTotal(rank)
        if total <= lowest then
            first = rank
        end
        if total > highest and not last then
            last = rank
        end
    end
    last = last or info.maxLevel
    first = math.min(first, last - 1)
    local low, high = GetRankTotal(first), GetRankTotal(last)
    local lines = {}
    for rank = last, first, -1 do -- the next rank matters most
        local total = GetRankTotal(rank)
        local y = (total - low) / (high - low) * height
        local previous = lines[#lines]
        if #lines < MAX_GRID_LINES and (not previous or previous.y - y >= GRID_LINE_GAP) then
            lines[#lines + 1] = { y = y, left = ns.Format(total), right = "R" .. rank }
        end
    end
    return low, high, lines
end

-- Draws a line with a shaded area below it. Returns function(steps, low, high, color): low and high are the
-- values at the bottom and at the top of the plot. Without steps the line is hidden.
local function CreateLine(chart)
    local panel = chart.panel
    local lines, strips = {}, {}
    for index = 1, MAX_STEPS do
        lines[index] = panel:CreateLine(nil, "ARTWORK")
        lines[index]:SetThickness(2)
    end
    -- The area is made of narrow strips; a texture cannot have a slanted edge.
    for index = 1, math.floor(chart.width / STRIP_WIDTH) do
        local strip = panel:CreateTexture(nil, "BORDER", nil, 2)
        strip:SetPoint("BOTTOMLEFT", PLOT_LEFT + (index - 1) * STRIP_WIDTH, PLOT_BOTTOM)
        strip:SetColorTexture(1, 1, 1, 1)
        strips[index] = strip
    end

    -- points: { x, y } from left to right, y above the bottom of the plot.
    local function ShowArea(points, color)
        local tallest = 1
        for _, point in ipairs(points) do
            tallest = math.max(tallest, point[2])
        end
        local segment = 1
        for index, strip in ipairs(strips) do
            local x = PLOT_LEFT + (index - 0.5) * STRIP_WIDTH
            while points[segment + 1] and points[segment + 1][1] < x do
                segment = segment + 1
            end
            local from, to = points[segment], points[segment + 1]
            local height = 0
            if from and to and x >= from[1] then
                height = from[2] + (to[2] - from[2]) * (x - from[1]) / (to[1] - from[1])
            end
            strip:SetShown(height >= 1)
            if height >= 1 then
                strip:SetSize(STRIP_WIDTH, height)
                strip:SetGradient("VERTICAL", CreateColor(color[1], color[2], color[3], 0),
                    CreateColor(color[1], color[2], color[3], 0.38 * height / tallest))
            end
        end
    end
    local dot = panel:CreateTexture(nil, "ARTWORK", nil, 1)
    dot:SetTexture(MEDIA .. "Dot")
    dot:SetSize(10, 10)
    local newest = ns.CreateFontString(panel, "GameFontHighlight")

    return function(steps, low, high, color)
        local points, value = {}, nil -- { x, y above the bottom of the plot }
        chart.heights = {}
        local function AddPoint(x, amount)
            local share = (amount - low) / (high - low)
            points[#points + 1] = { x, math.max(0, math.min(1, share)) * chart.height }
        end
        for index, step in ipairs(steps or {}) do
            if step.value then
                if #points == 0 then -- the line starts with the value before the first step
                    AddPoint(PLOT_LEFT + (index - 1) * chart.width / #steps, step.before)
                end
                AddPoint(chart.GetX(index), step.value)
                chart.heights[index] = points[#points][2]
                value = step.value
            end
        end
        for index, line in ipairs(lines) do
            local from, to = points[index], points[index + 1]
            line:SetShown(to ~= nil)
            if to then
                line:SetColorTexture(color[1], color[2], color[3], 1)
                line:SetStartPoint("BOTTOMLEFT", panel, from[1], PLOT_BOTTOM + from[2])
                line:SetEndPoint("BOTTOMLEFT", panel, to[1], PLOT_BOTTOM + to[2])
            end
        end
        ShowArea(points, color)
        local last = points[#points]
        dot:SetShown(last ~= nil)
        newest:SetText(last and ns.Format(value) or "")
        if last then
            local x, y = last[1], PLOT_BOTTOM + last[2]
            dot:SetVertexColor(color[1], color[2], color[3])
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", panel, "BOTTOMLEFT", x, y)
            newest:ClearAllPoints()
            local isHigh = y > PLOT_BOTTOM + chart.height - 24
            newest:SetPoint("CENTER", panel, "BOTTOMLEFT", x, y + (isHigh and -14 or 14))
        end
    end
end

-- The tooltip of a step in a line: the value at its end and what changed.
local function GetStepText(step)
    if not step.value then
        return L["not recorded yet"]
    end
    local change = ns.FormatChange(step.gained, step.spent)
    return ns.Format(step.value) .. (change ~= "" and (" (%s)"):format(change) or "")
end

local function CreateRankChart()
    local chart = CreateChart("rankChart", L["Rank points"], 40, GetStepText)
    local ShowLine = CreateLine(chart)

    updaters[#updaters + 1] = function(range)
        local info = ns.GetRankInfo()
        if not info or not ns.char.last.rank then
            return
        end
        local steps, unit = ns.GetSteps(range)
        ns.AddStepValues(steps, "rank")
        chart.SetSteps(steps, unit)
        chart.subtitle:SetText(info.currentWeekProgressiveMaxLevel < info.maxLevel and
            ns.FormatLabeled(L["Weekly cap"], L["Rank "] .. info.currentWeekProgressiveMaxLevel) or "")

        local lowest, highest = ns.char.last.rank, ns.char.last.rank
        for _, step in ipairs(steps) do
            lowest = math.min(lowest, step.value and step.before or lowest)
            highest = math.max(highest, step.value or highest)
        end
        local low, high, gridLines = GetRankScale(info, lowest, highest, chart.height)
        chart.SetGrid(gridLines)
        ShowLine(steps, low, high, ns.style.chartLine)
    end
end

-- A round number for the top of the scale and the distance of the grid lines.
local function GetHonorScale(highest)
    local size = 10 ^ math.floor(math.log10(math.max(100, highest)))
    for _, factor in ipairs({ 0.25, 0.5, 1, 2, 2.5 }) do
        local distance = size * factor
        if highest <= distance * 4 then
            return math.max(1, math.ceil(highest / distance)) * distance, distance
        end
    end
end

-- The choice in the chart decides: a line of the honor the player has, or bars of what was gained.
local function CreateHonorChart()
    local chart = CreateChart("honorChart", nil, 30, function(step)
        if settings.honorChart == "bars" then
            return ns.Format(step.gained)
        end
        return GetStepText(step)
    end)
    local panel = chart.panel
    local title = CreateText(panel, "GameFontNormal", "LEFT", 14, 17)
    local ShowLine = CreateLine(chart)
    local ShowChoice = ui.CreateChoice(panel, HALF - 12, 17, 18, ns.HONOR_CHARTS,
        function() return settings.honorChart end,
        function(key)
            settings.honorChart = key
            Update()
        end, true)
    local bars, amounts = {}, {}
    for index = 1, MAX_STEPS do
        bars[index] = panel:CreateTexture(nil, "ARTWORK")
        amounts[index] = ns.CreateFontString(panel, "GameFontHighlightSmall")
    end

    local function ShowBars(steps, top)
        local best, newest = 1, nil
        for index, step in ipairs(steps) do
            if step.gained > steps[best].gained then
                best = index
            end
            newest = step.gained > 0 and index or newest
        end
        local color = ns.style.chartBar
        local width = math.min(24, math.floor(chart.width / #steps) - 2)
        for index = 1, MAX_STEPS do
            local gained = top and steps[index] and steps[index].gained or 0
            bars[index]:SetShown(gained > 0)
            -- Only the best and the newest get a number; the others have it in their tooltip.
            local hasNumber = gained > 0 and (index == best or index == newest and
                math.abs(index - best) * chart.width / #steps >= 30)
            amounts[index]:SetText(hasNumber and ns.Format(gained) or "")
            if gained > 0 then
                local height = gained / top * chart.height
                ns.SetGradient(bars[index], color[1], color[2], color[3], 0.5)
                bars[index]:SetSize(width, math.max(1, height))
                bars[index]:ClearAllPoints()
                bars[index]:SetPoint("BOTTOM", panel, "BOTTOMLEFT", chart.GetX(index), PLOT_BOTTOM)
                amounts[index]:ClearAllPoints()
                amounts[index]:SetPoint("BOTTOM", panel, "BOTTOMLEFT", chart.GetX(index), PLOT_BOTTOM + height + 2)
            end
        end
    end

    updaters[#updaters + 1] = function(range)
        ShowChoice()
        local isLine = settings.honorChart ~= "bars"
        local steps, unit = ns.GetSteps(range)
        ns.AddStepValues(steps, "honor")
        chart.SetSteps(steps, unit)
        title:SetText(isLine and ns.FormatBoxTitle(L["Honor"])
            or ns.FormatBoxTitle(L["Honor gained"]) .. "  " .. ns.COLORS.muted:format(L["per "] .. L[unit]))

        local highest = 0
        for _, step in ipairs(steps) do
            if isLine then
                highest = math.max(highest, step.value or 0, step.value and step.before or 0)
            else
                highest = math.max(highest, step.gained)
            end
        end
        local top, distance = GetHonorScale(highest)
        local gridLines = {}
        for value = 0, top, distance do
            gridLines[#gridLines + 1] = { y = value / top * chart.height, left = ns.Format(value) }
        end
        local info = C_CurrencyInfo.GetCurrencyInfo(ns.HONOR_CURRENCY_ID)
        local cap = info and not ns.IsSecret(info.maxQuantity) and info.maxQuantity or 0
        if isLine and cap > 0 and cap <= top then -- only when the player gets close
            gridLines[#gridLines + 1] = { y = cap / top * chart.height, left = "", right = L["cap"] }
        end
        chart.SetGrid(gridLines)
        ShowLine(isLine and steps or nil, 0, top, ns.style.chartBar)
        ShowBars(steps, not isLine and top or nil)
    end
end

-- Bottom row ---------------------------------------------------------------------------------

local BOTTOM_HEIGHT = 148

-- The first goals: name and forecast, below them the bar of the slowest step. A click opens the goal on its page.
local function CreateGoals()
    local panel = CreatePanel("goals", HALF, BOTTOM_HEIGHT, L["Goals"])
    local count = CreateText(panel, "GameFontHighlightSmall", "RIGHT", HALF - 14, 17)
    local rows = {}
    for index = 1, SHOWN_GOALS do
        local y = 49 + (index - 1) * 37 -- the middle
        local area = CreateFrame("Button", nil, panel)
        area:SetPoint("TOPLEFT", 6, -(y - 18))
        area:SetSize(HALF - 12, 36)
        area:SetScript("OnClick", function()
            if IsPageShown("goals") then
                ns.OpenGoals(area.key)
            end
        end)
        local name = CreateText(area, "GameFontHighlightSmall", "LEFT", 46, 9)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        rows[index] = {
            area = area, name = name, hover = ns.AddHover(area, 3),
            ShowPicture = ui.CreatePicture(area, 8, 18, 30),
            ShowBar = ns.CreateGainBar(area, 46, -26, HALF - 66, 14, "GameFontHighlightSmall"),
            forecast = CreateText(area, "GameFontHighlightSmall", "RIGHT", HALF - 20, 9),
        }
    end
    local empty = CreateText(panel, "GameFontHighlight", "CENTER", HALF / 2, 66)
    local new = ui.CreateTextButton(panel, 0, 0, L["+ New goal"], function() ns.OpenGoals() end, true)
    new:ClearAllPoints()
    new:SetPoint("CENTER", panel, "TOPLEFT", HALF / 2, -94)
    updaters[#updaters + 1] = function()
        local goals = ns.GetGoals()
        count:SetText(#goals > SHOWN_GOALS and ns.COLORS.muted:format(L["%d of %d"]:format(SHOWN_GOALS, #goals)) or "")
        for index, row in ipairs(rows) do
            local entry = goals[index]
            row.area:SetShown(entry ~= nil)
            row.hover:SetShown(IsPageShown("goals")) -- otherwise a click does nothing
            if entry then
                row.area.key = entry.key
                row.ShowPicture(entry)
                row.ShowBar(ns.GetGoalBar(entry))
                row.forecast:SetText(ns.FormatGoalForecast(entry))
                row.name:SetText(entry.name)
                row.name:SetWidth(HALF - 20 - 46 - 8 - row.forecast:GetStringWidth())
            end
        end
        empty:SetText(#goals == 0 and ns.COLORS.muted:format(L["No goals yet. What do you play for?"]) or "")
        new:SetShown(#goals == 0 and IsPageShown("goals"))
    end
end

local function CreateLastGames()
    local panel = CreatePanel("lastGames", HALF, BOTTOM_HEIGHT, L["Last battlegrounds"])
    -- Right edges of the columns.
    local WHEN, TIME, HONOR, KILLS = 130, HALF - 143, HALF - 91, HALF - 14
    for x, title in pairs({ [TIME] = L["Time"], [HONOR] = L["Honor"], [KILLS] = "KB / HK / D" }) do
        CreateCaption(panel, "GameFontHighlightSmall", "RIGHT", x, 17, "heading", title)
    end
    local rows = {}
    for index = 1, LAST_GAMES do
        local y = 39 + (index - 1) * 22
        local area = CreateFrame("Button", nil, panel)
        area:SetPoint("TOPLEFT", 6, -(y - 10))
        area:SetSize(HALF - 12, 20)
        if index % 2 == 1 then
            local shade = area:CreateTexture(nil, "BACKGROUND")
            shade:SetAllPoints()
            ns.SetTone(shade, "raise", 0.035, true)
        end
        SetTooltip(area, function()
            local match = area.match
            SetTooltipTitle(L[match.name])
            GameTooltip:AddLine(ns.COLORS.muted:format(ns.FormatDate("%A, %d %b, %H:%M", match.start)))
            local bg = ns.GetBattlegroundByName(match.name)
            local function Add(label, key)
                local gain = match.gains[key] or 0
                AddTooltipValue(label, gain > 0 and ns.FormatChange(gain) or "0")
            end
            Add(L["Honor"], "honor")
            Add(L["Rank points"], "rank")
            if bg then
                Add(L["Marks"], "mark:" .. bg.key)
                Add(L["Rep"], "rep:" .. bg.key)
            end
            if match.callToArms then
                GameTooltip:AddLine(L["Call to Arms"], 1, 1, 1)
            end
            if IsPageShown("battlegrounds") then
                GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to open this game."]))
            end
        end)
        area:SetScript("OnClick", function()
            ns.OpenGame(area.match)
        end)
        rows[index] = {
            area = area,
            hover = ns.AddHover(area, 3),
            ShowResult = (ui.CreateResultBox(area, 8)),
            name = CreateText(panel, "GameFontHighlightSmall", "LEFT", 36, y),
            when = CreateText(panel, "GameFontHighlightSmall", "LEFT", WHEN, y),
            time = CreateText(panel, "GameFontHighlightSmall", "RIGHT", TIME, y),
            honor = CreateText(panel, "GameFontHighlightSmall", "RIGHT", HONOR, y),
            kills = CreateText(panel, "GameFontHighlightSmall", "RIGHT", KILLS, y),
        }
    end
    local line = panel:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", 14, -120)
    line:SetSize(HALF - 28, 1)
    ns.SetTone(line, "raise", 0.1, true)
    local callToArms = CreateText(panel, "GameFontHighlightSmall", "LEFT", 14, 134)
    local remaining = CreateText(panel, "GameFontHighlightSmall", "RIGHT", KILLS, 134)
    updaters[#updaters + 1] = function()
        local bonus = ns.GetCallToArms()
        callToArms:SetText(bonus and ns.FormatLabeled(L["Call to Arms"], L[bonus.name]) or "")
        remaining:SetText(bonus and ns.COLORS.muted:format(
            ns.FormatDuration(C_DateAndTime.GetSecondsUntilWeeklyReset()) .. L[" left"]) or "")
        local matches = ns.char.matches
        for index, row in ipairs(rows) do
            local match = matches[#matches + 1 - index]
            row.area.match = match
            row.area:SetShown(match ~= nil)
            row.hover:SetShown(IsPageShown("battlegrounds")) -- otherwise a click does nothing
            local score = match and match.score or {}
            if match then
                row.ShowResult(match.result)
            end
            row.name:SetText(match and L[match.name] or index == 1 and L["none recorded yet"] or "")
            row.when:SetText(match and ns.COLORS.muted:format(ns.FormatWhen(match.start)) or "")
            row.time:SetText(match and ns.FormatDuration(match.finish - match.start) or "")
            local honor = match and match.gains.honor or 0
            row.honor:SetText(match and (honor > 0 and ns.FormatChange(honor) or "0") or "")
            row.kills:SetText(match and (score.killingBlows and score.honorableKills and score.deaths and
                ("%d / %d / %d"):format(score.killingBlows, score.honorableKills, score.deaths) or "-") or "")
        end
    end
end

-- Puts the parts that are switched on in their places. Each row stands in the middle, an empty one leaves no gap.
local function LayoutOverview()
    local y, isEmpty = 92, true
    for row = 1, 3 do
        local shown, width, height = {}, -GAP, 0
        for _, part in ipairs(ns.OVERVIEW_PARTS) do
            if part.row == row then
                local panel = parts[part.key]
                local isShown = not settings.hiddenParts[part.key]
                panel:SetShown(isShown)
                if isShown then
                    shown[#shown + 1] = panel
                    width = width + (row == 1 and TILE_WIDTH or HALF) + GAP
                    height = row == 1 and TILE_HEIGHT or row == 2 and CHART_HEIGHT or BOTTOM_HEIGHT
                end
            end
        end
        local x = (WIDTH - width) / 2
        for _, panel in ipairs(shown) do
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", x, -y)
            x = x + (row == 1 and TILE_WIDTH or HALF) + GAP
            isEmpty = false
        end
        y = y + (#shown > 0 and height + GAP or 0)
    end
    return isEmpty
end

function ns.pages.overview(page)
    overview = page
    CreateRankTile()
    CreateHonorTile()
    CreateRecordTile()
    CreateMarksTile()
    CreateRankChart()
    CreateHonorChart()
    CreateGoals()
    CreateLastGames()
    local empty = CreateText(page, "GameFontHighlight", "CENTER", WIDTH / 2, HEIGHT / 2)
    return {
        Update = function(range)
            empty:SetText(LayoutOverview() and
                ns.COLORS.muted:format(L["Everything is switched off in the options."]) or "")
            for _, update in ipairs(updaters) do
                update(range)
            end
        end,
    }
end

-- The window ---------------------------------------------------------------------------------

-- Called by Core.lua once the saved data is available.
function ns.StartDashboard()
    ns.db.dashboard = ns.db.dashboard or {}
    settings = ns.db.dashboard
    settings.range = ns.GetValidRange(settings.range)
    settings.hiddenPages = settings.hiddenPages or {}
    settings.hiddenParts = settings.hiddenParts or {}
    settings.hiddenSources = nil -- of an option that is gone, never published
    settings.opensWith = settings.opensWith or "overview"
    settings.honorChart = settings.honorChart or "line"
    if settings.normalScale ~= NORMAL_SCALE then
        -- The normal size used to be 1. A window of that size gets the new one, with its corner in place.
        if (settings.scale or 1) == 1 then
            settings.scale = nil
            local position = settings.position
            if position then
                position[3], position[4] = position[3] / NORMAL_SCALE, position[4] / NORMAL_SCALE
            end
        end
        settings.normalScale = NORMAL_SCALE
    end
end

-- The size as a share of the normal one, 1 for 100 %.
function ns.GetDashboardSize()
    return (settings.scale or NORMAL_SCALE) / NORMAL_SCALE
end

-- left and top: the corner that stays, in pixels of the screen; without them it is the current one.
function ns.SetDashboardSize(size, left, top)
    settings.scale = ns.LimitSize(size, WIDTH * NORMAL_SCALE, HEIGHT * NORMAL_SCALE) * NORMAL_SCALE
    if frame then
        ns.ScaleWindow(frame, settings, "position", settings.scale, left, top)
    end
end

-- Built when it is first opened.
local function Create()
    frame = CreateFrame("Frame", "ForeverPvPCompanionDashboard", UIParent)
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetScale(settings.scale or NORMAL_SCALE)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    ns.MakeMovable(frame, settings, "position", 0, 40)
    tinsert(UISpecialFrames, "ForeverPvPCompanionDashboard") -- closes with Escape
    ns.AddWindowBackground(frame)

    CreateHeader()
    local percent = CreateText(frame, "GameFontHighlightSmall", "RIGHT", WIDTH - 24, HEIGHT - 14)
    ns.CreateGrip(frame, 16, ns.GetDashboardSize, ns.SetDashboardSize, function(isDragging)
        -- The percentage only while dragging.
        percent:SetText(isDragging and
            ns.COLORS.muted:format(("%d%%"):format(ns.GetDashboardSize() * 100 + 0.5)) or "")
    end)
    frame:SetScript("OnHide", function() ns.CloseHelp() end)
    footnote = CreateText(frame, "GameFontHighlightSmall", "LEFT", FOOTNOTE_X, FOOTNOTE_Y)

    ns.Paint(function()
        if frame:IsShown() then
            Update()
        end
    end)
    C_Timer.NewTicker(UPDATE_SECONDS, function()
        if frame:IsShown() then
            Update()
        end
    end)
end

-- Shows a change of the options right away.
function ns.UpdateDashboard()
    if frame and frame:IsShown() then
        Update()
    end
end

-- The time range of the dashboard, and of every window that follows it.
function ns.SetDashboardRange(key)
    settings.range = key
    ns.UpdateDashboard()
    ns.UpdateMini()
end

function ns.GetDashboard() return frame end

-- The page that is open, nil while the dashboard is closed.
function ns.GetOpenPage() return frame and frame:IsShown() and openKey or nil end

function ns.HideDashboard()
    if frame then
        frame:Hide()
    end
end

function ns.IsPageShown(key) return IsPageShown(key) end

-- Opens the dashboard with a page, or returns to it. Without a page: the changelog after an update, else the one of the
-- options.
function ns.OpenDashboard(key)
    if not ns.ready then
        ns.Print(L["still starting, try again in a few seconds."])
        return
    end
    if not frame then
        Create()
    end
    key = key or ns.IsChangelogDue() and ns.CHANGELOG_PAGE
    OpenPage(key or (settings.opensWith == "last" and settings.lastPage or settings.opensWith))
    frame:Show()
end

-- Opens a recorded game in the list of the page "Battlegrounds", if that page is switched on.
function ns.OpenGame(match)
    if not IsPageShown("battlegrounds") then
        return
    end
    if not ns.IsInRange(match, settings.range) then
        settings.range = "season"
    end
    OpenPage("battlegrounds")
    if not ns.IsMatchShown(match) then -- from the overview, while the page shows another character
        ns.ShowOwnCharacterForNow(true)
        Update()
    end
    pages.battlegrounds.page.SelectGame(match)
end

function ns.ToggleDashboard()
    if frame and frame:IsShown() then
        frame:Hide()
    else
        ns.OpenDashboard()
    end
end

ns.commands.dashboard = ns.ToggleDashboard
