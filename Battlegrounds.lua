-- The page "Battlegrounds" of the dashboard: a card per battleground, which is also the filter for the
-- list of games below; next to the list the averages and records, or the selected game.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local MARGIN, GAP = 18, 8
local CARD_TOP, CARD_HEIGHT = 92, 114
local CARD_WIDTH = (784 - 3 * GAP) / 4
local BANNER_INSET = 1.5 -- keeps the corners of the picture inside the rounded corners of the box
local MAX_RESULTS = 10
local LIST_TOP = CARD_TOP + CARD_HEIGHT + GAP
local LIST_WIDTH, LIST_HEIGHT = 498, 348
local DETAILS_WIDTH = 784 - LIST_WIDTH - GAP
local ROW_TOP, ROW_HEIGHT, ROW_COUNT = 58, 22, 13
local FIELD_HEIGHT = 17 -- a line of the details

local FILTERS = { { key = "all", label = "All" }, { key = "win", label = "Wins" }, { key = "loss", label = "Losses" } }
ns.Localize(FILTERS)
local RESULT_NAMES = {
    win = "|cff40d080VICTORY|r", loss = "|cffff6050DEFEAT|r", draw = "DRAW", left = "LEFT EARLY", unknown = "FINISHED",
}

local settings
local selectedBG -- one of ns.BATTLEGROUNDS; nil: all
local selectedGame
local filter = "all"
local sorting = { key = "when", isReversed = false }
local offset = 0 -- games scrolled past
local games = {} -- what the list shows, in its order
local Update

local function AddGameTooltip(match)
    ui.SetTooltipTitle(L[match.name])
    GameTooltip:AddLine(ns.COLORS.muted:format(ns.FormatDate("%A, %d %b, %H:%M", match.start)))
    GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to open this game."]))
end

-- Values of a game ---------------------------------------------------------------------------

local function ReadGain(key)
    return function(match, bg)
        if key == "mark" or key == "rep" then
            return bg and (match.gains[key .. ":" .. bg.key] or 0)
        end
        return match.gains[key] or 0
    end
end

local function ReadScore(key)
    return function(match) return match.score and match.score[key] end
end

local function ReadTime(match) return match.finish - match.start end

local function FormatGain(value)
    return value > 0 and ns.FormatChange(value) or ns.Format(value)
end

local function Read(read, match)
    return read(match, ns.GetBattlegroundByName(match.name))
end

local function GetKills(match)
    local score = match.score
    if score and score.killingBlows and score.honorableKills and score.deaths then
        return ("%d / %d / %d"):format(score.killingBlows, score.honorableKills, score.deaths)
    end
    return "-"
end

local function FormatWhen(match)
    return ns.FormatWhen(match.start)
end

-- The columns of the list. x: left edge for "when" and "bg", otherwise right edge. read: value to sort by.
local COLUMNS = {
    { key = "when", label = "When", x = 38, isLeft = true, role = "muted", format = FormatWhen,
      read = function(match) return match.start end },
    { key = "bg", label = "BG", x = 114, isLeft = true, read = function(match) return L[match.name] end,
      format = function(match)
          local bg = ns.GetBattlegroundByName(match.name)
          return bg and bg.key:upper() or L[match.name]
      end },
    { key = "time", label = "Time", x = 178, read = ReadTime, show = ns.FormatDuration },
    { key = "honor", label = "Honor", x = 234, read = ReadGain("honor"), show = FormatGain },
    { key = "rep", label = "Rep", x = 280, read = ReadGain("rep"), show = FormatGain },
    { key = "kills", label = "KB / HK / D", x = 368, read = ReadScore("killingBlows"), format = GetKills },
    { key = "damage", label = "Damage", x = 426, read = ReadScore("damageDone"), show = ns.FormatShort },
    { key = "healing", label = "Healing", x = 480, read = ReadScore("healingDone"), show = ns.FormatShort },
}
ns.Localize(COLUMNS)

