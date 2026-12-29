-- The page "Guide" of the dashboard, behind the question mark: setup, PvP Primer, addon help and all terms. The texts
-- are in GuideTexts.lua. A link in a text shows its first sentence under the mouse, a click opens it.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local MARGIN, GAP, TOP, HEIGHT = 18, 10, 92, 474
local LIST_WIDTH, ENTRY_HEIGHT, SECTION_GAP = 190, 19, 8
local CONTENT_WIDTH = 784 - LIST_WIDTH - GAP
local BAR_HEIGHT = 36 -- with "Back" and the search field
local LEFT, WIDTH = 16, CONTENT_WIDTH - 46
local LETTERS_HEIGHT = 26
local INDENT = 14 -- of the points of a list
local MAX_HISTORY = 50

local currentKey = "why" -- of the open chapter or term
local history = {} -- { key, offset }, the newest last
local query = ""
local Update, ShowCurrent
local GetOffset = function() return 0 end

-- Links ------------------------------------------------------------------------------------------

local function ShowLinkTooltip(owner, key)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    ui.SetTooltipTitle(ns.GetGuideTitle(key))
    GameTooltip:AddLine(ns.GetGuideSummary(key), 1, 1, 1, true)
    GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to read more."]))
    GameTooltip:Show()
end

-- Makes the links in the texts of a frame work, see ns.FormatGuideText.
function ns.SetGuideLinks(frame)
    frame:SetHyperlinksEnabled(true)
    frame:SetScript("OnHyperlinkEnter", function(_, link)
        local key = ns.ReadGuideLink(link)
        if key then
            ShowLinkTooltip(frame, key)
        end
    end)
    frame:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnHyperlinkClick", function(_, link)
        local key = ns.ReadGuideLink(link)
        GameTooltip:Hide()
        if key then
            ns.OpenGuide(key)
        end
    end)
end

