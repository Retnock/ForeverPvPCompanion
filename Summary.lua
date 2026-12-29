-- The summary after a battleground: a large window with everything the game brought. It opens two
-- seconds after leaving; rewards that arrive later are added while it is open. A click or Escape closes it.
local _, ns = ...
local L = ns.L

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local WIDTH = 560
local SCALE = 0.9 -- shown as 100 %
local BOOK_SIZE = 124
local BOOK_ABOVE = 72 -- how far the book rises above the frame
local BAR_LEFT, BAR_RIGHT, BAR_HEIGHT = 130, 26, 18
local ROWS_TOP, BOTTOM = 136, 10 -- above the first and below the last part
local NUMBERS_HEIGHT, AVERAGES_HEIGHT, LINE_HEIGHT, FOOTER_HEIGHT = 50, 14, 24, 32
local DEFAULT_SECONDS = 30
local FADE_SECONDS = 0.5
local LATE_JOIN_SECONDS = 90 -- shorter differences are loading time, not a late join

local NEVER = 0
ns.SUMMARY_TIMES = {
    { key = 5, label = "5 s" },
    { key = 10, label = "10 s" },
    { key = 30, label = "30 s" },
    { key = 60, label = "60 s" },
    { key = NEVER, label = "Never" },
}
ns.Localize(ns.SUMMARY_TIMES)

-- What can be switched off, each on its own.
ns.SUMMARY_PARTS = {
    { key = "honor", label = "Honor" },
    { key = "rank", label = "Rank points" },
    { key = "marks", label = "Marks" },
    { key = "kills", label = "KB / HK / D" },
    { key = "averages", label = "Your averages (Ø)" },
    { key = "rankBar", label = "Rank bar" },
    { key = "reputationBar", label = "Reputation bar" },
    { key = "record", label = "W/L of the time range" },
    { key = "honorRate", label = "Honor per hour" },
    { key = "damage", label = "Damage and healing" },
}
ns.Localize(ns.SUMMARY_PARTS)

-- For the button in the options.
local EXAMPLE = {
    name = "Arathi Basin", result = "win", duration = 1122,
    gains = { honor = 486, rank = 100, ["mark:ab"] = 3, ["rep:ab"] = 148 },
    score = { killingBlows = 5, honorableKills = 31, deaths = 4, damageDone = 84210, healingDone = 12650 },
}

local RESULTS = {
    win = { text = "VICTORY", color = { 1, 0.82, 0 }, glow = { 0.85, 0.45, 0 } },
    loss = { text = "DEFEAT", color = { 1, 0.27, 0.22 }, glow = { 0.7, 0.05, 0.05 } },
    draw = { text = "DRAW", color = { 0.85, 0.85, 0.9 }, glow = { 0.4, 0.4, 0.5 } },
    left = { text = "LEFT EARLY", color = { 0.7, 0.7, 0.75 }, glow = { 0.3, 0.3, 0.35 } },
    unknown = { text = "FINISHED", color = { 0.85, 0.85, 0.9 }, glow = { 0.4, 0.4, 0.5 } },
}
ns.Localize(RESULTS)

local frame
local shownMatch
local result, resultGlow, subtitle
local PaintResult, Fill
local rows -- the parts below the result: { frame, height }
local numbers = {}
local damage, footer
local rankBar, reputationBar
local settings
local remaining = 0 -- seconds until it closes by itself; the clock stops while the mouse is over it
local age = 0

-- The values ---------------------------------------------------------------------------------

local function GetGain(match, key)
    return match.gains[key] or 0
end

-- read(match) returns one or more numbers, or nil if they are unknown.
-- hasAverage: rank points and marks are fixed by the result, so their average says nothing.
local NUMBERS = {
    {
        key = "honor", label = "Honor", width = 125, isChange = true, hasAverage = true,
        read = function(match) return { GetGain(match, "honor") } end,
    },
    {
        key = "rank", label = "Rank points", width = 125, isChange = true,
        read = function(match) return { GetGain(match, "rank") } end,
    },
    {
        key = "marks", label = "Marks", width = 95, isChange = true,
        read = function(match, bg) return bg and { GetGain(match, "mark:" .. bg.key) } end,
    },
    {
        key = "kills", label = "KB / HK / D", width = 195, hasAverage = true,
        read = function(match)
            local score = match.score
            if score and score.killingBlows and score.honorableKills and score.deaths then
                return { score.killingBlows, score.honorableKills, score.deaths }
            end
        end,
    },
}
ns.Localize(NUMBERS)

