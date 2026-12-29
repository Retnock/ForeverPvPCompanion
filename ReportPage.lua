-- The page "Report" of the dashboard, behind the bug in the title bar: bugs and ideas. An addon can neither
-- send anything nor open a browser, so everything here is text to copy: the report, and the places where to paste it.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local ui = ns.ui

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local MARGIN, GAP, TOP, HEIGHT = 18, 10, 92, 474
local LEFT_WIDTH = 384
local RIGHT_WIDTH = 784 - LEFT_WIDTH - GAP
local STEP_X = 46 -- of the texts next to the numbers
local STEP_WIDTH = LEFT_WIDTH - STEP_X - 16
local NUMBER_SIZE = 22
local LINK_HEIGHT = 24
local KIND_HEIGHT, KIND_GAP = 44, 6
local PADDING = 9 -- inside a field
local LINE_HEIGHT = 14
local MAX_LETTERS = 4000

-- What it can be about. hasFacts: the report has everything that helps to find a bug, otherwise only the version.
local KINDS = {
    { key = "bug", label = "Bug", note = "Something does not work",
      step = "Say what happened", question = "What did you do, what did you expect, and what happened instead?",
      copy = "Copy the report", copyNote = "Your text and what the addon knows are on the right. Click it, then "
          .. "Ctrl+C. No name, no realm.",
      title = "The report", heading = "What happened:", hasFacts = true },
    { key = "idea", label = "Idea", note = "Something could be better",
      step = "Describe your idea", question = "What is missing or could be better, and what would it help you with?",
      copy = "Copy your text", copyNote = "Your text is on the right. Click it, then Ctrl+C. No name, no realm.",
      title = "Your text", heading = "Idea:" },
}
ns.Localize(KINDS)

-- urls: by kind, as GitHub has a form for each.
local ISSUES = "https://github.com/Retnock/ForeverPvPCompanion/issues/new?template="
local COMMENTS = "https://www.curseforge.com/wow/addons/forever-pvp-companion/comments"
local LINKS = {
    { label = "GitHub (best)", urls = { bug = ISSUES .. "bug.yml", idea = ISSUES .. "idea.yml" } },
    { label = "CurseForge comments, without a GitHub account", urls = { bug = COMMENTS, idea = COMMENTS } },
}
ns.Localize(LINKS)
local NO_LINK = "Comes with the public release"

local kind = KINDS[1]
local written = "" -- what the player wrote, for both kinds, until the next login or /reload

-- The report ---------------------------------------------------------------------------------

