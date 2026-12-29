-- The page "Goals" of the dashboard: all goals in the order of their priority, above them the battleground that brings
-- them forward fastest; on the right the steps of the selected goal, or the form for a new one.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local MARGIN, GAP = 18, 8
local BEST_TOP, BEST_HEIGHT = 92, 34
local BOTTOM = 562
local LIST_TOP = BEST_TOP + BEST_HEIGHT + GAP
local LIST_HEIGHT = BOTTOM - LIST_TOP
local LIST_WIDTH = 516
local DETAILS_LEFT = MARGIN + LIST_WIDTH + GAP
local DETAILS_WIDTH = 784 - LIST_WIDTH - GAP
local DETAILS_HEIGHT = BOTTOM - BEST_TOP
local INNER = DETAILS_WIDTH - 28
local BUTTON_Y = DETAILS_HEIGHT - 22
local ROW_COUNT, ROW_HEIGHT, ROWS_TOP = 6, 61, 8
local SCROLL_DELAY = 0.25 -- seconds per goal, while one is dragged beyond the list
local EXALTED = 8

local selectedKey
local isAdding, showsReached = false, false
local offset = 0 -- goals scrolled past
local Update

-- The best battleground ------------------------------------------------------------------------

local function CreateBest(page)
    local panel, edge = ui.CreatePanel(page, MARGIN, BEST_TOP, LIST_WIDTH, BEST_HEIGHT)
    ui.regions["goals.best"] = panel
    local y = BEST_HEIGHT / 2
    local caption = ui.CreateCaption(panel, "GameFontHighlightSmall", "LEFT", 14, y, "label",
        L["Best battleground now"])
    local name = ns.CreateFontString(panel, "GameFontHighlight")
    name:SetPoint("LEFT", caption, "RIGHT", 12, 0)
    local reason = ns.CreateFontString(panel, "GameFontHighlightSmall")
    ui.SetTooltip(panel, function()
        ui.SetTooltipTitle(L["Best battleground now"])
        GameTooltip:AddLine(L["For each goal the step of its bar counts, and goals further up count more."],
            1, 1, 1, true)
        GameTooltip:AddLine(L["Worked out from your own games: results, honor and time with queues, and the rank points"
            .. " of this week with Call to Arms."], 1, 1, 1, true)
    end)
    return function()
        local best, problem = ns.GetBestBattleground()
        local color = ns.style.ornament
        if best then
            edge:SetVertexColor(color[1], color[2], color[3], 0.7)
        else
            ns.SetTone(edge, "panelEdge")
        end
        name:SetText(best and L[best.bg.name] or "")
        reason:ClearAllPoints()
        reason:SetPoint("LEFT", best and name or caption, "RIGHT", 12, 0)
        if best then
            local goals = best.goals
            problem = goals[1] and (#goals > 1 and L["best for goals %s"]
                or L["best for goal %s"]):format(ns.FormatList(goals))
                or L["helps several goals at once"]
            if best.bg == ns.GetCallToArms() then
                problem = problem .. L[", Call to Arms"]
            end
        end
        reason:SetText(ns.COLORS.muted:format(problem))
    end
end

-- The list -------------------------------------------------------------------------------------

