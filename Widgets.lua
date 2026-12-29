-- Building blocks of the dashboard, shared by its pages.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = {}
ns.ui = ui
ui.regions = {} -- parts of the pages the speech bubbles of Help.lua point at, by name

-- A green tick inside a text.
local CHECK = "|TInterface\\AddOns\\ForeverPvPCompanion\\Media\\Check:12:12:0:0:64:64:0:64:0:64:%s|t"
-- isInTooltip: of the game, which is always dark.
function ui.GetCheck(isInTooltip)
    return CHECK:format(ns.style.isLight and not isInTooltip and "31:138:60" or "77:217:115")
end

-- On the icons of items that can be bought right now, and inside the texts that explain it.
ui.COINS = "|TInterface\\AddOns\\ForeverPvPCompanion\\Media\\Coins:13:13|t"
ui.GREEN = ns.CreateShade("|cff40d080%s|r") -- what is reached or owned

local ART_SHARE = 0.3 -- of the height of a loading screen, for a small picture

-- Letter and color of the little boxes.
local RESULTS = {
    win = { "W", 0.38, 0.84, 0.47 },
    loss = { "L", 0.93, 0.36, 0.32 },
    kill = { "K", 0.38, 0.84, 0.47 },
    death = { "D", 0.93, 0.36, 0.32 },
    draw = { "D", 0.78, 0.78, 0.82 },
    left = { "-", 0.56, 0.56, 0.56 },
    unknown = { "?", 0.56, 0.56, 0.56 },
}

-- From the game table ManifestInterfaceData of build 1.60.1.71619: Interface\ICONS\ClassIcon_...
local CLASS_ICONS = {
    DRUID = 625999, HUNTER = 626000, MAGE = 626001, PALADIN = 626003, PRIEST = 626004, ROGUE = 626005,
    SHAMAN = 626006, WARLOCK = 626007, WARRIOR = 626008,
}
local UNKNOWN_ICON = 134400 -- a question mark
ui.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function ui.GetClassIcon(class) return CLASS_ICONS[class] or UNKNOWN_ICON end

function ui.GetClassName(class) return ns.GetClassName(class) or L["Unknown"] end

-- A name in the color of a class, grey if the class is unknown.
function ui.FormatClass(class, text)
    local color = class and C_ClassColor.GetClassColor(class)
    return color and ns.ForWindow(color:WrapTextInColorCode(text)) or ns.COLORS.muted:format(text)
end

-- size: for large numbers; otherwise the font object decides.
function ui.CreateText(parent, fontObject, point, x, y, size)
    local text = ns.CreateFontString(parent, fontObject)
    if size then
        ns.SetNumberFont(text, size)
    end
    text:SetPoint(point, parent, "TOPLEFT", x, -y)
    return text
end

-- A text that never changes, in the color of its role.
function ui.CreateCaption(parent, fontObject, point, x, y, role, content)
    local text = ui.CreateText(parent, fontObject, point, x, y)
    ns.Paint(function() text:SetText(ns.COLORS[role]:format(content)) end)
    return text
end

-- The title at the top left of a box.
function ui.CreateBoxTitle(panel, title)
    local text = ui.CreateText(panel, "GameFontNormal", "LEFT", 14, 17)
    ns.Paint(function() text:SetText(ns.FormatBoxTitle(title)) end)
    return text
end

-- kind: "Button" for a panel that can be clicked. Returns the panel and the line around it.
function ui.CreatePanel(parent, x, y, width, height, title, kind)
    local panel = CreateFrame(kind or "Frame", nil, parent)
    panel:SetSize(width, height)
    panel:SetPoint("TOPLEFT", x, -y)
    local fill, edge = ns.CreateBox(panel, 5, "BACKGROUND", 0)
    ns.SetTone(fill, "panel")
    ns.SetTone(edge, "panelEdge")
    if kind == "Button" then
        ns.AddHover(panel, 5)
    end
    if title then
        ui.CreateBoxTitle(panel, title)
    end
    return panel, edge, fill
end