-- The details have three parts. First values that have no record, because neither a short nor a long time is
-- better. isRate: per hour, not per game.
local TILES = {
    { label = "Honor/h", isRate = true },
    { label = "Time", read = ReadTime, show = ns.FormatDuration },
    { label = "Queue", read = function(match) return ns.GetFreeQueue(match) end, show = ns.FormatQueue },
}
ns.Localize(TILES)

-- Then a table with average and record, the highest value.
local FIELDS = {
    { label = "Honor", read = ReadGain("honor"), show = FormatGain },
    { label = "Rep", read = ReadGain("rep"), show = FormatGain },
    { label = "Killing blows", read = ReadScore("killingBlows"), show = ns.Format },
    { label = "Honorable kills", read = ReadScore("honorableKills"), show = ns.Format },
    { label = "Deaths", read = ReadScore("deaths"), show = ns.Format },
    { label = "Damage", read = ReadScore("damageDone"), show = ns.FormatShort },
    { label = "Healing", read = ReadScore("healingDone"), show = ns.FormatShort },
}
ns.Localize(FIELDS)

-- Last what the result decides, so an average would say nothing.
local RESULT_FIELDS = {
    { label = "Rank points", key = "rank", read = ReadGain("rank"), show = FormatGain },
    { label = "Marks", key = "mark", read = ReadGain("mark"), show = FormatGain },
}
ns.Localize(RESULT_FIELDS)

-- Average, highest value and the game it is from (the newest one), or nil if no game has one. Games left early do not
-- count. matches: the newest first.
local function GetAverage(matches, read)
    local sum, count, highest, best = 0, 0, nil, nil
    for _, match in ipairs(matches) do
        local value = match.result ~= "left" and Read(read, match)
        if value then
            sum, count = sum + value, count + 1
            if not highest or value > highest then
                highest, best = value, match
            end
        end
    end
    if count > 0 then
        return sum / count, highest, best
    end
end

-- Averages of small numbers keep a decimal. No plus: only the values of a game are gains.
local function FormatAverage(field, average)
    if not average then
        return "-"
    end
    local isNumber = field.isRate or field.show == FormatGain or field.show == ns.Format
    return isNumber and ns.FormatAverage(average) or field.show(average)
end

-- Selecting ----------------------------------------------------------------------------------

local function SelectBattleground(bg)
    selectedBG = selectedBG ~= bg and bg or nil
    selectedGame, offset = nil, 0
    Update()
end

-- Opens a game in the list, whatever was filtered before.
local function SelectGame(match)
    local bg = ns.GetBattlegroundByName(match.name)
    if selectedBG and selectedBG ~= bg then
        selectedBG = bg
    end
    if filter ~= "all" and filter ~= match.result then
        filter = "all"
    end
    selectedGame = match
    Update()
    for index, other in ipairs(games) do
        if other == match and (index <= offset or index > offset + ROW_COUNT) then
            offset = index - math.floor(ROW_COUNT / 2)
            Update()
            return
        end
    end
end