-- One line below the numbers, with averages, too.
local DAMAGE = {
    { label = "Damage", read = function(match) return match.score and { match.score.damageDone } end },
    { label = "Healing", read = function(match) return match.score and { match.score.healingDone } end },
}
ns.Localize(DAMAGE)

local function IsPartShown(key)
    return not settings.hiddenParts[key]
end

local function FormatNumbers(values, isChange)
    local parts = {}
    for index, value in ipairs(values) do
        parts[index] = (isChange and value > 0 and "+" or "") .. ns.FormatAverage(value)
    end
    return table.concat(parts, " / ")
end

-- The player's average in this battleground up to and including this game, or nil without a value.
-- Games left early do not count.
local function GetAverage(info, match, bg)
    local sums, games = {}, 0
    for _, other in ipairs(ns.char.matches) do
        if other.name == match.name and other.start <= match.start and other.result ~= "left" then
            local values = info.read(other, bg)
            if values and values[1] then
                games = games + 1
                for index, value in ipairs(values) do
                    sums[index] = (sums[index] or 0) + value
                end
            end
        end
    end
    if games == 0 then
        return nil
    end
    for index, sum in ipairs(sums) do
        sums[index] = sum / games
    end
    return sums
end

local function GetSubtitle(match)
    local own = match.finish - match.start
    local text = ("%s     %s"):format(ns.COLORS.heading:format(L[match.name]), ns.FormatClock(match.duration or own))
    if match.duration and match.duration - own >= LATE_JOIN_SECONDS then
        text = text .. ns.COLORS.muted:format(L["   (played %s)"]:format(ns.FormatClock(own)))
    end
    return text
end

local function GetRange()
    return ns.ResolveRange(settings.range)
end