-- The surface of a row in a list: selected, or a little lighter in every other row. y: middle.
function ui.CreateSelection(parent, y, width, height)
    local texture = parent:CreateTexture(nil, "BORDER")
    texture:SetPoint("TOPLEFT", 6, -(y - height / 2))
    texture:SetSize(width, height)
    return function(isSelected, isOdd)
        if isSelected then
            ns.SetTone(texture, "selected", 0.5, true)
        else
            ns.SetTone(texture, "raise", isOdd and 0.03 or 0, true)
        end
    end
end

-- Texts below each other in a frame. Begin() starts, Add(...) returns the height of the text, End() hides the rest.
function ui.CreateTextList(content)
    local texts, dots = {}, {}
    local textCount, dotCount = 0, 0
    return {
        Begin = function() textCount, dotCount = 0, 0 end,
        Add = function(font, text, x, y, width)
            textCount = textCount + 1
            local region = texts[textCount]
            if not region then
                region = ns.CreateFontString(content, "GameFontHighlight")
                region:SetJustifyH("LEFT")
                region:SetWordWrap(true)
                region:SetSpacing(4)
                texts[textCount] = region
            end
            region:SetFontObject(font)
            ns.RegisterText(region, font == GameFontNormal)
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
            region:SetWidth(width)
            region:SetText(text)
            region:SetShown(true)
            return region:GetStringHeight()
        end,
        AddDot = function(x, y)
            dotCount = dotCount + 1
            local dot = dots[dotCount]
            if not dot then
                dot = content:CreateTexture(nil, "ARTWORK")
                dot:SetTexture("Interface\\AddOns\\ForeverPvPCompanion\\Media\\Dot")
                dot:SetSize(5, 5)
                dots[dotCount] = dot
            end
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", content, "TOPLEFT", x, -y)
            local color = ns.style.ornament
            dot:SetVertexColor(color[1], color[2], color[3], 1)
            dot:SetShown(true)
        end,
        End = function()
            for index = textCount + 1, #texts do
                texts[index]:SetShown(false)
            end
            for index = dotCount + 1, #dots do
                dots[index]:SetShown(false)
            end
        end,
    }
end