-- Opens a chapter or a term, from anywhere in the addon.
function ns.OpenGuide(key)
    key = key or currentKey
    if ns.IsWindowHelp(key) then -- speech bubbles instead of a chapter
        ns.ExplainPage(key)
        return
    end
    if key ~= currentKey then
        history[#history + 1] = { key = currentKey, offset = GetOffset() }
        if #history > MAX_HISTORY then
            table.remove(history, 1)
        end
    end
    currentKey = key
    ns.OpenDashboard(ns.GUIDE_PAGE)
    if ShowCurrent then
        ShowCurrent()
    end
end

local function GoBack()
    local last = table.remove(history)
    if last then
        currentKey = last.key
        ShowCurrent(last.offset)
    end
end

-- The picture "How it all belongs together" ------------------------------------------------------

local KIND_COLORS = { honor = { 0.87, 0.72, 0.38 }, mark = { 0.44, 0.74, 0.96 }, rankpoints = { 0.72, 0.58, 1 },
    reputation = { 0.4, 0.82, 0.5 } }
local BOX_HEIGHT, BOX_STEP, BOX_TOP = 46, 62, 24

local function GetHonorNote()
    return L["you: %s of %s"]:format(ns.Format(ns.char.last.honor or 0), ns.Format(25000))
end

local function GetRankNote()
    local info = ns.GetRankInfo()
    return info and L["you: Rank "] .. info.renownLevel or L["raise your rank"]
end

local COLUMNS = {
    { title = "You play", x = 0, width = 152, top = 31, step = 78, boxes = {
        { key = "battlegrounds", title = "Battlegrounds", note = "Warsong Gulch and more",
          gives = { "honor", "mark", "rankpoints", "reputation" } },
        { key = "field", title = "Weekly quests", note = "Field of Honor", gives = { "honor", "rankpoints" } },
        { key = "world", title = "Open world", note = "honor for kills", gives = { "honor" } },
    } },
    { title = "You collect", x = 194, width = 158, top = 0, step = BOX_STEP, boxes = {
        { key = "honor", title = "Honor", note = GetHonorNote, gives = { "bluepiece", "upgrade", "ranks" } },
        { key = "mark", title = "Marks", note = "one kind per battleground", gives = { "bluepiece", "ranks" } },
        { key = "rankpoints", title = "Rank points", note = GetRankNote, gives = { "upgrade", "ranks" } },
        { key = "reputation", title = "Reputation", note = "one faction each", gives = { "factionitems" } },
    } },
    { title = "You get", x = 390, width = 148, top = 0, step = BOX_STEP, boxes = {
        { key = "bluepiece", title = "Blue gear", note = "honor and marks, no rank" },
        { key = "upgrade", title = "Epic upgrade", note = "blue piece, honor, rank" },
        { key = "ranks", title = "Rank items", note = "insignia, cloak, mounts" },
        { key = "factionitems", title = "Faction items", note = "reputation and gold" },
    } },
}
ns.Localize(COLUMNS)

local function CreateDiagram(parent)
    local holder = CreateFrame("Frame", nil, parent)
    local height = BOX_TOP + 3 * BOX_STEP + BOX_HEIGHT
    holder:SetSize(WIDTH, height)
    local places, updaters = {}, {}
    for _, column in ipairs(COLUMNS) do
        ui.CreateCaption(holder, "GameFontNormal", "CENTER", column.x + column.width / 2, 8, "heading", column.title)
        for index, box in ipairs(column.boxes) do
            local y = BOX_TOP + column.top + (index - 1) * column.step
            local button = ui.CreatePanel(holder, column.x, y, column.width, BOX_HEIGHT, nil, "Button")
            ui.CreateCaption(button, "GameFontNormal", "CENTER", column.width / 2, 15, "label", box.title)
            local note = ui.CreateText(button, "GameFontHighlightSmall", "CENTER", column.width / 2, 32)
            updaters[#updaters + 1] = function()
                note:SetText(ns.COLORS.muted:format(type(box.note) == "function" and box.note() or box.note))
            end
            button:SetScript("OnClick", function() ns.OpenGuide(box.key) end)
            button:SetScript("OnEnter", function() ShowLinkTooltip(button, box.key) end)
            button:SetScript("OnLeave", function() GameTooltip:Hide() end)
            places[box.key] = { left = column.x, right = column.x + column.width, middle = y + BOX_HEIGHT / 2 }
        end
    end
    -- Lines in the color of what is earned or spent; those that end at one box arrive a little apart.
    local arrivals = {}
    for _, column in ipairs(COLUMNS) do
        for _, box in ipairs(column.boxes) do
            for _, target in ipairs(box.gives or {}) do
                local color = KIND_COLORS[target] or KIND_COLORS[box.key]
                local from, to = places[box.key], places[target]
                arrivals[target] = (arrivals[target] or 0) + 1
                local y = to.middle - 8 + arrivals[target] * 5
                local line = holder:CreateLine(nil, "ARTWORK")
                line:SetThickness(1.5)
                line:SetStartPoint("TOPLEFT", holder, from.right + 1, -from.middle)
                line:SetEndPoint("TOPLEFT", holder, to.left - 4, -y)
                local dot = holder:CreateTexture(nil, "OVERLAY")
                dot:SetTexture(MEDIA .. "Dot")
                dot:SetSize(7, 7)
                dot:SetPoint("CENTER", holder, "TOPLEFT", to.left - 4, -y)
                ns.Paint(function(style)
                    local shade = style.isLight and 0.65 or 1 -- visible on a light surface, too
                    line:SetColorTexture(color[1] * shade, color[2] * shade, color[3] * shade, 0.85)
                    dot:SetVertexColor(color[1] * shade, color[2] * shade, color[3] * shade, 1)
                end)
            end
        end
    end
    return holder, height, function()
        for _, update in ipairs(updaters) do
            update()
        end
    end
end

-- Other pictures ---------------------------------------------------------------------------------

-- The map of a battleground at the right edge, the texts stand next to it.
local MAP_WIDTH, MAP_HEIGHT, MAP_GAP = 250, 340, 18
local function CreateMap(parent, block)
    local holder, width, height, UpdateMap = ns.CreateMapPicture(parent, block.map, MAP_WIDTH, MAP_HEIGHT)
    return holder, height, UpdateMap, width
end

-- Bars side by side, each with its number above and a note below.
local function CreateBars(parent, block)
    local BARS_HEIGHT, SPACE = 82, 12
    local holder = ui.CreatePanel(parent, 0, 0, WIDTH, BARS_HEIGHT, block.title)
    local width = (WIDTH - 28 - (#block.bars - 1) * SPACE) / #block.bars
    local updaters = {}
    for index, bar in ipairs(block.bars) do
        local x = 14 + (index - 1) * (width + SPACE)
        ui.CreateText(holder, "GameFontHighlightSmall", "CENTER", x + width / 2, 38):SetText(bar[1])
        local ShowBar = ns.CreateGainBar(holder, x, -52, width, 10, "GameFontHighlightSmall")
        updaters[index] = function() ShowBar({ fraction = bar[2], text = "", color = ns.style.rank }) end
        ui.CreateCaption(holder, "GameFontHighlightSmall", "CENTER", x + width / 2, 68, "muted", bar[3])
    end
    return holder, BARS_HEIGHT, function()
        for _, update in ipairs(updaters) do
            update()
        end
    end
end

local function CreateButtons(parent, block)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(WIDTH, 24)
    local x = 0
    for _, info in ipairs(block.buttons) do
        local button = ui.CreateTextButton(holder, x, 12, info[1], info[2], x == 0)
        x = x + button:GetWidth() + 8
    end
    return holder, 24
end

-- A chapter --------------------------------------------------------------------------------------

-- One frame for all chapters. Returns the area and function(chapter), which shows a chapter.
local function CreateChapterView(panel)
    local area, content, scroll = ui.CreateScrollArea(panel, BAR_HEIGHT, CONTENT_WIDTH, HEIGHT - BAR_HEIGHT - 6)
    ns.SetGuideLinks(content)
    local texts = ui.CreateTextList(content)
    local title = ui.CreateText(content, "GameFontNormal", "TOPLEFT", LEFT, 8, 18)
    local created = {} -- by block: { frame, height, Update }
    local function GetPart(block)
        if not created[block] then
            local create = block.map and CreateMap or block.bars and CreateBars
                or block.diagram and CreateDiagram or CreateButtons
            local frame, height, UpdatePart, width = create(content, block)
            created[block] = { frame = frame, height = height, Update = UpdatePart, width = width }
        end
        return created[block]
    end

    return area, function(chapter)
        texts.Begin()
        for _, part in pairs(created) do
            part.frame:SetShown(false)
        end
        title:SetText(ns.COLORS.label:format(chapter.title))
        local y = 38
        local mapWidth, mapBottom = 0, 0
        local function AddText(line)
            local width = y < mapBottom and WIDTH - mapWidth - MAP_GAP or WIDTH
            local heading, point = line:match("^# (.+)$"), line:match("^%- (.+)$")
            if heading then
                y = y + 6
                y = y + texts.Add(GameFontNormal, ns.COLORS.heading:format(heading), LEFT, y, width) + 6
            elseif point then
                texts.AddDot(LEFT + 4, y + 7)
                y = y + texts.Add(GameFontHighlight, ns.FormatGuideText(point), LEFT + INDENT, y, width - INDENT) + 5
            else
                y = y + texts.Add(GameFontHighlight, ns.FormatGuideText(line), LEFT, y, width) + 8
            end
        end
        for _, block in ipairs(chapter) do
            if type(block) == "function" then
                block = block()
            end
            if type(block) == "string" then
                for line in block:gmatch("[^\n]+") do
                    AddText(line)
                end
            elseif block then
                local part = GetPart(block)
                y = math.max(y, mapBottom) + 4
                part.frame:ClearAllPoints()
                part.frame:SetPoint("TOPLEFT", LEFT + (part.width and WIDTH - part.width or 0), -y)
                part.frame:SetShown(true)
                if part.Update then
                    part.Update()
                end
                if block.map then
                    mapWidth, mapBottom = part.width, y + part.height + 6
                else
                    y = y + part.height + 10
                end
            end
        end
        texts.End()
        scroll.SetHeight(math.max(y, mapBottom) + 10)
    end, scroll
end

-- All terms --------------------------------------------------------------------------------------

local function CreateTermView(panel)
    local holder = CreateFrame("Frame", nil, panel)
    holder:SetAllPoints()
    local top = BAR_HEIGHT + LETTERS_HEIGHT
    local _, content, scroll = ui.CreateScrollArea(holder, top, CONTENT_WIDTH, HEIGHT - top - 6)
    ns.SetGuideLinks(content)
    local texts = ui.CreateTextList(content)
    local light = content:CreateTexture(nil, "BACKGROUND")
    local places, buttons, letters = {}, {}, {} -- the top of each term; its button; the first term of each letter
    for _, term in ipairs(ns.GUIDE_TERMS) do
        local letter = ns.GetSortText(term.title):sub(1, 1):upper()
        if not letters[letter] then
            letters[letter] = term.key
            letters[#letters + 1] = letter
        end
        if term.run then
            local button = CreateFrame("Button", nil, content)
            local text = ns.CreateFontString(button, "GameFontHighlightSmall")
            text:SetPoint("CENTER")
            ns.Paint(function() text:SetText(ns.COLORS.heading:format(term.label)) end)
            button:SetSize(text:GetStringWidth() + 10, 18)
            ns.AddHover(button, 3)
            button:SetScript("OnClick", term.run)
            buttons[term.key] = button
        end
    end
    for index, letter in ipairs(letters) do
        local button = CreateFrame("Button", nil, holder)
        button:SetSize(22, 20)
        button:SetPoint("TOPLEFT", LEFT - 6 + (index - 1) * 25, -BAR_HEIGHT - 2)
        ns.AddHover(button, 3)
        local text = ns.CreateFontString(button, "GameFontNormal")
        text:SetPoint("CENTER")
        ns.Paint(function() text:SetText(ns.COLORS.heading:format(letter)) end)
        button:SetScript("OnClick", function() scroll.ScrollTo(places[letters[letter]] - 6) end)
    end

    return holder, function()
        texts.Begin()
        light:SetShown(false)
        local y = 10
        for _, term in ipairs(ns.GUIDE_TERMS) do
            local start = y
            places[term.key] = y
            y = y + texts.Add(GameFontNormal, ns.COLORS.label:format(term.title), LEFT, y, WIDTH - 120) + 5
            if buttons[term.key] then
                buttons[term.key]:ClearAllPoints()
                buttons[term.key]:SetPoint("TOPRIGHT", content, "TOPLEFT", LEFT + WIDTH, -start + 3)
            end
            local text = type(term.text) == "function" and term.text() or term.text
            y = y + texts.Add(GameFontHighlight, ns.FormatGuideText(text), LEFT, y, WIDTH) + 5
            local others = {}
            for key in term.see:gmatch("%S+") do
                others[#others + 1] = ("[%s|%s]"):format(ns.GetGuideTitle(key), key)
            end
            y = y + texts.Add(GameFontHighlightSmall, ns.COLORS.muted:format(L["See also  "])
                .. ns.FormatGuideText(table.concat(others, ",  ")), LEFT, y, WIDTH) + 16
            if term.key == currentKey then
                ns.SetTone(light, "selected", 0.25, true)
                light:ClearAllPoints()
                light:SetPoint("TOPLEFT", LEFT - 8, -(start - 6))
                light:SetSize(WIDTH + 14, y - start - 2)
                light:SetShown(true)
            end
        end
        texts.End()
        scroll.SetHeight(y + 4)
    end, scroll, places
end

-- The list on the left ---------------------------------------------------------------------------

local function GetOpenSection()
    local chapter = ns.GetGuideChapter(currentKey)
    return not ns.GetGuideTerm(currentKey) and chapter and chapter.section or "terms"
end

-- What the list shows: only the open section has its chapters below it.
local function GetEntries()
    local open, entries = GetOpenSection(), {}
    for _, section in ipairs(ns.GUIDE_SECTIONS) do
        entries[#entries + 1] = { label = section.label, isSection = true, key = section.chapter,
            isOpen = section.key == open and (open == "terms" or open ~= "basics" and section.chapter == currentKey) }
        if section.key == open and section.key == "help" then
            for _, page in ipairs(ns.DASHBOARD_PAGES) do
                if ns.HasHelp(page.key) and ns.IsPageShown(page.key) then
                    entries[#entries + 1] = { label = page.label, page = page.key }
                end
            end
        end
        for _, other in ipairs(ns.GUIDE_CHAPTERS) do
            local isListed = other.section == section.key and (section.key == "help" and other.key ~= "help"
                or section.key == "basics")
            if isListed and section.key == open then
                entries[#entries + 1] = { label = other.title, key = other.key, isOpen = other.key == currentKey,
                    indent = other.parent and 14 or 0 }
            end
        end
    end
    return entries
end

local function CreateList(page)
    local panel = ui.CreatePanel(page, MARGIN, TOP, LIST_WIDTH, HEIGHT)
    local rows = {}
    local function GetRow(index)
        if not rows[index] then
            local button = CreateFrame("Button", nil, panel)
            button:SetSize(LIST_WIDTH - 12, ENTRY_HEIGHT)
            local selection, edge = ns.CreateBox(button, 5, "BORDER", 0)
            ns.SetTone(edge, "raise", 0)
            ns.AddHover(button, 5)
            local text = ns.CreateFontString(button, "GameFontNormal")
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
            rows[index] = { button = button, selection = selection, text = text }
        end
        return rows[index]
    end
    return function()
        local entries, y = GetEntries(), 6
        for index, entry in ipairs(entries) do
            local row = GetRow(index)
            y = y + (entry.isSection and index > 1 and SECTION_GAP or 0)
            row.button:ClearAllPoints()
            row.button:SetPoint("TOPLEFT", 6, -y)
            row.button:SetShown(true)
            y = y + ENTRY_HEIGHT
            local x = entry.isSection and 8 or 16 + (entry.indent or 0)
            row.text:SetFontObject(entry.isSection and GameFontNormal or GameFontHighlightSmall)
            ns.RegisterText(row.text, entry.isSection == true)
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", x, 0)
            row.text:SetWidth(LIST_WIDTH - 14 - x)
            row.text:SetText(entry.isSection and ns.COLORS.heading:format(entry.label) or entry.label)
            ns.SetTone(row.selection, "selected", 0.55)
            row.selection:SetShown(entry.isOpen == true)
            row.button:SetScript("OnClick", function()
                if entry.page then
                    ns.ExplainPage(entry.page)
                else
                    ns.OpenGuide(entry.key)
                end
            end)
        end
        for index = #entries + 1, #rows do
            rows[index].button:SetShown(false)
        end
    end
end

-- The page ---------------------------------------------------------------------------------------

-- Chapters first, so that "Honor" the term does not hide "Honor" in a title.
local function GetTerms()
    local terms = {}
    for _, chapter in ipairs(ns.GUIDE_CHAPTERS) do
        terms[#terms + 1] = { label = chapter.title, key = chapter.key }
    end
    for _, term in ipairs(ns.GUIDE_TERMS) do
        terms[#terms + 1] = { label = term.title, key = term.key, kind = L["Term"] }
    end
    return terms
end

-- "PvP Primer / Battlegrounds"
local function GetPath()
    local chapter, parts = not ns.GetGuideTerm(currentKey) and ns.GetGuideChapter(currentKey), {}
    for _, section in ipairs(ns.GUIDE_SECTIONS) do
        if section.key == GetOpenSection() then
            parts[1] = section.label
        end
    end
    if chapter and chapter.parent then
        parts[2] = ns.GetGuideTitle(chapter.parent)
    end
    return table.concat(parts, " / ")
end

ns.pages[ns.GUIDE_PAGE] = function(page)
    local ShowList = CreateList(page)
    local panel = ui.CreatePanel(page, MARGIN + LIST_WIDTH + GAP, TOP, CONTENT_WIDTH, HEIGHT)
    local back = ui.CreateTextButton(panel, 12, 20, L["Back"], GoBack)
    local path = ui.CreateText(panel, "GameFontHighlightSmall", "LEFT", 72, 20)
    local toSetup = ui.CreateTextButton(panel, 72, 20, L["Back to the setup"], function() ns.ReturnToSetup() end, true)
    local ShowSearch = ui.CreateSearchBox(panel, CONTENT_WIDTH - 14, 20, 210, L["Search chapters and terms"],
        function() return query end, function(text) query = text end, GetTerms, function(term)
            query = ""
            ns.OpenGuide(term.key)
        end)
    local chapterArea, ShowChapter, chapterScroll = CreateChapterView(panel)
    local termArea, ShowTerms, termScroll, places = CreateTermView(panel)
    local function IsTermPage() return GetOpenSection() == "terms" end

    GetOffset = function() return (IsTermPage() and termScroll or chapterScroll).GetOffset() end
    Update = function()
        local isTerms = IsTermPage()
        back.SetActive(#history > 0)
        path:SetText(ns.COLORS.muted:format(GetPath()))
        path:SetShown(not ns.IsSetupOpen())
        toSetup:SetShown(ns.IsSetupOpen())
        ShowSearch()
        ShowList()
        chapterArea:SetShown(not isTerms)
        termArea:SetShown(isTerms)
        if isTerms then
            ShowTerms()
        else
            ShowChapter(ns.GetGuideChapter(currentKey))
        end
    end
    -- offset: after "Back", otherwise a chapter begins at its top and a term is scrolled to.
    ShowCurrent = function(offset)
        Update()
        if IsTermPage() then
            termScroll.ScrollTo(offset or (places[currentKey] or 0) - 6)
        else
            chapterScroll.ScrollTo(offset or 0)
        end
    end
    return { Update = function() Update() end, hasNoRanges = true }
end