local function UpdateGames(range)
    games = {}
    local isVisible = false
    for _, match in ipairs(ns.GetMatches(range, selectedBG, ns.GetShownData())) do
        if filter == "all" or match.result == filter then
            games[#games + 1] = match
            isVisible = isVisible or match == selectedGame
        end
    end
    if not isVisible then
        selectedGame = nil
    end
    local read
    for _, column in ipairs(COLUMNS) do
        read = column.key == sorting.key and column.read or read
    end
    -- Highest first, names from A to Z; games without a value always last, equal ones newest first.
    local isUpwards = (sorting.key == "bg") ~= sorting.isReversed
    table.sort(games, function(a, b)
        local first, second = Read(read, a), Read(read, b)
        if first == second then
            return a.start > b.start
        elseif first == nil or second == nil then
            return second == nil
        elseif isUpwards then
            return first < second
        end
        return first > second
    end)
    offset = math.max(0, math.min(offset, #games - ROW_COUNT))
end

-- Pictures -----------------------------------------------------------------------------------

-- A strip of the loading screen along the top of a panel, darker towards the bottom.
-- Returns a function that shows the picture of a battleground, or without one a detail of each side by side.
local function CreateBanner(panel, width, height)
    width, height = width - 2 * BANNER_INSET, height - BANNER_INSET
    local picture = panel:CreateTexture(nil, "BORDER", nil, 0)
    local shade = panel:CreateTexture(nil, "BORDER", nil, 1)
    for _, texture in ipairs({ picture, shade }) do
        texture:SetSize(width, height)
        texture:SetPoint("TOPLEFT", BANNER_INSET, -BANNER_INSET)
    end
    local details = {}
    local detailWidth, detailShare = width / #ns.BATTLEGROUNDS, 0.3 -- share of the height of the loading screen
    for index, bg in ipairs(ns.BATTLEGROUNDS) do
        local detail, art = panel:CreateTexture(nil, "BORDER", nil, 0), bg.art
        detail:SetSize(detailWidth, height)
        detail:SetPoint("TOPLEFT", BANNER_INSET + (index - 1) * detailWidth, -BANNER_INSET)
        detail:SetTexture(art.file)
        detail:SetTexCoord(art.x, art.x + detailShare * detailWidth / height / art.ratio, art.y, art.y + detailShare)
        details[index] = detail
    end
    shade:SetColorTexture(1, 1, 1, 1)
    ns.Paint(function(style)
        local r, g, b = style.window[1], style.window[2], style.window[3]
        shade:SetGradient("VERTICAL", CreateColor(r, g, b, 0.85), CreateColor(r, g, b, 0))
    end)
    return function(bg)
        picture:SetShown(bg ~= nil)
        for _, detail in ipairs(details) do
            detail:SetShown(bg == nil)
        end
        if bg then
            picture:SetTexture(bg.art.file)
            picture:SetTexCoord(0, 1, bg.art.top, bg.art.top + height / width * bg.art.ratio)
        end
    end
end

-- Cards --------------------------------------------------------------------------------------

-- Always the same, whatever the time range shows. The longest line still fits: "12,3k / 21k (+1,2k)  ~181 BGs, 43:10h".
local REPUTATION_FONT_SIZE = 8

-- Nothing while other characters are shown: the game tells only the reputation of the one that is played.
local function GetReputationBar(bg)
    if not ns.GetShownCharacterLabel() then
        return ns.GetReputationBar(bg)
    end
end

-- Numbers and forecast, below them a slim bar between the current and the next standing.
local function CreateReputation(card, bg)
    local LEFT, RIGHT, BOX = 9, CARD_WIDTH - 9, 12
    local numbers = ui.CreateText(card, "GameFontHighlightSmall", "LEFT", LEFT + 1, 91,
        REPUTATION_FONT_SIZE)
    local forecast = ui.CreateText(card, "GameFontHighlightSmall", "RIGHT", RIGHT - 1, 91,
        REPUTATION_FONT_SIZE)
    local row = CreateFrame("Frame", nil, card)
    row:SetSize(CARD_WIDTH, BOX)
    row:SetPoint("TOPLEFT", 0, -98)
    local ShowCurrent = ui.CreateLetterBox(row, LEFT, BOX)
    local ShowNext, nextBox = ui.CreateLetterBox(row, RIGHT - BOX, BOX)
    local ShowBar = ns.CreateGainBar(row, LEFT + BOX + 3, -BOX / 2, CARD_WIDTH - 2 * (LEFT + BOX + 3), 8,
        "GameFontHighlightSmall")

    return function(range)
        local bar, needed, standing = GetReputationBar(bg)
        row:SetShown(bar ~= nil)
        if not bar then
            numbers:SetText("")
            forecast:SetText("")
            return
        end
        local current, following = ns.GetStandings(bg)
        -- Once everything is reached, nobody cares any more what a time range brought.
        local gain = needed > 0 and (ns.GetRangeTotals(range)["rep:" .. bg.key] or {})[1] or 0
        local text = needed > 0 and bar.text or standing
        if gain > 0 then
            text = ("%s (%s)"):format(text, ns.FormatShortGain(gain))
        end
        numbers:SetText(ns.FormatLabeled(L["Rep"], text))
        local missing, seconds = ns.GetReputationForecast(bg)
        forecast:SetText(missing and L["~%s BGs, %s"]:format(ns.Format(missing), ns.FormatHours(seconds)) or "")
        ShowCurrent(current.letter, current.color[1], current.color[2], current.color[3], 0.65)
        nextBox:SetShown(following ~= nil)
        if following then
            ShowNext(following.letter, following.color[1], following.color[2], following.color[3], 0.65)
        end
        bar.text = ""
        ShowBar(bar, needed, gain)
    end
end

local function FormatNumbers(...)
    local texts = { ... }
    for index, number in ipairs(texts) do
        texts[index] = ns.Format(number)
    end
    return unpack(texts)
end

local function CreateCard(page, index, bg)
    local x = MARGIN + (index - 1) * (CARD_WIDTH + GAP)
    local card, edge, fill = ui.CreatePanel(page, x, CARD_TOP, CARD_WIDTH, CARD_HEIGHT, nil, "Button")
    ui.regions["battlegrounds.card" .. index] = card
    CreateBanner(card, CARD_WIDTH, 42)(bg)
    ui.CreateCaption(card, "GameFontNormal", "LEFT", 10, 30, "label", L[bg.name])
    local badge = ui.CreateBadge(card, CARD_WIDTH - 6, 11, L["Call to Arms"])
    local record = ui.CreateText(card, "GameFontHighlight", "LEFT", 10, 55, 15)
    local honor = ui.CreateText(card, "GameFontHighlightSmall", "RIGHT", CARD_WIDTH - 10, 50, 9)
    local honorRate = ui.CreateText(card, "GameFontHighlightSmall", "RIGHT", CARD_WIDTH - 10, 61, 9)
    local boxes = {}
    local row = CreateFrame("Frame", nil, card)
    row:SetSize(CARD_WIDTH, 14)
    row:SetPoint("TOPLEFT", 0, -68)
    for position = 1, MAX_RESULTS do
        local ShowResult, box = ui.CreateResultBox(row, 10 + (position - 1) * 17, "Button")
        boxes[position] = { ShowResult = ShowResult, box = box }
        box:SetScript("OnClick", function()
            selectedBG = bg
            SelectGame(box.match)
        end)
        ui.SetTooltip(box, function() AddGameTooltip(box.match) end)
    end
    local ShowReputation = CreateReputation(card, bg)

    card:SetScript("OnClick", function() SelectBattleground(bg) end)
    ui.SetTooltip(card, function()
        local range = settings.range
        ui.SetTooltipTitle(("%s   %s"):format(L[bg.name], ns.GetRangeLabel(range)))
        ui.AddTooltipValue("KB / HK / D",
            ("%s / %s / %s"):format(FormatNumbers(ns.GetKillTotals(range, bg, ns.GetShownData()))))
        local bar, points, standing = GetReputationBar(bg)
        if not bar or points > 0 then
            local gain = (ns.GetRangeTotals(range, ns.GetShownData())["rep:" .. bg.key] or {})[1] or 0
            ui.AddTooltipValue(L["Rep gained"], FormatGain(gain))
        end
        if bar then
            ui.AddTooltipValue(L["Standing"], standing)
            local needed, seconds, nextStanding = ns.GetReputationForecast(bg)
            if nextStanding then
                ui.AddTooltipValue(nextStanding .. L[" in"], needed and ns.FormatForecast(needed, seconds) or "-")
            end
        end
        if ns.GetCallToArms() == bg then
            GameTooltip:AddLine(L["Call to Arms: more honor and rank points this week."], 1, 1, 1)
        end
        GameTooltip:AddLine(ns.COLORS.muted:format(ns.AVERAGE .. L[" Honor per game, and per hour with queues."]))
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Queueing during another battleground does not count."]))
        GameTooltip:AddLine(ns.COLORS.muted:format(selectedBG == bg and L["Click to show all battlegrounds."]
            or L["Click to show only this battleground."]))
    end)

    return function(range)
        local isSelected = selectedBG == bg
        if isSelected then
            ns.SetTone(fill, "selected", 0.35)
            ns.SetTone(edge, "selected")
        else
            ns.SetTone(fill, "panel")
            ns.SetTone(edge, "panelEdge")
        end
        badge:SetShown(ns.GetCallToArms() == bg)
        local played, won = ns.GetRecord(range, bg, ns.GetShownData())
        record:SetText(ns.FormatRecord(played, won))
        local matches = ns.GetMatches(range, bg, ns.GetShownData())
        local average = GetAverage(matches, ReadGain("honor"))
        honor:SetText(ns.FormatLabeled(L["Honor"], average and ns.AVERAGE .. " " .. ns.Format(average) or "-"))
        local rate = ns.GetGamesHonorPerHour(range, bg, nil, ns.GetShownData())
        honorRate:SetText(rate and ns.Format(rate) .. "/h" or "")
        for position, box in ipairs(boxes) do
            local match = matches[position]
            box.box.match = match
            box.box:SetShown(match ~= nil)
            if match then
                box.ShowResult(match.result)
            end
        end
        ShowReputation(range)
    end
end

-- The list of games --------------------------------------------------------------------------

local function CreateFilters(panel)
    local x, updaters = 72, {}
    for _, option in ipairs(FILTERS) do
        local button = CreateFrame("Button", nil, panel)
        local selection, edge = ns.CreateBox(button, 5, "BORDER", 0)
        ns.SetTone(edge, "raise", 0.08)
        local text = ns.CreateFontString(button, "GameFontHighlightSmall")
        text:SetPoint("CENTER")
        text:SetText(option.label)
        local width = text:GetStringWidth() + 16
        button:SetSize(width, 18)
        button:SetPoint("TOPLEFT", x, -8)
        x = x + width + 3
        ns.AddHover(button, 5)
        button:SetScript("OnClick", function()
            filter, offset = option.key, 0
            Update()
        end)
        updaters[#updaters + 1] = function()
            local isSelected = filter == option.key
            if isSelected then
                ns.SetTone(selection, "selected")
            else
                ns.SetTone(selection, "well", 0.35)
            end
            local brightness = isSelected and 1 or 0.65
            ns.SetBrightness(text, brightness, isSelected)
        end
    end
    return updaters
end

-- The column titles: a click sorts, a second one turns the order around.
local function CreateColumnTitle(panel, column)
    local button = CreateFrame("Button", nil, panel)
    local text = ns.CreateFontString(button, "GameFontHighlightSmall")
    text:SetText(column.label)
    local width = text:GetStringWidth()
    button:SetSize(width, 18)
    button:SetPoint(column.isLeft and "TOPLEFT" or "TOPRIGHT", panel, "TOPLEFT", column.x, -30)
    text:SetPoint("CENTER")
    local arrow = button:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\AddOns\\ForeverPvPCompanion\\Media\\Arrow")
    arrow:SetSize(8, 8)
    arrow:SetPoint(column.isLeft and "LEFT" or "RIGHT", button, column.isLeft and "RIGHT" or "LEFT",
        column.isLeft and 2 or -1, 0)
    ns.AddHover(button, 3, 5)
    button:SetScript("OnClick", function()
        sorting.isReversed = sorting.key == column.key and not sorting.isReversed
        sorting.key, offset = column.key, 0
        Update()
    end)
    ui.SetTooltip(button, function()
        ui.SetTooltipTitle(column.label)
        if column.key == "kills" then
            GameTooltip:AddLine(L["Killing blows, honorable kills, deaths"], 1, 1, 1)
        end
        GameTooltip:AddLine(ns.COLORS.muted:format(column.key == "kills" and L["Click to sort by killing blows."]
            or L["Click to sort."]))
    end)
    return function()
        text:SetText(ns.COLORS.heading:format(column.label))
        local isSorted, color = sorting.key == column.key, ns.style.ornament
        arrow:SetShown(isSorted)
        arrow:SetVertexColor(color[1], color[2], color[3], 1)
        arrow:SetTexCoord(0, 1, sorting.isReversed and 1 or 0, sorting.isReversed and 0 or 1)
    end
end

local function CreateRow(panel, index)
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(LIST_WIDTH - 24, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 8, -(ROW_TOP + (index - 1) * ROW_HEIGHT - ROW_HEIGHT / 2))
    if index % 2 == 0 then
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        ns.SetTone(stripe, "raise", 0.035, true)
    end
    local selection = row:CreateTexture(nil, "BORDER")
    selection:SetAllPoints()
    ns.SetTone(selection, "selected", 0.55, true)
    local ShowResult = ui.CreateResultBox(row, 6)
    local cells = {}
    for position, column in ipairs(COLUMNS) do
        -- The row begins 8 to the right of the panel.
        cells[position] = ui.CreateText(row, "GameFontHighlightSmall", column.isLeft and "LEFT" or "RIGHT",
            column.x - 8, ROW_HEIGHT / 2)
    end
    ns.AddHover(row, 3)
    row:SetScript("OnEnter", function() -- only while the games of all characters are shown
        local owner = ns.GetOwnerName(row.match)
        if owner then
            GameTooltip:SetOwner(row, "ANCHOR_TOP")
            ui.SetTooltipTitle(L[row.match.name])
            ui.AddTooltipValue(L["Character"], owner)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function()
        selectedGame = selectedGame ~= row.match and row.match or nil
        Update()
    end)
    return function()
        local match = games[offset + index]
        row.match = match
        row:SetShown(match ~= nil)
        if not match then
            return
        end
        selection:SetShown(match == selectedGame)
        ShowResult(match.result)
        for position, column in ipairs(COLUMNS) do
            local value = Read(column.read, match)
            local text = column.format and column.format(match) or value and column.show(value) or "-"
            cells[position]:SetText(column.role and ns.COLORS[column.role]:format(text) or text)
        end
    end
end

-- Shows how far the list is scrolled; dragging it scrolls, too.
local function CreateList(page)
    local panel = ui.CreatePanel(page, MARGIN, LIST_TOP, LIST_WIDTH, LIST_HEIGHT, L["Games"])
    ui.regions["battlegrounds.list"] = panel
    local updaters = CreateFilters(panel)
    for _, column in ipairs(COLUMNS) do
        updaters[#updaters + 1] = CreateColumnTitle(panel, column)
    end
    for index = 1, ROW_COUNT do
        updaters[#updaters + 1] = CreateRow(panel, index)
    end
    updaters[#updaters + 1] = ui.CreateScrollBar(panel, LIST_WIDTH - 13, ROW_TOP - ROW_HEIGHT / 2,
        ROW_COUNT * ROW_HEIGHT, ROW_COUNT, function() return #games end, function() return offset end,
        function(wanted)
            offset = wanted
            Update()
        end)
    local count = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", LIST_WIDTH - 14, 17)
    local empty = ui.CreateText(panel, "GameFontHighlightSmall", "CENTER", LIST_WIDTH / 2, 120)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - 3 * delta
        Update()
    end)
    return function()
        for _, update in ipairs(updaters) do
            update()
        end
        count:SetText(ns.COLORS.muted:format(#games == 1 and L["1 game"] or ns.Format(#games) .. L[" games"]))
        empty:SetText(#games == 0 and ns.COLORS.muted:format(L["No games recorded in this time range."]) or "")
    end
end

-- Details ------------------------------------------------------------------------------------

local DETAILS_RIGHT, DETAILS_MIDDLE = DETAILS_WIDTH - 12, DETAILS_WIDTH - 94

-- Lines with a name and two values below two column titles. y: middle of the titles.
-- Returns the texts of the titles and a list of { first, second }.
local function CreateDetailRows(panel, y, fields)
    local titles = {
        first = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", DETAILS_MIDDLE, y),
        second = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", DETAILS_RIGHT, y),
    }
    local rows = {}
    for index, field in ipairs(fields) do
        y = y + FIELD_HEIGHT
        if index % 2 == 1 then
            local stripe = panel:CreateTexture(nil, "BORDER")
            stripe:SetPoint("TOPLEFT", 6, -(y - FIELD_HEIGHT / 2))
            stripe:SetSize(DETAILS_WIDTH - 12, FIELD_HEIGHT)
            ns.SetTone(stripe, "raise", 0.035, true)
        end
        ui.CreateCaption(panel, "GameFontHighlightSmall", "LEFT", 12, y, "label", field.label)
        rows[index] = {
            first = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", DETAILS_MIDDLE, y),
            second = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", DETAILS_RIGHT, y),
        }
    end
    return titles, rows
end

-- Lies over the record of a line; a click opens its game. Returns a function that takes the game, nil for none.
local function CreateRecordButton(panel, y)
    local button = CreateFrame("Button", nil, panel)
    button:SetSize(DETAILS_RIGHT - DETAILS_MIDDLE - 14, FIELD_HEIGHT)
    button:SetPoint("RIGHT", panel, "TOPLEFT", DETAILS_RIGHT + 4, -y)
    ns.AddHover(button, 3)
    local match
    button:SetScript("OnClick", function()
        GameTooltip:Hide()
        SelectGame(match)
    end)
    ui.SetTooltip(button, function() AddGameTooltip(match) end)
    return function(newMatch)
        match = newMatch
        button:SetShown(match ~= nil)
    end
end

local function CreateDetailLine(panel, y)
    local line = panel:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", 12, -y)
    line:SetSize(DETAILS_WIDTH - 24, 1)
    ns.SetTone(line, "raise", 0.1, true)
end

local function CreateDetails(page)
    local panel = ui.CreatePanel(page, MARGIN + LIST_WIDTH + GAP, LIST_TOP, DETAILS_WIDTH, LIST_HEIGHT)
    ui.regions["battlegrounds.details"] = panel
    local ShowBanner = CreateBanner(panel, DETAILS_WIDTH, 48)
    local name = ui.CreateText(panel, "GameFontNormal", "LEFT", 12, 35)
    local when = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", DETAILS_RIGHT, 35)
    local result = ui.CreateText(panel, "GameFontHighlight", "LEFT", 12, 62, 15)
    local tiles = {}
    local tileWidth = (DETAILS_WIDTH - 24) / #TILES
    for index, field in ipairs(TILES) do
        local x = 12 + (index - 0.5) * tileWidth
        ui.CreateCaption(panel, "GameFontHighlightSmall", "CENTER", x, 83, "label", field.label)
        tiles[index] = ui.CreateText(panel, "GameFontHighlightSmall", "CENTER", x, 98)
    end
    CreateDetailLine(panel, 110)
    local titles, rows = CreateDetailRows(panel, 121, FIELDS)
    for index, row in ipairs(rows) do
        row.ShowRecord = CreateRecordButton(panel, 121 + index * FIELD_HEIGHT)
    end
    CreateDetailLine(panel, 252)
    local resultTitles, resultRows = CreateDetailRows(panel, 263, RESULT_FIELDS)

    local note = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", DETAILS_RIGHT, 334)

    return function(range)
        local game = selectedGame
        local bg = selectedBG
        if game then
            bg = ns.GetBattlegroundByName(game.name)
        end
        ShowBanner(bg)
        name:SetText(ns.COLORS.label:format(game and L[game.name] or bg and L[bg.name] or L["All battlegrounds"]))
        local matches = ns.GetMatches(range, bg, ns.GetShownData())
        if game then
            when:SetText(ns.FormatDate("%a, %d %b, %H:%M", game.start))
            result:SetText(ns.ForWindow(L[RESULT_NAMES[game.result] or RESULT_NAMES.unknown]))
        else
            local won = 0
            for _, match in ipairs(matches) do
                won = won + (match.result == "win" and 1 or 0)
            end
            when:SetText(#matches == 1 and L["1 game"] or ns.Format(#matches) .. L[" games"])
            result:SetText(ns.FormatRecord(#matches, won))
        end

        -- Of a game its own value, with the average in grey behind it.
        for index, field in ipairs(TILES) do
            local average, value
            if field.isRate then
                average = ns.GetGamesHonorPerHour(range, bg, nil, ns.GetShownData())
                value = game and ns.GetGamesHonorPerHour(range, nil, game, ns.GetShownData())
            else
                average = GetAverage(matches, field.read)
                value = game and field.read(game)
            end
            local text = FormatAverage(field, average)
            if game or not field.isRate then -- "per hour" says enough, except next to the value of a game
                text = ns.AVERAGE .. " " .. text
            end
            tiles[index]:SetText(game and FormatAverage(field, value) .. "  " .. ns.COLORS.muted:format(text) or text)
        end

        titles.first:SetText(ns.COLORS.heading:format(game and L["This game"] or ns.AVERAGE))
        titles.second:SetText(ns.COLORS.heading:format(game and ns.AVERAGE or L["Record"]))
        for index, field in ipairs(FIELDS) do
            local average, highest, best = GetAverage(matches, field.read)
            local first, second = FormatAverage(field, average), FormatAverage(field, highest)
            if game then
                local value = Read(field.read, game)
                first, second = value and field.show(value) or "-", ns.COLORS.muted:format(first)
            end
            rows[index].first:SetText(first)
            rows[index].second:SetText(second)
            rows[index].ShowRecord(not game and highest and highest > 0 and best or nil)
        end

        resultTitles.first:SetText(ns.COLORS.heading:format(game and L["This game"] or L["Win"]))
        resultTitles.second:SetText(ns.COLORS.heading:format(game and "" or L["Loss"]))
        for index, field in ipairs(RESULT_FIELDS) do
            local first, second
            if game then
                local value = Read(field.read, game)
                first, second = value and field.show(value) or "-", ""
            else
                first = ns.Format(ns.GetResultReward(field.key, bg, "win"))
                second = ns.Format(ns.GetResultReward(field.key, bg, "loss"))
            end
            resultRows[index].first:SetText(first)
            resultRows[index].second:SetText(second)
        end
        local hint = ""
        if not game and not bg then
            hint = L["Call to Arms more, Alterac Valley no rank points"]
        elseif bg and (game and game.callToArms or not game and bg == ns.GetCallToArms()) then
            hint = L["with Call to Arms"]
        end
        note:SetText(ns.COLORS.muted:format(hint))
    end
end

-- The page -----------------------------------------------------------------------------------

-- Opens the page with one battleground selected, or with all of them (nil).
function ns.OpenBattleground(bg)
    selectedBG, selectedGame, filter, offset = bg, nil, "all", 0
    ns.OpenDashboard("battlegrounds")
end

function ns.pages.battlegrounds(page, dashboardSettings)
    settings = dashboardSettings
    local updaters = {}
    for index, bg in ipairs(ns.BATTLEGROUNDS) do
        updaters[#updaters + 1] = CreateCard(page, index, bg)
    end
    updaters[#updaters + 1] = CreateList(page)
    updaters[#updaters + 1] = CreateDetails(page)

    Update = function()
        UpdateGames(settings.range)
        for _, update in ipairs(updaters) do
            update(settings.range)
        end
    end
    return {
        Update = Update,
        SelectGame = SelectGame,
        followsCharacter = true,
        GetFootnote = function(range)
            local played, _, recorded = ns.GetRecord(range, nil, ns.GetShownData())
            if recorded < played then
                return L["W/L of the season includes earlier games: %d of %d are recorded in detail, since %s"]:format(
                    recorded, played, ns.FormatDate("%d %b %Y", ns.GetShownData().firstSeen))
            end
        end,
    }
end