-- Lines of text below each other, for details. Long ones wrap. Begin(y) starts at the top, End() hides what is left
-- over from before; in between column.y is the place of the next line.
function ui.CreateTextColumn(panel, x, width)
    local LINE_HEIGHT = 16
    local LABEL_WIDTH = 58
    local lines, rules, bars, labeled = {}, {}, {}, {}
    local lineCount, ruleCount, barCount, labeledCount = 0, 0, 0, 0
    local column = { y = 0, LINE_HEIGHT = LINE_HEIGHT }
    function column.Begin(y)
        column.y, lineCount, ruleCount, barCount, labeledCount = y, 0, 0, 0, 0
    end
    function column.AddLine(content)
        lineCount = lineCount + 1
        local text = lines[lineCount]
        content = content:gsub("%s*\n%s*", " ") -- a line is measured as one, some texts of the game have more
        if not text then
            text = ns.CreateFontString(panel, "GameFontHighlightSmall")
            text:SetJustifyH("LEFT")
            text:SetWordWrap(true)
            text:SetSpacing(4)
            lines[lineCount] = text
        end
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -(column.y + 2))
        text:SetWidth(0) -- as wide as the text, to measure it
        text:SetText(content)
        local rows = math.ceil(text:GetStringWidth() / width)
        if rows > 1 then
            rows = math.ceil(text:GetStringWidth() * 1.08 / width) -- words do not fill every row
            text:SetWidth(width)
        end
        column.y = column.y + rows * LINE_HEIGHT
    end
    -- A thin line and a title.
    function column.AddSection(title)
        ruleCount = ruleCount + 1
        if not rules[ruleCount] then
            rules[ruleCount] = panel:CreateTexture(nil, "BORDER")
            rules[ruleCount]:SetSize(width, 1)
            ns.SetTone(rules[ruleCount], "raise", 0.1, true)
        end
        rules[ruleCount]:SetPoint("TOPLEFT", x, -(column.y + 4))
        rules[ruleCount]:SetShown(true)
        column.y = column.y + 10
        column.AddLine(ns.COLORS.label:format(title))
    end
    function column.AddBar(bar)
        barCount = barCount + 1
        if not bars[barCount] then
            local holder = CreateFrame("Frame", nil, panel)
            holder:SetSize(width, 15)
            bars[barCount] = { frame = holder, Show = ns.CreateGainBar(holder, 0, -7.5, width, 15,
                "GameFontHighlightSmall") }
        end
        bars[barCount].frame:SetPoint("TOPLEFT", x, -(column.y + 2))
        bars[barCount].Show(bar)
        column.y = column.y + 20
    end
    -- A label with a bar next to it, a line of its own.
    function column.AddLabeledBar(label, bar)
        labeledCount = labeledCount + 1
        if not labeled[labeledCount] then
            local holder = CreateFrame("Frame", nil, panel)
            holder:SetSize(width, 15)
            labeled[labeledCount] = {
                frame = holder, text = ui.CreateText(holder, "GameFontHighlightSmall", "LEFT", 0, 7.5),
                Show = ns.CreateGainBar(holder, LABEL_WIDTH, -7.5, width - LABEL_WIDTH, 15, "GameFontHighlightSmall"),
            }
        end
        local entry = labeled[labeledCount]
        entry.frame:SetPoint("TOPLEFT", x, -(column.y + 2))
        entry.text:SetText(ns.COLORS.label:format(label))
        entry.Show(bar)
        column.y = column.y + 19
    end
    -- list: from ns.GetRequirements or ns.GetQuestRequirements.
    function column.AddRequirements(list)
        column.AddSection(L["Requires"])
        for _, requirement in ipairs(list) do
            local state = requirement.isMet and "  " .. ui.GetCheck()
                or requirement.current and ns.COLORS.muted:format(L["  (you: "] .. requirement.current .. ")") or ""
            column.AddLine(requirement.text .. state)
            if requirement.detail then
                column.AddLine(ns.COLORS.muted:format(requirement.detail))
            end
        end
    end
    function column.End()
        for index = lineCount + 1, #lines do
            lines[index]:SetText("")
        end
        for index = ruleCount + 1, #rules do
            rules[index]:SetShown(false)
        end
        for index = barCount + 1, #bars do
            bars[index].Show(nil)
        end
        for index = labeledCount + 1, #labeled do
            labeled[index].text:SetText("")
            labeled[index].Show(nil)
        end
    end
    return column
end