local function AddError(lines)
    local collector, last = ns.GetErrorCollector(), ns.GetLastError()
    if collector then
        lines[#lines + 1] = ("Last error: %s has it, please copy it from there"):format(collector)
    elseif not last then
        lines[#lines + 1] = "Last error: none"
    else
        lines[#lines + 1] = ("Last error (%dx, %s):"):format(last.count, date("%d %b %H:%M", last.stamp))
        lines[#lines + 1] = "  " .. last.text
        for _, line in ipairs(last.stack) do
            lines[#lines + 1] = "    " .. line
        end
    end
end

local function AddFacts(lines)
    local version, build = GetBuildInfo()
    local _, class = UnitClass("player")
    lines[#lines + 1] = ("Game: %s.%s, %s"):format(version, build, GetLocale())
    lines[#lines + 1] = ("Character: %s, level %d, %s"):format(class:sub(1, 1) .. class:sub(2):lower(),
        UnitLevel("player"), (UnitFactionGroup("player")))
    local known = #lines
    AddError(lines)
    for index = known + 1, #lines do
        lines[index] = lines[index]:gsub("|", "||") -- shown as it is, not as a color or link
    end
end

local function GetReport()
    local lines = {
        kind.heading,
        written:find("%S") and written or "(please write it on the left)",
        "",
        "Addon: " .. ns.GetVersion(),
    }
    if kind.hasFacts then
        AddFacts(lines)
    end
    return table.concat(lines, "\n")
end

-- Fields -------------------------------------------------------------------------------------

-- Typing ends with Escape or a click anywhere else, so that the keys move the character again.
local function EndTypingOutside(box, field)
    box:SetScript("OnEscapePressed", function() box:ClearFocus() end)
    box:SetScript("OnHide", function() box:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function()
        box:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        box:HighlightText(0, 0)
    end)
    box:SetScript("OnEvent", function()
        if not field:IsMouseOver() then
            box:ClearFocus()
        end
    end)
end

-- A click selects everything, so only Ctrl+C is missing. The text cannot be changed. Returns a function that shows it.
local function MakeCopyOnly(box, field, onChange)
    local content = ""
    local function Select()
        if content == "" then
            return
        end
        box:SetFocus()
        box:HighlightText()
    end
    EndTypingOutside(box, field)
    box:SetScript("OnEditFocusGained", function()
        box:RegisterEvent("GLOBAL_MOUSE_DOWN")
        box:HighlightText()
    end)
    box:SetScript("OnMouseUp", Select)
    field:SetScript("OnMouseUp", Select)
    box:SetScript("OnTextChanged", function(_, isUserInput)
        if isUserInput then
            box:SetText(content)
            box:HighlightText()
        end
    end)
    return function(text)
        if text == content then
            return -- keeps what is selected
        end
        content = text
        box:SetText(text)
        if box:HasFocus() then
            box:HighlightText()
        end
        if onChange then
            onChange()
        end
    end
end

local function CreateField(parent, x, y, width, height)
    local field = CreateFrame("Frame", nil, parent)
    field:SetPoint("TOPLEFT", x, -y)
    field:SetSize(width, height)
    field:EnableMouse(true)
    ui.CreateSurface(field)
    return field
end

-- Returns a function that shows the link for the current kind.
local function CreateLinkField(parent, y, link)
    local field = CreateField(parent, STEP_X, y, STEP_WIDTH, LINK_HEIGHT)
    local note = ui.CreateCaption(field, "GameFontHighlightSmall", "LEFT", PADDING, LINK_HEIGHT / 2, "muted",
        L[NO_LINK])
    local box = CreateFrame("EditBox", nil, field)
    box:SetAllPoints()
    box:SetFontObject(GameFontHighlightSmall)
    ns.RegisterText(box)
    box:SetTextInsets(PADDING, PADDING, 0, 0)
    box:SetAutoFocus(false)
    local Show = MakeCopyOnly(box, field, function() box:SetCursorPosition(0) end)
    return function()
        local url = link.urls[kind.key]
        note:SetShown(url == nil)
        box:SetShown(url ~= nil)
        Show(url or "")
    end
end

-- Several lines, with a scroll bar as soon as they need more room. Returns the text field, its frame, and a function
-- to call after each change.
local function CreateTextField(parent, x, y, width, height)
    local field = CreateField(parent, x, y, width, height)
    local area, content, scroll = ui.CreateScrollArea(field, 2, width, height - 4)
    local textWidth = width - 2 * PADDING - 6
    local box = CreateFrame("EditBox", nil, content)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    ns.RegisterText(box)
    box:SetPoint("TOPLEFT", PADDING, -PADDING + 2)
    box:SetWidth(textWidth)
    -- The same text once more, invisible: it tells the height right away.
    local measure = content:CreateFontString(nil, "BACKGROUND", "GameFontHighlightSmall")
    measure:SetWidth(textWidth)
    measure:SetAlpha(0)
    measure:SetPoint("TOPLEFT", PADDING, -PADDING)
    measure:SetWordWrap(true)
    local function Measure()
        measure:SetText(box:GetText() .. " ")
        scroll.SetHeight(math.max(height - 4, measure:GetStringHeight() + LINE_HEIGHT + 2 * PADDING))
    end
    -- The cursor stays visible. y: its top, negative downwards.
    box:SetScript("OnCursorChanged", function(_, _, cursorY, _, cursorHeight)
        if not box:HasFocus() then
            return
        end
        local top, view = -cursorY, height - 4
        if top < scroll.GetOffset() then
            scroll.ScrollTo(top)
        elseif top + cursorHeight + 2 * PADDING > scroll.GetOffset() + view then
            scroll.ScrollTo(top + cursorHeight + 2 * PADDING - view)
        end
    end)
    area:SetScript("OnMouseUp", function() field:GetScript("OnMouseUp")() end) -- below the text
    Measure()
    return box, field, Measure, scroll
end

local function CreateWritingField(parent, x, y, width, height, onWrite)
    local box, field, Measure = CreateTextField(parent, x, y, width, height)
    box:SetMaxLetters(MAX_LETTERS)
    EndTypingOutside(box, field)
    field:SetScript("OnMouseUp", function() box:SetFocus() end)
    box:SetScript("OnEditFocusGained", function() box:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    box:SetScript("OnTextChanged", function(_, isUserInput)
        Measure()
        if isUserInput then
            written = box:GetText()
            onWrite()
        end
    end)
end

local function CreateReportField(parent, x, y, width, height)
    local box, field, Measure, scroll = CreateTextField(parent, x, y, width, height)
    -- What is selected as a whole has no cursor to follow.
    box:SetScript("OnCursorChanged", nil)
    return MakeCopyOnly(box, field, function()
        Measure()
        scroll.ScrollTo(0)
    end)
end

-- The page -----------------------------------------------------------------------------------

-- y: middle of the title. Returns a function that shows title and note; the note may have two lines.
local function CreateStep(panel, number, y)
    local dot = panel:CreateTexture(nil, "ARTWORK")
    dot:SetTexture(MEDIA .. "Dot")
    dot:SetSize(NUMBER_SIZE, NUMBER_SIZE)
    dot:SetPoint("CENTER", panel, "TOPLEFT", 27, -y)
    ns.SetTone(dot, "selected")
    local numberText = ui.CreateText(panel, "GameFontHighlightSmall", "CENTER", 27, y)
    numberText:SetText(tostring(number))
    ns.SetBrightness(numberText, 1, true)
    local titleText = ui.CreateText(panel, "GameFontNormal", "LEFT", STEP_X, y)
    local noteText = ui.CreateText(panel, "GameFontHighlightSmall", "TOPLEFT", STEP_X, y + 11)
    noteText:SetWidth(STEP_WIDTH)
    noteText:SetJustifyH("LEFT")
    noteText:SetSpacing(3)
    return function(title, note)
        titleText:SetText(ns.COLORS.label:format(title))
        noteText:SetText(note or "")
    end
end

-- One large button per kind. Returns a function that shows which one is chosen.
local function CreateKinds(parent, y, onChange)
    local width = (STEP_WIDTH - KIND_GAP) / #KINDS
    local updaters = {}
    for index, choice in ipairs(KINDS) do
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(width, KIND_HEIGHT)
        button:SetPoint("TOPLEFT", STEP_X + (index - 1) * (width + KIND_GAP), -y)
        local fill, edge = ns.CreateBox(button, 5, "BACKGROUND", 0)
        ns.AddHover(button, 5)
        local label = ui.CreateText(button, "GameFontNormal", "LEFT", 10, 14)
        ns.RegisterText(label, false)
        local note = ui.CreateText(button, "GameFontHighlightSmall", "LEFT", 10, 31)
        button:SetScript("OnClick", function()
            kind = choice
            onChange()
        end)
        updaters[index] = function()
            local isChosen = choice == kind
            local role = isChosen and "%s" or ns.COLORS.muted
            if isChosen then
                ns.SetTone(fill, "selected")
            else
                ns.SetTone(fill, "well", 0.35)
            end
            ns.SetTone(edge, "raise", isChosen and 0.3 or 0.12)
            ns.SetBrightness(label, 1, isChosen)
            ns.SetBrightness(note, 1, isChosen)
            label:SetText(role:format(choice.label))
            note:SetText(role:format(choice.note))
        end
    end
    return function()
        for _, update in ipairs(updaters) do
            update()
        end
    end
end

ns.pages[ns.REPORT_PAGE] = function(page)
    local left = ui.CreatePanel(page, MARGIN, TOP, LEFT_WIDTH, HEIGHT)
    local right = ui.CreatePanel(page, MARGIN + LEFT_WIDTH + GAP, TOP, RIGHT_WIDTH, HEIGHT)
    local title = ui.CreateText(right, "GameFontNormal", "LEFT", 14, 17)
    ui.CreateCaption(right, "GameFontHighlightSmall", "RIGHT", RIGHT_WIDTH - 14, 17, "muted", L["click, then Ctrl+C"])
    local ShowReport = CreateReportField(right, 14, 34, RIGHT_WIDTH - 28, HEIGHT - 48)
    local Update
    local function OnChange() Update() end

    ui.CreateCaption(left, "GameFontNormal", "LEFT", 14, 17, "heading", L["Report"])
    local ShowFirst = CreateStep(left, 1, 46)
    local ShowKinds = CreateKinds(left, 62, OnChange)
    local ShowWrite = CreateStep(left, 2, 126)
    CreateWritingField(left, STEP_X, 170, STEP_WIDTH, 78, OnChange)
    local ShowCopy = CreateStep(left, 3, 268)
    local ShowLast = CreateStep(left, 4, 330)
    local linkUpdaters = {}
    for index, link in ipairs(LINKS) do
        local y = 351 + (index - 1) * 48
        ui.CreateText(left, "GameFontHighlightSmall", "LEFT", STEP_X, y):SetText(link.label)
        linkUpdaters[index] = CreateLinkField(left, y + 9, link)
    end
    ui.CreateCaption(left, "GameFontHighlightSmall", "LEFT", 14, HEIGHT - 16, "muted",
        L["Nothing is sent by the addon itself."])
    Update = function()
        ShowFirst(L["What is it about?"])
        ShowLast(L["Open one of these and paste it"])
        ShowKinds()
        ShowWrite(kind.step, kind.question)
        ShowCopy(kind.copy, kind.copyNote)
        for _, update in ipairs(linkUpdaters) do
            update()
        end
        title:SetText(ns.FormatBoxTitle(kind.title))
        ShowReport(GetReport())
    end
    return { Update = Update, hasNoRanges = true }
end