-- The time range and what it brought so far, or nil if nothing of it is switched on.
local function GetFooter(bg)
    local range = GetRange()
    local parts = { ns.GetRangeLabel(range) }
    if bg and IsPartShown("record") then
        parts[2] = ns.FormatLabeled(bg.key:upper() .. " W/L", ns.FormatRecord(ns.GetRecord(range, bg)))
    end
    local rate = IsPartShown("honorRate") and ns.GetHonorPerHour(range, ns.db.mini.honorRateBasis)
    parts[#parts + 1] = rate and ns.FormatLabeled(L["Honor/h"], ns.Format(rate)) or nil
    return #parts > 1 and table.concat(parts, "        ") or nil
end

-- "Damage  84.210   Ø 71.300        Healing  12.650   Ø 9.800", or nil if the scoreboard is unknown.
local function GetDamage(match, bg)
    local parts = {}
    for _, info in ipairs(DAMAGE) do
        local values = info.read(match)
        if values and values[1] then
            local average = IsPartShown("averages") and GetAverage(info, match, bg)
            parts[#parts + 1] = ns.FormatLabeled(info.label, ns.Format(values[1])) .. (average and
                ns.COLORS.muted:format("   " .. ns.AVERAGE .. " " .. ns.Format(average[1])) or "")
        end
    end
    return #parts > 0 and table.concat(parts, "        ") or nil
end

-- The window ---------------------------------------------------------------------------------

local function CreateText(parent, fontObject, x, y, size, setFont)
    local text = ns.CreateFontString(parent, fontObject)
    if size then
        setFont(text, size)
    end
    text:SetPoint("CENTER", parent, "TOP", x, y)
    return text
end

local function CreateGlow(parent, x, y, width, height)
    local glow = parent:CreateTexture(nil, "ARTWORK", nil, 0)
    glow:SetTexture(MEDIA .. "Glow")
    glow:SetSize(width, height)
    glow:SetPoint("CENTER", parent, "TOP", x, y)
    return glow
end

-- A part below the result. Its place depends on what else is shown.
local function CreateRow(height)
    local row = CreateFrame("Frame", nil, frame)
    row:SetSize(WIDTH, height)
    rows[#rows + 1] = { frame = row, height = height }
    ns.ui.regions["summary.row" .. #rows] = row -- numbers, damage, rank, reputation, footer
    return row
end

-- Puts the rows that have something to show below each other and fits the window.
local function Layout()
    local y = ROWS_TOP
    for _, row in ipairs(rows) do
        row.frame:SetShown(row.isShown)
        if row.isShown then
            row.frame:ClearAllPoints()
            row.frame:SetPoint("TOPLEFT", 0, -y)
            y = y + row.height
        end
    end
    frame:SetSize(WIDTH, y + BOTTOM)
end

-- Lines above and below the result.
local function CreateResultLines()
    local lines = {}
    for index, y in ipairs({ -52, -112 }) do
        local line = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        line:SetTexture(MEDIA .. "Fade")
        line:SetSize(WIDTH - 40, 2)
        line:SetPoint("TOP", 0, y)
        lines[index] = line
    end
    ns.Paint(function(style)
        for _, line in ipairs(lines) do
            line:SetVertexColor(style.ornament[1], style.ornament[2], style.ornament[3])
        end
    end)
end

-- Returns a function that shows a bar with its name in front. Without a bar it hides the line.
local function CreateBarLine()
    local row = CreateRow(LINE_HEIGHT)
    local y = -LINE_HEIGHT / 2
    local label = ns.CreateFontString(row, "GameFontNormal")
    label:SetPoint("LEFT", row, "TOPLEFT", 26, y)
    local info = rows[#rows]
    local ShowBar = ns.CreateGainBar(row, BAR_LEFT, y, WIDTH - BAR_LEFT - BAR_RIGHT, BAR_HEIGHT,
        "GameFontHighlight")
    -- key: what the bar counts, to find its gains in the battleground and in the time range.
    -- hasNoGain: leaves them out.
    return function(name, bar, needed, match, key, hasNoGain)
        info.isShown = bar ~= nil
        label:SetText(bar and ns.COLORS.label:format(name) or "")
        if not bar then
            ShowBar()
            return
        end
        local range = GetRange()
        local change = ns.GetRangeTotals(range)[key]
        local rangeGain, lastGain = change and change[1] or 0, math.max(0, GetGain(match, key))
        if hasNoGain then
            rangeGain, lastGain = 0, 0
        end
        local gains = { lastGain > 0 and ns.FormatChange(lastGain) or nil }
        if rangeGain > lastGain then
            gains[#gains + 1] = ("%s %s"):format(ns.GetRangeLabel(range), ns.FormatChange(rangeGain))
        end
        if #gains > 0 then
            bar.text = ("%s (%s)"):format(bar.text, table.concat(gains, ", "))
        end
        ShowBar(bar, needed, rangeGain, lastGain)
    end
end

local function Close()
    frame:Hide()
end

-- Fades in, and out again when its time is over.
local function OnUpdate(_, elapsed)
    age = age + elapsed
    local alpha = math.min(1, age / FADE_SECONDS)
    if settings.seconds == NEVER then
        frame:SetAlpha(alpha)
        return
    end
    if not frame:IsMouseOver() and not ns.IsWindowHelpOpen() then
        remaining = remaining - elapsed
    else
        remaining = math.max(remaining, FADE_SECONDS)
    end
    if remaining <= 0 then
        Close()
        return
    end
    frame:SetAlpha(math.min(alpha, remaining / FADE_SECONDS))
end

local function LoadSettings()
    if type(ns.db.summary) ~= "table" then
        -- In 0.4.0 this was one choice: "stay", "timed" or "off".
        ns.db.summary = { isShown = ns.db.summary ~= "off" }
    end
    settings = ns.db.summary
    settings.seconds = settings.seconds or DEFAULT_SECONDS
    settings.range = ns.GetValidRange(settings.range or "dashboard")
    if not settings.canFollow then -- once: the default used to be the range of the mini view
        settings.canFollow = true
        settings.range = settings.range == "mini" and "dashboard" or settings.range
    end
    settings.size = settings.size or 1
    settings.hiddenParts = settings.hiddenParts or {}
end

-- Called by Core.lua once the saved data is available.
function ns.StartSummary()
    LoadSettings()
    frame = CreateFrame("Button", "ForeverPvPCompanionSummary", UIParent)
    frame:Hide()
    frame:SetSize(WIDTH, 300) -- the height follows from what is shown
    frame:SetScale(SCALE * settings.size)
    frame:SetFrameStrata("DIALOG") -- above the dashboard, which has the button for the example
    frame:SetClampedToScreen(true)
    ns.ui.regions["summary.window"] = frame
    frame:SetClampRectInsets(0, 0, BOOK_ABOVE, 0)
    ns.MakeMovable(frame, ns.db, "summaryPosition", 0, 120)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", Close)
    frame:SetScript("OnUpdate", OnUpdate)
    frame:SetScript("OnHide", function() ns.UpdateMessages() end) -- they have more room now
    tinsert(UISpecialFrames, "ForeverPvPCompanionSummary") -- closes with Escape

    ns.AddWindowBackground(frame)
    CreateResultLines()

    local bookGlow = CreateGlow(frame, 0, BOOK_ABOVE - BOOK_SIZE / 2, 230, 200)
    local book = frame:CreateTexture(nil, "OVERLAY")
    book:SetTexture(MEDIA .. "Book")
    book:SetSize(BOOK_SIZE, BOOK_SIZE)
    book:SetPoint("TOP", 0, BOOK_ABOVE)

    resultGlow = CreateGlow(frame, 0, -82, 440, 90)
    result = CreateText(frame, "GameFontNormal", 0, -82, 46, ns.SetTitleFont)
    subtitle = CreateText(frame, "GameFontHighlight", 0, -126)
    local glows = { bookGlow }
    rows = {}
    local numbersRow = CreateRow(NUMBERS_HEIGHT)
    for index, info in ipairs(NUMBERS) do
        local column = CreateFrame("Frame", nil, numbersRow)
        column:SetSize(info.width, NUMBERS_HEIGHT + AVERAGES_HEIGHT)
        glows[#glows + 1] = CreateGlow(column, 0, -18, index == #NUMBERS and 210 or 120, 60)
        numbers[index] = {
            frame = column,
            value = CreateText(column, "GameFontHighlight", 0, -18, 27, ns.SetNumberFont),
            label = CreateText(column, "GameFontNormal", 0, -40),
            average = CreateText(column, "GameFontHighlightSmall", 0, -54),
        }
    end
    ns.Paint(function(style)
        for _, glow in ipairs(glows) do
            glow:SetVertexColor(style.glow[1], style.glow[2], style.glow[3], 0.75)
        end
    end)
    damage = CreateText(CreateRow(LINE_HEIGHT), "GameFontHighlight", 0, -LINE_HEIGHT / 2)
    rankBar = CreateBarLine()
    reputationBar = CreateBarLine()
    footer = CreateText(CreateRow(FOOTER_HEIGHT), "GameFontHighlight", 0, -FOOTER_HEIGHT / 2 - 2)
    ns.Paint(function()
        if shownMatch then
            Fill(shownMatch)
        end
    end)
end

local function ShowRank(match)
    local info = IsPartShown("rankBar") and ns.GetRankInfo()
    if not info then
        rankBar()
        return
    end
    local bar = ns.GetRankBar(info)
    if info.renownLevel >= info.maxLevel then
        bar = { fraction = 1, text = L["highest rank"], color = bar.color }
    end
    rankBar(ns.GetRankName(info.renownLevel), bar, info.renownLevelThreshold, match, "rank")
end

function PaintResult(look)
    local shade = ns.style.isLight and 0.62 or 1 -- readable on a light surface, too
    result:SetTextColor(look.color[1] * shade, look.color[2] * shade, look.color[3] * shade)
end

function Fill(match)
    local bg = ns.GetBattlegroundByName(match.name)
    local look = RESULTS[match.result] or RESULTS.unknown
    result:SetText(look.text)
    PaintResult(look)
    resultGlow:SetVertexColor(look.glow[1], look.glow[2], look.glow[3], 0.9)
    subtitle:SetText(GetSubtitle(match))
    local total = 0
    for _, info in ipairs(NUMBERS) do
        total = total + (IsPartShown(info.key) and info.width or 0)
    end
    local x = (WIDTH - total) / 2
    for index, info in ipairs(NUMBERS) do
        local texts = numbers[index]
        local isShown = IsPartShown(info.key)
        texts.frame:SetShown(isShown)
        if isShown then
            texts.frame:ClearAllPoints()
            texts.frame:SetPoint("TOPLEFT", x, 0)
            x = x + info.width
        end
        local values = info.read(match, bg)
        local average = info.hasAverage and IsPartShown("averages") and GetAverage(info, match, bg)
        texts.value:SetText(values and FormatNumbers(values, info.isChange) or "-")
        texts.label:SetText(ns.COLORS.label:format(info.label))
        texts.average:SetText(average and ns.COLORS.muted:format(
            ns.AVERAGE .. " " .. FormatNumbers(average)) or "")
    end
    local numbersRow, damageRow, footerRow = rows[1], rows[2], rows[#rows]
    numbersRow.isShown = total > 0
    numbersRow.height = NUMBERS_HEIGHT + (IsPartShown("averages") and AVERAGES_HEIGHT or 0)
    local damageText = IsPartShown("damage") and GetDamage(match, bg)
    damageRow.isShown = damageText and true or false
    damage:SetText(damageText or "")
    ShowRank(match)
    local bar, needed, standing
    if bg and IsPartShown("reputationBar") then
        bar, needed, standing = ns.GetReputationBar(bg)
    end
    if bar and needed > 0 then
        bar.text = standing .. "  " .. bar.text
    end
    reputationBar(L["Rep"], bar, needed, match, bg and "rep:" .. bg.key, needed == 0)
    local footerText = GetFooter(bg)
    footerRow.isShown = footerText ~= nil
    footer:SetText(footerText or "")
    Layout()
    ns.UpdateMessages() -- the size may have changed
end

-- Moves the window down if a message at the top of the screen would have no room above the book. Not saved, so the
-- place the player has chosen is kept for later.
local function LeaveRoom()
    local limit, left, top = ns.GetSummaryLimit(), frame:GetLeft(), frame:GetTop()
    if not (limit and left) then
        return
    end
    local scale = frame:GetEffectiveScale()
    local highest = limit / scale - BOOK_ABOVE
    local middle = UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2 / scale
    if top > highest and left < middle and left + WIDTH > middle then -- the messages stand in the middle
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, highest)
    end
end

local function Show(match)
    shownMatch = match
    Fill(match)
    LeaveRoom()
    age = 0
    remaining = settings.seconds
    frame:SetAlpha(0)
    frame:Show()
    ns.UpdateMessages()
end

-- The frame, and how far the book rises above it.
function ns.GetSummaryFrame()
    return frame, BOOK_ABOVE
end

-- Called by Recorder.lua after the player has left a battleground and it was saved.
function ns.OnMatchFinished(match)
    if settings.isShown then
        Show(match)
    end
end

-- Called by Recorder.lua when more rewards have arrived. The time until it closes goes on.
function ns.OnMatchChanged(match)
    if frame:IsShown() and shownMatch == match then
        Fill(match)
    end
end

function ns.HideSummary()
    Close()
end

function ns.SetSummarySize(size)
    settings.size = size
    ns.ScaleWindow(frame, ns.db, "summaryPosition", SCALE * size)
    ns.UpdateMessages()
end

-- Shows a change of the options right away.
function ns.UpdateSummary()
    if frame:IsShown() then
        Fill(shownMatch)
    end
end

function ns.ShowSummaryExample()
    EXAMPLE.finish = time()
    EXAMPLE.start = EXAMPLE.finish - EXAMPLE.duration
    Show(EXAMPLE)
end

-- /fpc summary: the last battleground again. Rank and reputation show the current state.
function ns.commands.summary()
    local match = ns.ready and ns.char.matches[#ns.char.matches]
    if match then
        Show(match)
    else
        ns.Print(L["no battleground recorded yet."])
    end
end