-- An item icon without its border.
function ui.CreateIcon(parent, point, x, y, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetPoint(point, parent, "TOPLEFT", x, -y)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    return icon
end

-- The picture of a goal: an icon, a detail of a battleground or a few letters in a frame. y: middle. Returns a
-- function that takes an entry of ns.GetGoals().
function ui.CreatePicture(parent, x, y, size)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(size, size)
    box:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    local back = ns.CreateBox(box, 3, "BACKGROUND", 0)
    ns.SetTone(back, "well", 0.35)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    local text = ns.CreateFontString(box, "GameFontNormal")
    text:SetPoint("CENTER")
    local fill, edge = ns.CreateBox(box, 3, "OVERLAY", 0)
    ns.SetTone(fill, "raise", 0)
    return function(entry)
        box:SetShown(entry ~= nil)
        if not entry then
            return
        end
        local art = not entry.icon and entry.art
        icon:SetShown(entry.icon ~= nil or art ~= nil and art ~= false)
        if entry.icon then
            icon:SetTexture(entry.icon)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        elseif art then
            icon:SetTexture(art.file)
            icon:SetTexCoord(art.x, art.x + ART_SHARE / art.ratio, art.y, art.y + ART_SHARE)
        end
        text:SetText(not entry.icon and not art and ns.COLORS.label:format(entry.letter or "?") or "")
        local border = entry.border or { 0.5, 0.45, 0.6 }
        edge:SetVertexColor(border[1], border[2], border[3], 1)
    end
end

-- fill() adds lines to the game's tooltip.
function ui.SetTooltip(region, fill)
    region:EnableMouse(true)
    region:SetScript("OnEnter", function()
        GameTooltip:SetOwner(region, "ANCHOR_TOP")
        fill(region)
        GameTooltip:Show()
    end)
    region:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function ui.SetTooltipTitle(text)
    GameTooltip:SetText(ns.COLORS.heading:format(text))
end

function ui.AddTooltipValue(label, value)
    GameTooltip:AddDoubleLine(ns.COLORS.label:format(label), value, nil, nil, nil, 1, 1, 1)
end

-- Long texts get a smaller font.
function ui.FitText(text, content, width)
    local size = 22
    text:SetText(content)
    repeat
        ns.SetNumberFont(text, size)
        size = size - 2
    until text:GetStringWidth() <= width or size < 12
end

-- A little colored box with a letter, vertically centered in its row.
-- kind: "Button" if it can be clicked. Returns a function that sets letter and color, and the box.
function ui.CreateLetterBox(row, x, size, kind)
    local box = CreateFrame(kind or "Frame", nil, row)
    box:SetSize(size, size)
    box:SetPoint("LEFT", x, 0)
    local fill, edge = ns.CreateBox(box, 3, "ARTWORK", 0)
    local text = ns.CreateFontString(box, "GameFontHighlightSmall")
    if size < 14 then
        ns.SetNumberFont(text, 8)
    end
    text:SetPoint("CENTER")
    if kind == "Button" then
        ns.AddHover(box, 3)
    end
    return function(letter, r, g, b, opacity)
        fill:SetVertexColor(r, g, b, opacity)
        edge:SetVertexColor(r, g, b, math.min(1, opacity + 0.35))
        text:SetText(letter)
    end, box
end

-- The box for a result: W or L, in the open world K or D.
function ui.CreateResultBox(row, x, kind)
    local ShowLetter, box = ui.CreateLetterBox(row, x, 14, kind)
    return function(result)
        local look = RESULTS[result] or RESULTS.unknown
        ShowLetter(look[1], look[2], look[3], look[4], 0.25)
    end, box
end

-- A small filled label. right: its right edge, y: its middle.
function ui.CreateBadge(parent, right, y, content)
    local badge = CreateFrame("Frame", nil, parent)
    local fill, edge = ns.CreateBox(badge, 3, "ARTWORK", 2)
    ns.SetTone(edge, "raise", 0.2)
    ns.SetTone(fill, "selected")
    local text = ns.CreateFontString(badge, "GameFontHighlightSmall")
    ns.SetBrightness(text, 1, true)
    ns.SetNumberFont(text, 9)
    text:SetPoint("CENTER")
    text:SetText(content)
    badge:SetSize(text:GetStringWidth() + 10, 14)
    badge:SetPoint("RIGHT", parent, "TOPLEFT", right, -y)
    return badge
end

-- Small buttons side by side, of which one is selected. x: left edge, or the right one if isRight.
-- choices: { key, label, note = optional explanation }. isPossible(key): optional, the others are grey and cannot be
-- clicked. Returns a function that shows the current choice.
function ui.CreateChoice(parent, x, y, height, choices, get, set, isRight, isPossible)
    local holder = CreateFrame("Frame", nil, parent)
    local fill, edge = ns.CreateBox(holder, 5, "BORDER", 0)
    ns.SetTone(fill, "well", 0.35)
    ns.SetTone(edge, "raise", 0.12)
    local left, buttons = 0, {}
    for index, choice in ipairs(choices) do
        local button = CreateFrame("Button", nil, holder)
        local selection, selectionEdge = ns.CreateBox(button, 5, "ARTWORK", 0)
        ns.SetTone(selection, "selected")
        ns.SetTone(selectionEdge, "selectedEdge", 0)
        local text = ns.CreateFontString(button, "GameFontHighlightSmall")
        text:SetPoint("CENTER")
        text:SetText(choice.label)
        local width = text:GetStringWidth() + 18
        button:SetSize(width, height)
        button:SetPoint("TOPLEFT", left, 0)
        button:SetScript("OnClick", function() set(choice.key) end)
        ns.AddHover(button, 5)
        if choice.note then
            ui.SetTooltip(button, function()
                ui.SetTooltipTitle(choice.label)
                GameTooltip:AddLine(choice.note, 1, 1, 1)
            end)
        end
        left = left + width
        buttons[index] = { key = choice.key, selection = selection, edge = selectionEdge, text = text, button = button }
    end
    holder:SetSize(left, height)
    holder:SetPoint(isRight and "RIGHT" or "LEFT", parent, "TOPLEFT", x, -y)
    return function()
        for _, button in ipairs(buttons) do
            local isSelected = button.key == get()
            local isActive = not isPossible or isPossible(button.key)
            button.selection:SetShown(isSelected)
            button.edge:SetShown(isSelected)
            button.button:EnableMouse(isActive)
            local brightness = isSelected and 1 or isActive and 0.65 or 0.3
            ns.SetBrightness(button.text, brightness, isSelected)
        end
    end, holder
end

-- Switches in a row, several can be on at once. right: right edge of the row, y: middle. All stay as wide as they are,
-- so that nothing moves with a click. choices: { key, label, name, note }; isOn(key);
-- toggle(key, isOnly): isOnly after a right-click; setAll() belongs to the button "All" on the left. Returns a function
-- that shows the current state.
function ui.CreateSwitches(parent, right, y, choices, isOn, toggle, setAll)
    local HEIGHT, SPACE = 22, 4
    -- It is no switch itself, so it looks different: no box to tick, a dark violet surface.
    local all = CreateFrame("Button", nil, parent)
    local allFill, allEdge = ns.CreateBox(all, 5, "BORDER", 0)
    ns.Paint(function(style)
        local color = style.selected
        allFill:SetVertexColor(color[1] * 0.5, color[2] * 0.5, color[3] * 0.5, 1)
        allEdge:SetVertexColor(color[1], color[2], color[3], 1)
    end)
    local allText = ns.CreateFontString(all, "GameFontHighlightSmall")
    allText:SetPoint("CENTER")
    allText:SetText(L["All"])
    ns.SetBrightness(allText, 1, true)
    all:SetSize(allText:GetStringWidth() + 18, HEIGHT)
    ns.AddHover(all, 5)
    all:SetScript("OnClick", setAll)
    ui.SetTooltip(all, function()
        ui.SetTooltipTitle(L["All"])
        GameTooltip:AddLine(L["Switches everything on."], 1, 1, 1)
    end)
    local switches = {}
    for index, choice in ipairs(choices) do
        local button = CreateFrame("Button", nil, parent)
        local fill, edge = ns.CreateBox(button, 5, "BORDER", 0)
        local box = CreateFrame("Frame", nil, button)
        box:SetSize(9, 9)
        box:SetPoint("LEFT", 8, 0)
        local boxFill, boxEdge = ns.CreateBox(box, 3, "ARTWORK", 0)
        ns.SetTone(boxFill, "well", 0.3)
        ns.SetTone(boxEdge, "raise", 0.35)
        local tick = button:CreateTexture(nil, "ARTWORK")
        tick:SetTexture("Interface\\AddOns\\ForeverPvPCompanion\\Media\\Check")
        tick:SetSize(12, 12)
        tick:SetPoint("LEFT", 6, 0)
        local text = ns.CreateFontString(button, "GameFontHighlightSmall")
        text:SetPoint("LEFT", 21, 0)
        text:SetText(choice.label)
        button:SetSize(text:GetStringWidth() + 30, HEIGHT)
        ns.AddHover(button, 5)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(_, mouseButton) toggle(choice.key, mouseButton == "RightButton") end)
        ui.SetTooltip(button, function()
            ui.SetTooltipTitle(choice.name or choice.label)
            if choice.note then
                GameTooltip:AddLine(choice.note, 1, 1, 1, true)
            end
            GameTooltip:AddLine(ns.COLORS.muted:format(L["Click = on or off     Right-click = only this"]))
        end)
        switches[index] = { button = button, fill = fill, edge = edge, box = box, tick = tick, text = text,
            key = choice.key }
    end
    return function()
        local x = right
        for index = #switches, 1, -1 do
            local switch = switches[index]
            local isActive = isOn(switch.key)
            switch.button:ClearAllPoints()
            switch.button:SetPoint("RIGHT", parent, "TOPLEFT", x, -y)
            x = x - switch.text:GetStringWidth() - 30 - SPACE
            if isActive then
                ns.SetTone(switch.fill, "selected")
            else
                ns.SetTone(switch.fill, "well", 0.35)
            end
            ns.SetTone(switch.edge, "raise", isActive and 0.35 or 0.12)
            switch.tick:SetShown(isActive)
            switch.box:SetShown(not isActive)
            local brightness = isActive and 1 or 0.65
            ns.SetBrightness(switch.text, brightness, isActive)
        end
        all:ClearAllPoints()
        all:SetPoint("RIGHT", parent, "TOPLEFT", x - SPACE, -y)
    end