-- isUp: which way it moves the goal; isAllTheWay: to the end of the list instead of one place.
local function CreateArrow(parent, x, y, isUp, isAllTheWay, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(20, 13)
    button:SetPoint("CENTER", parent, "TOPLEFT", x, -y)
    local arrow = button:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(MEDIA .. (isAllTheWay and "DoubleArrow" or L["Arrow"]))
    local size = isAllTheWay and 12 or 9 -- then the triangles of both are equally large
    arrow:SetSize(size, size)
    arrow:SetPoint("CENTER")
    arrow:SetVertexColor(0.6, 0.59, 0.65)
    if isUp then
        arrow:SetRotation(math.pi)
    end
    ns.AddHover(button, 3)
    button:SetScript("OnClick", onClick)
    ui.SetTooltip(button, function()
        ui.SetTooltipTitle(isAllTheWay and (isUp and L["All the way up"] or L["All the way down"])
            or isUp and L["One place up"] or L["One place down"])
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Or drag the goal to its place."]))
    end)
    return button
end

-- Dragging a goal: its name follows the mouse and a line shows where it would go.
-- Returns Start(entry), called by the row the drag begins on, and Stop(isDropped).
local function CreateDragging(panel, Scroll)
    local line = panel:CreateTexture(nil, "OVERLAY", nil, 7)
    line:SetSize(LIST_WIDTH - 26, 2)
    ns.Paint(function(style) line:SetColorTexture(style.ornament[1], style.ornament[2], style.ornament[3], 1) end)
    line:Hide()
    local flag = CreateFrame("Frame", nil, panel)
    flag:SetFrameStrata("TOOLTIP")
    local fill, edge = ns.CreateBox(flag, 3, "BACKGROUND", 0)
    ns.SetTone(fill, "background", 0.95)
    ns.SetTone(edge, "raise", 0.3)
    local name = ns.CreateFontString(flag, "GameFontHighlight")
    name:SetPoint("LEFT", 10, 0)
    flag:Hide()

    local key, target, waited
    local function Follow(_, elapsed)
        local isGoal, index = ns.HasGoal(key)
        if not isGoal then -- reached or removed in the meantime
            flag:Hide()
            return
        end
        local x, y = GetCursorPosition()
        local scale, count = panel:GetEffectiveScale(), #ns.GetGoals()
        x, y = x / scale - panel:GetLeft(), panel:GetTop() - y / scale
        flag:ClearAllPoints()
        flag:SetPoint("LEFT", panel, "TOPLEFT", x + 14, -y)
        local position = (y - ROWS_TOP) / ROW_HEIGHT -- in rows from the top
        waited = waited + elapsed
        if waited >= SCROLL_DELAY and (position < 0 or position > ROW_COUNT) then
            waited = 0
            Scroll(offset + (position < 0 and -1 or 1))
        end
        -- The gap the mouse is closest to: 0 above the first visible goal.
        local gap = math.max(0, math.min(math.floor(position + 0.5), ROW_COUNT, count - offset))
        target = gap + offset
        if target < index then
            target = target + 1
        end
        line:SetShown(target ~= index)
        line:SetPoint("LEFT", panel, "TOPLEFT", 8, -(ROWS_TOP + gap * ROW_HEIGHT))
    end
    local function Stop(isDropped)
        if not key then
            return
        end
        local _, index = ns.HasGoal(key)
        local wanted = target
        key, target = nil, nil
        flag:SetScript("OnUpdate", nil)
        flag:Hide()
        line:Hide()
        if isDropped and index and wanted then
            ns.MoveGoal(index, wanted)
        end
    end
    flag:SetScript("OnHide", function() Stop(false) end) -- the window was closed
    return function(entry)
        if #ns.GetGoals() < 2 then
            return
        end
        key, target, waited = entry.key, nil, 0
        name:SetText(entry.shortName or entry.name)
        flag:SetSize(name:GetStringWidth() + 20, 24)
        GameTooltip:Hide()
        flag:Show()
        flag:SetScript("OnUpdate", Follow)
        Follow(flag, 0)
    end, Stop
end

local function CreateRow(panel, position, StartDragging, StopDragging)
    local NAME, BAR, RIGHT = 100, 146, LIST_WIDTH - 24
    local y = ROWS_TOP + (position - 0.5) * ROW_HEIGHT
    local ShowSelection = ui.CreateSelection(panel, y, LIST_WIDTH - 22, ROW_HEIGHT - 2)
    local entry
    local area = CreateFrame("Button", nil, panel)
    area:SetPoint("TOPLEFT", 28, -(y - ROW_HEIGHT / 2 + 1))
    area:SetSize(LIST_WIDTH - 44, ROW_HEIGHT - 2)
    ns.AddHover(area, 3)
    area:SetScript("OnClick", function()
        selectedKey, isAdding = entry.key, false
        Update()
    end)
    area:RegisterForDrag("LeftButton")
    area:SetScript("OnDragStart", function() StartDragging(entry) end)
    area:SetScript("OnDragStop", function() StopDragging(true) end)
    -- Below each other: all the way up, up, down, all the way down.
    local ups = {
        CreateArrow(panel, 18, y - 21, true, true, function() ns.MoveGoal(entry.index, 1) end),
        CreateArrow(panel, 18, y - 7, true, false, function() ns.MoveGoal(entry.index, entry.index - 1) end),
    }
    local downs = {
        CreateArrow(panel, 18, y + 7, false, false, function() ns.MoveGoal(entry.index, entry.index + 1) end),
        CreateArrow(panel, 18, y + 21, false, true, function() ns.MoveGoal(entry.index, #ns.GetGoals()) end),
    }
    local number = ui.CreateText(panel, "GameFontNormal", "CENTER", 40, y)
    local ShowPicture = ui.CreatePicture(panel, 56, y, 34)
    local name = ui.CreateText(panel, "GameFontHighlight", "LEFT", NAME, y - 11)
    name:SetWidth(262)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    local label = ui.CreateText(panel, "GameFontHighlightSmall", "LEFT", NAME, y + 10)
    local ShowBar = ns.CreateGainBar(panel, BAR, -(y + 10), 206, 15, "GameFontHighlightSmall")
    local first = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", RIGHT, y - 9)
    local second = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", RIGHT, y + 9)

    -- shown: from ns.GetGoals() or, with isReached, from ns.GetReachedGoals().
    return function(shown, count)
        entry = shown
        local isGoal = entry ~= nil and entry.key ~= nil
        area:SetShown(isGoal)
        for index = 1, 2 do
            ups[index]:SetShown(isGoal and entry.index > 1)
            downs[index]:SetShown(isGoal and entry.index < count)
        end
        ShowSelection(isGoal and entry.key == selectedKey and not isAdding, entry ~= nil and position % 2 == 0)
        ShowPicture(entry)
        name:SetText(entry and entry.name or "")
        number:SetText(isGoal and ns.COLORS.heading:format(entry.index) or "")
        if not isGoal then
            label:SetText(entry and ns.COLORS.muted:format(entry.note or "") or "")
            ShowBar(nil)
            first:SetText(entry and ui.GetCheck() .. " " .. ui.GREEN:format(L["Reached"]) or "")
            second:SetText(entry and ns.COLORS.muted:format(ns.FormatDate("%d %b %Y", entry.at)) or "")
            return
        end
        local place = entry.vendor or entry.giver
        if entry.isReady or entry.isCovered then
            local shade = entry.isReady and ui.GREEN or ns.COVERED
            label:SetText("")
            ShowBar(ns.GetGoalBar(entry))
            first:SetText(place and shade:format(place.name) or "")
            second:SetText(place and ns.COLORS.muted:format(place.place:match(",%s*(.+)$") or place.place) or "")
            return
        end
        local main = entry.main or {}
        label:SetText(main.bar and ns.COLORS.label:format(main.short or main.label)
            or ns.COLORS.muted:format(main.text or main.label or ""))
        ShowBar(main.bar)
        first:SetText(ns.FormatGoalForecast(entry))
        second:SetText(ns.COLORS.muted:format(ns.FormatGoalDays(entry)))
    end
end

local function CreateList(page)
    local panel = ui.CreatePanel(page, MARGIN, LIST_TOP, LIST_WIDTH, LIST_HEIGHT)
    ui.regions["goals.list"] = panel
    local rows, content = {}, {}
    local empty = ui.CreateText(panel, "GameFontHighlight", "CENTER", LIST_WIDTH / 2, LIST_HEIGHT / 2 - 20)
    local function Scroll(wanted)
        offset = wanted
        Update()
    end
    local StartDragging, StopDragging = CreateDragging(panel, Scroll)
    for index = 1, ROW_COUNT do
        rows[index] = CreateRow(panel, index, StartDragging, StopDragging)
    end
    local ShowScrollBar = ui.CreateScrollBar(panel, LIST_WIDTH - 13, ROWS_TOP, ROW_COUNT * ROW_HEIGHT, ROW_COUNT,
        function() return #content end, function() return offset end, Scroll)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta) Scroll(offset - delta) end)

    local y = LIST_HEIGHT - 21
    local add = ui.CreateTextButton(panel, 12, y, L["+ New goal"], function()
        isAdding, showsReached = true, false
        Update()
    end, true)
    ui.regions["goals.add"] = add
    local hint = ui.CreateCaption(panel, "GameFontHighlightSmall", "LEFT", 0, 0, "muted",
        L["or \"Set as goal\" on the pages Gear and Quests & Legacy"])
    hint:ClearAllPoints()
    hint:SetPoint("LEFT", add, "RIGHT", 10, 0)
    local reached = ui.CreateTextButton(panel, 0, y, "", function()
        showsReached, isAdding, offset = not showsReached, false, 0
        Update()
    end)
    reached:ClearAllPoints()
    reached:SetPoint("RIGHT", panel, "TOPLEFT", LIST_WIDTH - 12, -y)

    return function()
        content = showsReached and ns.GetReachedGoals() or ns.GetGoals()
        offset = math.max(0, math.min(offset, #content - ROW_COUNT))
        for index, Show in ipairs(rows) do
            Show(content[index + offset], #content)
        end
        ShowScrollBar()
        empty:SetText(#content == 0 and ns.COLORS.muted:format(showsReached and L["No goal reached yet."]
            or L["No goals yet. What do you play for?"]) or "")
        reached.SetLabel(showsReached and L["Back to the goals"] or L["Reached (%d)"]:format(#ns.GetReachedGoals()))
    end
end

-- Details --------------------------------------------------------------------------------------

local function AddStep(column, step)
    if step.isDone then
        column.AddLine(ns.COLORS.label:format(step.label) .. "  " .. ui.GetCheck())
        return
    end
    if step.bar then
        column.AddLabeledBar(step.label, step.bar)
    end
    if step.text then
        column.AddLine((step.bar and "" or ns.COLORS.label:format(step.label) .. "  ") .. step.text)
    elseif not step.bar then
        column.AddLine(step.label)
    end
    local parts = {}
    if step.games and step.games > 0 then
        parts[1] = ns.FormatForecast(step.games, step.seconds)
    end
    parts[#parts + 1] = step.hint
    if parts[1] then
        column.AddLine(ns.COLORS.muted:format(table.concat(parts, ", ")))
    end
    if step.note then
        column.AddLine(ns.COLORS.muted:format(step.note))
    end
end

local function CreateDetails(page)
    local panel = ui.CreatePanel(page, DETAILS_LEFT, BEST_TOP, DETAILS_WIDTH, DETAILS_HEIGHT)
    ui.regions["goals.details"] = panel
    local ShowPicture = ui.CreatePicture(panel, 14, 35, 42)
    local name = ui.CreateText(panel, "GameFontHighlight", "TOPLEFT", 64, 13)
    name:SetWidth(DETAILS_WIDTH - 74)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(true)
    local note = ui.CreateText(panel, "GameFontHighlightSmall", "LEFT", 14, 68)
    local column = ui.CreateTextColumn(panel, 14, INNER)
    local entry
    local map = ui.CreateTextButton(panel, 14, BUTTON_Y, L["Show on map"], function()
        ns.ShowVendorOnMap(entry.vendor or entry.giver)
    end)
    local remove = ui.CreateTextButton(panel, 14, BUTTON_Y, L["Remove goal"], function() ns.RemoveGoal(entry.key) end)

    local function AddPlace(title, place)
        if place then
            column.AddSection(title)
            column.AddLine(place.name)
            column.AddLine(ns.COLORS.muted:format(place.place))
        end
    end
    return function(shown)
        entry = shown
        panel:SetShown(entry ~= nil)
        if not entry then
            return
        end
        ShowPicture(entry)
        name:SetText(entry.name)
        note:SetText(ns.COLORS.muted:format(entry.note or ""))
        column.Begin(80)
        local stepCount = 0
        for _, group in ipairs(entry.groups) do
            column.AddSection(group.title)
            if group.isDone then
                column.AddLine(ui.GetCheck() .. " " .. ui.GREEN:format(L["Owned"]))
            end
            for _, step in ipairs(group.steps) do
                AddStep(column, step)
                stepCount = stepCount + (step.isDone and 0 or 1)
            end
            if group.isReady then
                column.AddLine(ui.GREEN:format(L["Ready to buy"]))
            end
        end
        if entry.isReady then
            column.AddLine(ui.GREEN:format(entry.readyText))
        end
        AddPlace(L["Vendor"], entry.vendor)
        AddPlace(L["Quest giver"], entry.giver)
        if entry.isRepeatable then
            column.AddLine(ns.COLORS.muted:format(L["Repeatable, so it stays until you remove it."]))
        elseif stepCount > 1 and entry.vendor then
            column.AddLine(ns.COLORS.muted:format(L["Steps run at the same time, the slowest one decides."]))
        end
        column.End()
        local place = entry.vendor or entry.giver
        local hasPlace = place ~= nil and place.map ~= nil
        map:SetShown(hasPlace)
        remove:ClearAllPoints()
        if hasPlace then
            remove:SetPoint("LEFT", map, "RIGHT", 8, 0)
        else
            remove:SetPoint("LEFT", panel, "TOPLEFT", 14, -BUTTON_Y)
        end
    end
end

-- New goal -------------------------------------------------------------------------------------

local KINDS = {
    { key = "item", label = "Item" }, { key = "rank", label = "Rank" }, { key = "rep", label = "Rep" },
    { key = "honor", label = "Honor" }, { key = "marks", label = "Marks" }, { key = "quest", label = "Quest" },
    { key = "legacy", label = "Legacy" },
}
ns.Localize(KINDS)
local STANDINGS = { 6, 7, EXALTED }
local HONOR_STEP, FIRST_HONOR = 5000, 10000 -- 10.000 is more than the dearest blue piece costs
local MARK_PRICES = { 10, 15, 20, 30 } -- the usual prices, then the cap
local FORM_TOP = 118 -- below the kinds
local FOOTER_Y = DETAILS_HEIGHT - 82
local LINE = 21

local form = { kind = "item", isFirst = false } -- also rank, repBG, standing, honor, marksBG, marks, legacy

-- Boxes in rows of a few columns, of which one is selected. choices: { key, label }, IsOff(key): cannot be chosen.
local function CreateGrid(parent, x, y, width, columns, height, choices, get, set, IsOff)
    local SPACE = 6
    local boxWidth = (width - (columns - 1) * SPACE) / columns
    local boxes = {}
    for index, choice in ipairs(choices) do
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(boxWidth, height)
        button:SetPoint("TOPLEFT", x + (index - 1) % columns * (boxWidth + SPACE),
            -(y + math.floor((index - 1) / columns) * (height + SPACE)))
        local fill, edge = ns.CreateBox(button, 3, "BACKGROUND", 0)
        ns.SetTone(edge, "raise", 0.22)
        local text = ns.CreateFontString(button, "GameFontHighlightSmall")
        text:SetPoint("CENTER")
        text:SetText(choice.label)
        ns.AddHover(button, 3)
        button:SetScript("OnClick", function()
            set(choice.key)
            Update()
        end)
        boxes[index] = { button = button, fill = fill, text = text, key = choice.key }
    end
    return function()
        for _, box in ipairs(boxes) do
            local isOff = IsOff ~= nil and IsOff(box.key)
            local isSelected = box.key == get() and not isOff
            ns.SetTone(box.fill, isSelected and "selected" or "well", isSelected and 1 or 0.35)
            ns.SetBrightness(box.text, 1, isSelected)
            box.button:SetAlpha(isOff and 0.35 or 1)
            box.button:EnableMouse(not isOff)
        end
    end
end

-- Lines to choose from, with a value at the right edge. getChoices() returns { key, label, right, isOff }.
local function CreateLines(parent, y, count, height, getChoices, get, set)
    local lines = {}
    for index = 1, count do
        local middle = y + (index - 0.5) * height
        local button = CreateFrame("Button", nil, parent)
        button:SetPoint("TOPLEFT", 14, -(middle - height / 2))
        button:SetSize(INNER, height - 1)
        local selection = button:CreateTexture(nil, "BORDER")
        selection:SetAllPoints()
        ns.AddHover(button, 3)
        lines[index] = {
            button = button, selection = selection,
            label = ui.CreateText(button, "GameFontHighlightSmall", "LEFT", 8, height / 2),
            right = ui.CreateText(button, "GameFontHighlightSmall", "RIGHT", INNER - 8, height / 2),
        }
    end
    return function()
        local choices = getChoices()
        for index, line in ipairs(lines) do
            local choice = choices[index]
            line.button:SetShown(choice ~= nil)
            if choice then
                line.label:SetText(choice.isOff and ns.COLORS.muted:format(choice.label) or choice.label)
                line.right:SetText(ns.COLORS.muted:format(choice.right or ""))
                ns.SetTone(line.selection, "selected", choice.key == get() and 0.5 or 0, true)
                line.button:EnableMouse(not choice.isOff)
                line.button:SetScript("OnClick", function()
                    set(choice.key)
                    Update()
                end)
            end
        end
    end
end

-- Lines that lead to another page, where items and quests are chosen.
local function CreateLinks(parent, y, links)
    for index, link in ipairs(links) do
        local HEIGHT = 28
        local button = ui.CreatePanel(parent, 14, y + (index - 1) * (HEIGHT + 6), INNER, HEIGHT, nil, "Button")
        ui.CreateCaption(button, "GameFontHighlightSmall", "LEFT", 10, HEIGHT / 2, "label", link.label)
        ui.CreateCaption(button, "GameFontHighlightSmall", "RIGHT", INNER - 24, HEIGHT / 2, "muted", link.note)
        local arrow = button:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture(MEDIA .. "Arrow")
        arrow:SetSize(8, 8)
        arrow:SetRotation(math.pi / 2) -- to the right
        arrow:SetPoint("RIGHT", -9, 0)
        arrow:SetVertexColor(0.6, 0.59, 0.65)
        button:SetScript("OnClick", function()
            isAdding = false
            link.open()
        end)
    end
end

local function CreateWrapped(parent, y, content)
    local text = ui.CreateText(parent, "GameFontHighlightSmall", "TOPLEFT", 14, y)
    text:SetWidth(INNER)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetSpacing(4)
    text:SetText(content)
    return text
end

-- What the form begins with, from what the player has.
local function PrepareForm()
    local info = ns.GetRankInfo()
    local rank = info and info.renownLevel or 0
    if not form.rank or form.rank <= rank then
        form.rank = math.min(rank + 1, info and info.maxLevel or 14)
    end
    form.repBG, form.marksBG = form.repBG or ns.BATTLEGROUNDS[1], form.marksBG or ns.BATTLEGROUNDS[1]
    local reaction = ns.GetReaction(form.repBG) or 0
    if not form.standing or form.standing <= reaction then
        form.standing = math.max(STANDINGS[1], math.min(EXALTED, reaction + 1))
    end
    if not form.honor then
        local owned, cap = ns.GetCurrency("honor")
        form.honor = FIRST_HONOR
        while form.honor <= owned and form.honor < cap do
            form.honor = form.honor + HONOR_STEP
        end
    end
    if not form.marks then
        local owned = ns.GetCurrency(form.marksBG.key)
        for _, price in ipairs(MARK_PRICES) do
            form.marks = form.marks or price > owned and price or nil
        end
        form.marks = form.marks or ns.MARK_CAP
    end
end

-- The goal in the form, or nil and why there is none yet.
local function ReadForm()
    if form.kind == "rank" then
        return { kind = "rank", rank = form.rank }
    elseif form.kind == "rep" then
        return { kind = "rep", bg = form.repBG.key, standing = form.standing }
    elseif form.kind == "honor" or form.kind == "marks" then
        local key = form.kind == "honor" and "honor" or form.marksBG.key
        local amount, _, cap = form[form.kind], ns.GetCurrency(key)
        if amount < 1 then
            return nil, L["Enter an amount"]
        elseif cap > 0 and amount > cap then
            return nil, L["At most "] .. ns.Format(cap)
        end
        return { kind = form.kind, bg = form.kind == "marks" and key or nil, amount = amount }
    elseif form.kind == "legacy" then
        if not form.legacy then
            return nil, L["Choose a point"]
        end
        return { kind = "legacy", key = form.legacy }
    end
end

-- Each fills its part of the form and returns a function that shows the current values, or nil.
local FORMS = {}

function FORMS.item(parent)
    CreateWrapped(parent, FORM_TOP, L["Choose an item on the page Gear and click \"Set as goal\" there."])
    CreateLinks(parent, FORM_TOP + 42, {
        { label = L["Armor"], note = L["set, jewelry, trinkets"], open = function() ns.OpenGear("armor", "slot") end },
        { label = L["Weapons"], note = "", open = function() ns.OpenGear("weapons", "slot") end },
        { label = L["Consumables"], note = L["potions, food"], open = function() ns.OpenGear("consumables",
            "slot") end },
        { label = L["Collection"], note = L["mounts, tabards"], open = function() ns.OpenGear("collection",
            "slot") end },
        { label = L["Unlocks by rank"], note = L["rank 1 to 14"], open = function() ns.OpenGear("all", "rank") end },
    })
end

function FORMS.quest(parent)
    CreateWrapped(parent, FORM_TOP, L["Choose a quest on the page Quests & Legacy and click \"Set as goal\" there."])
    CreateLinks(parent, FORM_TOP + 42, {
        { label = L["Field of Honor"], note = L["weekly quests"], open = function() ns.OpenQuests("field") end },
        { label = L["Battlegrounds"], note = L["once and for marks"],
            open = function() ns.OpenQuests("battlegrounds") end },
    })
end

function FORMS.rank(parent)
    ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 14, FORM_TOP + 6, "label", L["Rank"])
    local ranks = {}
    for rank = 1, 14 do
        ranks[rank] = { key = rank, label = tostring(rank) }
    end
    local ShowGrid = CreateGrid(parent, 14, FORM_TOP + 18, INNER, 7, 24, ranks,
        function() return form.rank end, function(rank) form.rank = rank end, function(rank)
            local info = ns.GetRankInfo()
            return info ~= nil and rank <= info.renownLevel
        end)
    local column = ui.CreateTextColumn(parent, 14, INNER)
    return function()
        ShowGrid()
        local info = ns.GetRankInfo()
        column.Begin(FORM_TOP + 84)
        column.AddLine(ns.COLORS.label:format(ns.GetRankName(form.rank)))
        local rewards = {}
        for _, reward in ipairs(C_MajorFactions.GetRenownRewardsForLevel(ns.PVP_RANK_FACTION_ID, form.rank) or {}) do
            rewards[#rewards + 1] = reward.description
        end
        if rewards[1] then
            column.AddLine(ns.COLORS.muted:format("Unlocks  ") .. table.concat(rewards, ", "))
        end
        local total = C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, form.rank)
        local earned = info and ns.GetRankPoints(info)
        if total and earned then
            column.AddLine(ns.COLORS.muted:format("Points  ")
                .. ns.FormatShort(earned) .. " / " .. ns.FormatShort(total))
        end
        if info and info.currentWeekProgressiveMaxLevel < form.rank then
            column.AddLine(ns.COLORS.muted:format(L["This week only up to rank "]
                .. info.currentWeekProgressiveMaxLevel))
        end
        column.End()
    end
end

function FORMS.rep(parent)
    ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 14, FORM_TOP + 6, "label", L["Faction"])
    local ShowLines = CreateLines(parent, FORM_TOP + 18, #ns.BATTLEGROUNDS, LINE, function()
        local choices = {}
        for index, bg in ipairs(ns.BATTLEGROUNDS) do
            local reaction = ns.GetReaction(bg)
            choices[index] = { key = bg, label = ns.GetFactionName(bg), isOff = not reaction or reaction >= EXALTED,
                right = reaction and ns.GetStandingName(reaction) or L["unknown"] }
        end
        return choices
    end, function() return form.repBG end, function(bg) form.repBG, form.standing = bg, nil end)
    local y = FORM_TOP + 18 + #ns.BATTLEGROUNDS * LINE + 14
    ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 14, y, "label", L["Standing"])
    local standings = {}
    for index, standing in ipairs(STANDINGS) do
        standings[index] = { key = standing, label = ns.GetStandingName(standing) }
    end
    local ShowGrid = CreateGrid(parent, 14, y + 12, INNER, 3, 26, standings, function() return form.standing end,
        function(standing) form.standing = standing end,
        function(standing) return (ns.GetReaction(form.repBG) or 0) >= standing end)
    return function()
        ShowLines()
        ShowGrid()
    end
end

-- A caption, the field and the cap next to it.
local function CreateAmount(parent, y, key, cap)
    ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 14, y, "label", L["Amount"])
    local Show = ui.CreateNumberBox(parent, 14, y + 24, 90, function() return form[key] end, function(amount)
        form[key] = amount
        Update()
    end)
    ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 114, y + 24, "muted", L["of at most "] .. ns.Format(cap))
    return Show
end

function FORMS.honor(parent)
    local _, cap = ns.GetCurrency("honor")
    local Show = CreateAmount(parent, FORM_TOP + 6, "honor", cap)
    CreateWrapped(parent, FORM_TOP + 56,
        ns.COLORS.muted:format(L["Honor you save on top of what the goals before it in the list cost."]))
    return Show
end

function FORMS.marks(parent)
    ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 14, FORM_TOP + 6, "label", L["Battleground"])
    local ShowLines = CreateLines(parent, FORM_TOP + 18, #ns.BATTLEGROUNDS, LINE, function()
        local choices = {}
        for index, bg in ipairs(ns.BATTLEGROUNDS) do
            choices[index] = { key = bg, label = L[bg.name],
                right = ("%d / %d"):format(ns.GetCurrency(bg.key), ns.MARK_CAP) }
        end
        return choices
    end, function() return form.marksBG end, function(bg) form.marksBG, form.marks = bg, nil end)
    local ShowAmount = CreateAmount(parent, FORM_TOP + 18 + #ns.BATTLEGROUNDS * LINE + 14, "marks", ns.MARK_CAP)
    return function()
        ShowLines()
        ShowAmount()
    end
end

function FORMS.legacy(parent)
    local caption = ui.CreateText(parent, "GameFontHighlightSmall", "LEFT", 14, FORM_TOP + 6)
    local _, _, total = ns.GetLegacy()
    local ShowLines = CreateLines(parent, FORM_TOP + 18, total, 18, function()
        local choices = {}
        for _, group in ipairs((ns.GetLegacy())) do
            for _, entry in ipairs(group.entries) do
                choices[#choices + 1] = { key = entry.key, isOff = entry.isDone,
                    label = entry.bg and ("%s: %s"):format(ns.GetStandingName(EXALTED), entry.name) or entry.name,
                    right = entry.isDone and L["Completed"] or entry.week and L["Field of Honor"] or "" }
            end
        end
        return choices
    end, function() return form.legacy end, function(key) form.legacy = key end)
    return function()
        local _, done = ns.GetLegacy()
        caption:SetText(ns.FormatLabeled(L["Legacy points from PvP"], ("%d / %d"):format(done, total)))
        ShowLines()
    end
end

local function CreateForm(page)
    local panel = ui.CreatePanel(page, DETAILS_LEFT, BEST_TOP, DETAILS_WIDTH, DETAILS_HEIGHT)
    ui.regions["goals.form"] = panel
    ui.CreateCaption(panel, "GameFontNormal", "LEFT", 14, 19, "heading", L["New goal"])
    local ShowKinds = CreateGrid(panel, 14, 36, INNER, 4, 26, KINDS, function() return form.kind end,
        function(kind) form.kind = kind end)
    local views = {}

    -- The lower part: forecast, place and buttons.
    local footer = CreateFrame("Frame", nil, panel)
    footer:SetAllPoints()
    local line = footer:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", 14, -(FOOTER_Y - 14))
    line:SetSize(INNER, 1)
    ns.SetTone(line, "raise", 0.1, true)
    ui.CreateCaption(footer, "GameFontHighlightSmall", "LEFT", 14, FOOTER_Y, "label", L["Forecast"])
    local forecast = ui.CreateText(footer, "GameFontHighlightSmall", "RIGHT", DETAILS_WIDTH - 14, FOOTER_Y)
    ui.CreateCaption(footer, "GameFontHighlightSmall", "LEFT", 14, FOOTER_Y + 27, "label", L["Place in the list"])
    local ShowPlace = ui.CreateChoice(footer, DETAILS_WIDTH - 14, FOOTER_Y + 27, 22,
        { { key = true, label = L["First"] }, { key = false, label = L["Last"] } }, function() return form.isFirst end,
        function(isFirst)
            form.isFirst = isFirst
            Update()
        end, true)
    local function Close()
        isAdding = false
        Update()
    end
    local add = ui.CreateTextButton(footer, 14, BUTTON_Y, L["Add goal"], function()
        local goal = ReadForm()
        if goal then
            selectedKey, isAdding = ns.GetGoalKey(goal), false
            form.honor, form.marks, form.legacy = nil, nil, nil
            offset = form.isFirst and 0 or math.huge
            ns.AddGoal(goal, form.isFirst)
        end
    end, true)
    local cancel = ui.CreateTextButton(panel, 14, BUTTON_Y, L["Cancel"], Close)

    return function(isShown)
        panel:SetShown(isShown)
        if not isShown then
            return
        end
        PrepareForm()
        ShowKinds()
        if not views[form.kind] then
            local view = CreateFrame("Frame", nil, panel)
            view:SetAllPoints()
            views[form.kind] = { frame = view, Show = FORMS[form.kind](view) }
        end
        for kind, view in pairs(views) do
            view.frame:SetShown(kind == form.kind)
        end
        if views[form.kind].Show then
            views[form.kind].Show()
        end
        local hasFooter = form.kind ~= "item" and form.kind ~= "quest"
        footer:SetShown(hasFooter)
        cancel:ClearAllPoints()
        if hasFooter then
            cancel:SetPoint("LEFT", add, "RIGHT", 8, 0)
            ShowPlace()
            local goal, problem = ReadForm()
            local entry = goal and ns.PreviewGoal(goal, form.isFirst)
            if entry and ns.HasGoal(entry.key) then
                problem = L["already a goal"]
            elseif entry and entry.isReached then
                problem = L["already reached"]
            end
            forecast:SetText(problem and ns.COLORS.muted:format(problem) or ns.FormatGoalForecast(entry, true))
            add.SetActive(problem == nil)
        else
            cancel:SetPoint("LEFT", panel, "TOPLEFT", 14, -BUTTON_Y)
        end
    end
end

-- The page -------------------------------------------------------------------------------------

local helpView, kindBefore -- while the bubbles of Help.lua explain the page

-- view: "goals" or "form", nil for what the player had open.
function ns.SetGoalsHelpView(view)
    kindBefore = kindBefore or form.kind
    form.kind = view == "form" and "rank" or kindBefore
    helpView, kindBefore = view, view and kindBefore or nil
end

function ns.pages.goals(page)
    local UpdateBest, UpdateList = CreateBest(page), CreateList(page)
    local UpdateDetails, UpdateForm = CreateDetails(page), CreateForm(page)
    Update = function()
        local goals = ns.GetGoals()
        local selected
        for _, entry in ipairs(goals) do
            selected = entry.key == selectedKey and entry or selected
        end
        selected = selected or goals[1]
        selectedKey = selected and selected.key
        local hasForm = isAdding or not selected and not showsReached
        if helpView then
            hasForm = helpView == "form"
        end
        UpdateBest()
        UpdateList()
        UpdateDetails(not hasForm and selected or nil)
        UpdateForm(hasForm)
    end
    return { Update = Update, hasNoRanges = true }
end

-- key: of the goal to select, or nil. isReached: opens the list of the reached goals.
function ns.OpenGoals(key, isReached)
    selectedKey, isAdding, showsReached = key or selectedKey, false, isReached or false
    ns.OpenDashboard("goals")
end