end

-- The scroll bar of a list that shows rowCount rows at once. x and y: top left corner in the parent.
-- getCount() and getOffset() return how many rows there are and how many are scrolled past; set(offset) scrolls.
function ui.CreateScrollBar(parent, x, y, height, rowCount, getCount, getOffset, set)
    local bar = CreateFrame("Button", nil, parent)
    bar:SetSize(10, height)
    bar:SetPoint("TOPLEFT", x, -y)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("TOPLEFT", 3, 0)
    track:SetSize(3, height)
    ns.SetTone(track, "well", 0.35, true)
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    ns.SetTone(thumb, "raise", 0.3, true)
    bar:SetScript("OnMouseDown", function()
        bar:SetScript("OnUpdate", function()
            local _, mouse = GetCursorPosition()
            local count = getCount()
            local share = (bar:GetTop() - mouse / bar:GetEffectiveScale()) / height
            local wanted = math.floor(share * count - rowCount / 2 + 0.5)
            wanted = math.max(0, math.min(wanted, count - rowCount))
            if wanted ~= getOffset() then
                set(wanted)
            end
        end)
    end)
    local function Stop() bar:SetScript("OnUpdate", nil) end
    bar:SetScript("OnMouseUp", Stop)
    bar:SetScript("OnHide", Stop)
    return function()
        local count = getCount()
        bar:SetShown(count > rowCount)
        if count > rowCount then
            thumb:SetSize(3, height * rowCount / count)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT", 3, -height * getOffset() / count)
        end
    end
end

local SCROLL_STEP = 40

-- An area to scroll. y: its top in the panel. Returns the area, the frame for its content, and { SetHeight(height) of
-- the content, ScrollTo(offset), GetOffset() }.
function ui.CreateScrollArea(panel, y, width, view)
    local area = CreateFrame("ScrollFrame", nil, panel)
    area:SetPoint("TOPLEFT", 0, -y)
    area:SetSize(width, view)
    local content = CreateFrame("Frame", nil, area)
    area:SetScrollChild(content)
    local range, offset, thumbHeight = 0, 0, 1
    local bar = CreateFrame("Button", nil, area)
    bar:SetSize(10, view - 8)
    bar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -y - 4)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("TOP")
    track:SetSize(3, view - 8)
    ns.SetTone(track, "well", 0.35, true)
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    ns.SetTone(thumb, "raise", 0.3, true)
    local function ScrollTo(wanted)
        offset = math.max(0, math.min(range, wanted))
        area:SetVerticalScroll(offset)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", 0, range > 0 and -(view - 8 - thumbHeight) * offset / range or 0)
    end
    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(_, delta) ScrollTo(offset - delta * SCROLL_STEP) end)
    bar:SetScript("OnMouseDown", function()
        bar:SetScript("OnUpdate", function()
            local _, mouse = GetCursorPosition()
            local share = (bar:GetTop() - mouse / bar:GetEffectiveScale() - thumbHeight / 2) / (view - 8 - thumbHeight)
            ScrollTo(share * range)
        end)
    end)
    local function Stop() bar:SetScript("OnUpdate", nil) end
    bar:SetScript("OnMouseUp", Stop)
    bar:SetScript("OnHide", Stop)
    return area, content, {
        SetHeight = function(height)
            content:SetSize(width, height)
            range = math.max(0, height - view)
            thumbHeight = (view - 8) * view / (view + range)
            thumb:SetSize(3, thumbHeight)
            bar:SetShown(range > 0)
            ScrollTo(offset)
        end,
        ScrollTo = ScrollTo,
        GetOffset = function() return offset end,
    }
end
