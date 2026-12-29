-- The options, a page of the dashboard behind the gear: topics on the left, on the right every option with a short
-- explanation. A topic is a list of items, one creator per kind below; options with a default can be reset.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local MARGIN, GAP, TOP, HEIGHT = 18, 10, 92, 474
local TOPICS_WIDTH, TOPIC_HEIGHT = 150, 28
local CONTENT_WIDTH = 784 - TOPICS_WIDTH - GAP
local LEFT, RIGHT = 16, CONTENT_WIDTH - 24
local COLUMN_GAP = 28 -- between two columns of ticks
local DROPDOWN_WIDTH = 140
local OUTSIDE_X, INSIDE_X = RIGHT - 130, RIGHT - 34 -- columns of the mini view, middle
local OPACITY_X = { RIGHT - 215, RIGHT } -- right edges of the two sliders of a window

local HONOR_RATE_BASES = { { key = "pvp", label = "Battlegrounds" }, { key = "all", label = "All time" } }
ns.Localize(HONOR_RATE_BASES)

local pageFrame
local openTopic = "general"
local Update

-- Access to the settings ---------------------------------------------------------------------

-- An option that is a field of a table with settings. getTable() finds it, because the tables may be replaced.
-- after() runs after every change.
local function Field(getTable, key, default, after)
    return {
        default = default,
        get = function() return getTable()[key] end,
        set = function(value)
            getTable()[key] = value
            if after then
                after()
            end
        end,
    }
end

-- Parts are saved as hidden, so new ones are shown by default.
local function Part(label, getTable, key, after)
    local option = Field(getTable, key, nil, after)
    return {
        label = label,
        default = true,
        get = function() return not option.get() end,
        set = function(isShown) option.set(not isShown and true or nil) end,
    }
end

local OPACITY = { lowest = 0, highest = 1, default = ns.MINI_OPACITY }
local WINDOW_OPACITY = { lowest = 0, highest = 1, default = ns.MINI_OPACITY, width = 100 }
local SIZES = { lowest = ns.MIN_SIZE, highest = ns.MAX_SIZE, default = 1 } -- limits and default of all windows

local function GetMini() return ns.db.mini end
local function GetDashboard() return ns.db.dashboard end
local function GetSummary() return ns.db.summary end
local function UpdateMini() ns.UpdateMini() end
local function GetMap() return ns.db.map end
local function UpdateMap() ns.UpdateMap() end
local function UpdateSummary() ns.UpdateSummary() end

-- The choices of a time range, with the star of incomplete ones.
local function GetRangeChoices(ranges)
    return function()
        local choices = {}
        for index, range in ipairs(ranges) do
            local star = ns.GetRangeLabel(range.key) and ns.GetRangeStar(range.key) or ""
            choices[index] = { key = range.key, label = range.label .. star }
        end
        return choices
    end
end

local function GetStartPages()
    local choices = {}
    for _, page in ipairs(ns.DASHBOARD_PAGES) do
        if page.key and not ns.db.dashboard.hiddenPages[page.key] then
            choices[#choices + 1] = page
        end
    end
    choices[#choices + 1] = { key = "last", label = L["Last open page"] }
    return choices
end

-- The topics ---------------------------------------------------------------------------------

local function GetGeneral()
    local items = {
        { kind = "heading", label = L["Language"] },
        { kind = "dropdown", label = L["Language"],
          getChoices = ns.GetLanguageChoices, default = "client", get = ns.GetLanguageChoice,
          set = ns.SetLanguageChoice, button = { label = L["Reload"], onClick = function() ReloadUI() end } },
    }
    if ns.GetLanguage() ~= "enUS" then
        items[#items + 1] = { kind = "check", label = L["Callouts in English"],
            note = L["For teams with several languages. The buttons stay as they are."],
            option = { default = false, get = function() return ns.db.hasEnglishCalls == true end,
                set = function(isEnglish)
                    ns.SetEnglishCalls(isEnglish)
                    UpdateMini()
                end } }
    end
    for _, item in ipairs({
        { kind = "heading", label = L["Look"] },
        { kind = "dropdown", label = L["Style"], note = L["Colors of all windows and of the tooltip at the minimap."],
          getChoices = function() return ns.STYLE_CHOICES end, default = "original",
          get = function() return ns.db.style or "original" end,
          set = function(key)
              ns.db.style = key
              ns.SetStyle(key)
          end },
        { kind = "check", label = L["Minimap button"],
          note = L["Left-click opens this window, right-click the mini view. Without it: /fpc dashboard"],
          option = Part(nil, function() return ns.db.minimap end, "isHidden",
              function() ns.UpdateMinimapButton() end) },
        { kind = "heading", label = L["Characters"] },
        { kind = "dropdown", label = L["Show games of"],
          note = L["Only on Battlegrounds, Duels, Open world and History."],
          getChoices = ns.GetCharacterChoices, default = "own",
          get = ns.GetShownCharacter, set = ns.SetShownCharacter },
        { kind = "heading", label = L["Values"] },
        { kind = "choice", label = L["Honor per hour from"],
            note = L["Battlegrounds and their queues, or all time played."],
          choices = HONOR_RATE_BASES, option = Field(GetMini, "honorRateBasis", "pvp", UpdateMini) },
    }) do
        items[#items + 1] = item
    end
    return items
end

local function GetHotkeyOptions()
    local items = { { kind = "heading", label = L["Windows"] } }
    local hasCalls = false
    for _, hotkey in ipairs(ns.HOTKEYS) do
        if hotkey.isCall and not hasCalls then
            hasCalls = true
            items[#items + 1] = { kind = "heading", label = L["Callouts"] }
            items[#items + 1] = { kind = "text", getText = function()
                return
                    L["Only while the callouts are shown, during a fight, too. Else the keys do what they always do."]
            end }
            items[#items + 1] = { kind = "check", label = L["Show on the buttons"],
                note = L["In the corner, short: S2 is Shift-2, C Ctrl, A Alt, N1 number pad, M4 mouse button."],
                option = Field(GetMini, "showsHotkeys", false, UpdateMini) }
        end
        items[#items + 1] = {
            kind = "key", label = hotkey.label, note = hotkey.note, hasNoKeyByDefault = true,
            get = function() return ns.db.hotkeys[hotkey.key] end,
            set = function(binding) ns.SetHotkey(hotkey.key, binding) end,
        }
    end
    return items
end

local function GetTimeRanges()
    return {
        { kind = "heading", label = L["Which range each window shows"] },
        { kind = "dropdown", label = L["Dashboard"],
          note = L["The starting point. The buttons in the window change it, too."],
          getChoices = GetRangeChoices(ns.RANGES), default = "week",
          get = function() return ns.db.dashboard.range end, set = function(key) ns.SetDashboardRange(key) end },
        { kind = "dropdown", label = L["Mini view"], note = L["Follows the dashboard or has its own range."],
          getChoices = GetRangeChoices(ns.MINI_RANGES), option = Field(GetMini, "range", "dashboard", UpdateMini) },
        { kind = "dropdown", label = L["Summary"], note = L["Follows another window or has its own range."],
          getChoices = GetRangeChoices(ns.SUMMARY_RANGES),
          option = Field(GetSummary, "range", "dashboard", UpdateSummary) },
        { kind = "heading", label = L["Good to know"] },
        { kind = "text", getText = function() return L["Day     "] .. ns.GetRangeNote("day") end },
        { kind = "text", getText = function() return L["Week     "] .. ns.GetRangeNote("week") end },
        { kind = "text", getText = function() return L["Season     "] .. ns.GetRangeNote("season") end },
        { kind = "text", getText = function() return ns.IsRangePartial("season") and ns.GetStarNote() or "" end },
    }
end

local function GetDashboardOptions()
    local pages, parts = {}, {}
    for _, page in ipairs(ns.DASHBOARD_PAGES) do
        if page.key and page.key ~= "overview" then
            pages[#pages + 1] = Part(page.label, function() return ns.db.dashboard.hiddenPages end, page.key)
        end
    end
    for index, part in ipairs(ns.OVERVIEW_PARTS) do
        parts[index] = Part(part.label, function() return ns.db.dashboard.hiddenParts end, part.key)
    end
    return {
        { kind = "heading", label = L["Window"] },
        { kind = "dropdown", label = L["Opens with"],
          note = L["The page you see first: a page of your choice or the last open one."],
          getChoices = GetStartPages, option = Field(GetDashboard, "opensWith", "overview") },
        { kind = "slider", limits = SIZES, label = L["Size"],
          note = L["Also with the corner at the bottom right. Right-click for 100 %."],
          isLate = true, get = function() return ns.GetDashboardSize() end,
          set = function(size) ns.SetDashboardSize(size) end },
        { kind = "heading", label = L["Pages"] },
        { kind = "checks", options = pages },
        { kind = "heading", label = L["Overview"] },
        { kind = "checks", options = parts },
    }
end

-- The same row in "Mini view" and "Map", below their first heading.
local function AddExample(items)
    table.insert(items, 2, { kind = "choice", label = L["Show an example"],
        note = L["Mini view of BGs and map with example values, until \"Off\"."],
        more = L["The mini view then shows what is ticked for \"In BGs\"."],
        choices = ns.EXAMPLE_CHOICES, default = "off", get = ns.GetExampleKey, set = ns.SetExample })
    return items
end

local function GetMiniOptions()
    local windows, opacities = {}, {}
    for _, section in ipairs(ns.MINI_SECTIONS) do
        if not section.isFixed then
            windows[#windows + 1] = Field(function() return ns.db.mini.windows[section.key] end, "isDetached", false,
                UpdateMini)
            windows[#windows].label = section.windowLabel or section.label
            local row = { kind = "opacities", label = section.windowLabel or section.label, options = {} }
            for index, opacity in ipairs(ns.WINDOW_OPACITIES) do
                row.options[index] = {
                    default = ns.MINI_OPACITY,
                    get = function() return ns.db.mini.windows[section.key][opacity.key] end,
                    set = function(value) ns.SetWindowOpacity(section.key, opacity.key, value) end,
                }
            end
            opacities[#opacities + 1] = row
        end
    end
    local items = {
        { kind = "heading", label = L["Window"] },
        { kind = "check", label = L["Lock position"], note = L["It cannot be dragged any more."],
          option = Field(GetMini, "locked", false) },
        { kind = "slider", limits = SIZES, label = L["Size"],
          note = L["Also with the corner at the bottom right. Right-click for 100 %."],
          get = function() return ns.db.mini.size end, set = function(size) ns.SetMiniSize(size) end },
        { kind = "slider", label = L["Opacity"], limits = OPACITY,
          note = L["Of background and bars, texts stay readable. Right-click for %d %%."]:format(ns.MINI_OPACITY * 100),
          get = function() return ns.db.mini.opacity end, set = function(opacity) ns.SetMiniOpacity(opacity) end },
        { kind = "check", label = L["Lock size"],
          note = L["The corner at the bottom right disappears. The slider still works."],
          option = Field(GetMini, "sizeLocked", false) },
        { kind = "heading", label = L["Goals"] },
        { kind = "choice", label = L["How many"],
            note = L["The first goals of your list, in the mini view and the tooltip."],
          choices = ns.GOAL_COUNTS, option = Field(GetMini, "goalCount", ns.GOAL_COUNT, UpdateMini) },
        { kind = "heading", label = L["Sections in windows of their own"] },
        { kind = "checks", options = windows },
        { kind = "text", getText = function()
            return L["Or click the handle on the line above a section. Drag it back to the mini view to put it back."]
        end },
        { kind = "opacityTitles", label = L["Opacity of these windows"] },
    }
    for _, row in ipairs(opacities) do
        items[#items + 1] = row
    end
    for _, item in ipairs({
        { kind = "text", getText = function()
            return
                L["Only used while the section has a window of its own. Also in the right-click menu of that window."]
        end },
        { kind = "columns", label = L["What it shows"] },
        { kind = "pair", label = L["Open by itself"], isSection = true,
          outside = Field(GetMini, "openOutside", false, UpdateMini),
          inside = Field(GetMini, "openInside", true, UpdateMini) },
    }) do
        items[#items + 1] = item
    end
    local function AddPair(entry, section)
        items[#items + 1] = {
            kind = "pair", label = entry.label, isSection = entry == section,
            outside = not section.isInsideOnly and
                Field(function() return ns.db.mini.shown.outside end, entry.key, true, UpdateMini) or nil,
            inside = Field(function() return ns.db.mini.shown.inside end, entry.key, entry.key ~= "battlegrounds",
                UpdateMini),
        }
    end
    for _, section in ipairs(ns.MINI_SECTIONS) do
        if not section.parent then
            AddPair(section, section)
        end
        for _, element in ipairs(ns.MINI_ELEMENTS) do
            if element.section == section.key then
                AddPair(element, section)
            end
        end
    end
    return AddExample(items)
end

local function GetMapOptions()
    local items = {
        { kind = "heading", label = L["Window"] },
        { kind = "check", label = L["Open in battlegrounds"],
          note = L["By itself. Closed by hand, it stays closed until the next one. There is a hotkey, too."],
          option = Field(GetMap, "opens", true, UpdateMap) },
        { kind = "check", label = L["Lock position"],
          note = L["The window cannot be dragged any more, the enlarged map still can."],
          option = Field(GetMap, "locked", false) },
        { kind = "check", label = L["Lock size"],
          note = L["The corner at the bottom right disappears. The sliders still work."],
          option = Field(GetMap, "sizeLocked", false) },
        { kind = "slider", label = L["Opacity"], limits = { lowest = 0, highest = 1, default = ns.MAP_OPACITY },
          note = L["Of the map; bases, flags and players stay. Right-click for %d %%."]:format(ns.MAP_OPACITY * 100),
          get = function() return ns.db.map.opacity end, set = function(opacity) ns.SetMapOpacity(opacity) end },
        { kind = "text", getText = function()
            return L["Mouse wheel zooms, dragging moves the enlarged map, a right-click shows all of it again."]
        end },
    }
    local index = 5
    for _, choice in ipairs(ns.EXAMPLE_CHOICES) do -- one size per battleground
        if choice.key ~= "off" then
            table.insert(items, index, { kind = "slider", limits = SIZES, label = L["Size "] .. choice.label,
                note = L["Also with the corner at the bottom right. Right-click for 100 %."],
                get = function() return ns.GetMapSize(choice.key) end,
                set = function(size) ns.SetMapSize(choice.key, size) end })
            index = index + 1
        end
    end
    return AddExample(items)
end

local function GetSummaryOptions()
    local parts = {}
    for index, part in ipairs(ns.SUMMARY_PARTS) do
        parts[index] = Part(part.label, function() return ns.db.summary.hiddenParts end, part.key, UpdateSummary)
    end
    return {
        { kind = "heading", label = L["Window"] },
        { kind = "check", label = L["Show after a battleground"],
          note = L["Off: nothing opens, everything is still recorded."],
          option = Field(GetSummary, "isShown", true) },
        { kind = "choice", label = L["Closes after"], note = L["The clock stops while the mouse is over it."],
          choices = ns.SUMMARY_TIMES, option = Field(GetSummary, "seconds", 30) },
        { kind = "slider", limits = SIZES, label = L["Size"],
          note = L["Of this window only. Right-click for 100 %."],
          get = function() return ns.db.summary.size end, set = function(size) ns.SetSummarySize(size) end },
        { kind = "heading", label = L["What it shows"] },
        { kind = "checks", options = parts },
        { kind = "button", label = L["Show an example"], onClick = function() ns.ShowSummaryExample() end },
    }
end

local function GetWarningOptions()
    local function Slider(label, note, key)
        return { kind = "slider", label = label, note = note, limits = ns.WARNING_LIMITS[key],
            get = function() return ns.db.warnings[key] end, set = function(value) ns.db.warnings[key] = value end }
    end
    return {
        { kind = "heading", label = L["Window"] },
        { kind = "slider", limits = SIZES, label = L["Size"], note = L["Of all messages. Right-click for 100 %."],
          get = function() return ns.db.warnings.size end, set = function(size) ns.SetMessageSize(size) end },
        { kind = "heading", label = L["Before honor or marks are lost"] },
        { kind = "check", label = L["Warn before a cap"],
          note = L["A message as soon as you have this many, never inside a battleground:"],
          option = Field(function() return ns.db.warnings end, "isShown", true) },
        Slider(L["Honor from"], L["The cap is 25.000."], "honor"),
        Slider(L["Marks from"], L["The cap is 30 for each battleground."], "marks"),
        { kind = "button", label = L["Show an example"], onClick = function() ns.ShowWarningExample() end },
        { kind = "heading", label = L["Goals"] },
        { kind = "check", label = L["Goal messages"],
          note = L["On the screen and in the chat: goal reached, ready to buy, ready to turn in."],
          option = Field(function() return ns.db.warnings end, "goals", true) },
        { kind = "button", label = L["Show an example"], onClick = function() ns.ShowGoalMessageExample() end },
    }
end

local TOPICS = {
    { key = "general", label = "General@options", getItems = GetGeneral },
    { key = "ranges", label = "Time ranges", getItems = GetTimeRanges },
    { key = "dashboard", label = "Dashboard", getItems = GetDashboardOptions },
    { key = "mini", label = "Mini view", getItems = GetMiniOptions },
    { key = "map", label = "Map", getItems = GetMapOptions },
    { key = "summary", label = "Summary", getItems = GetSummaryOptions },
    { key = "warnings", label = "Warnings", getItems = GetWarningOptions },
    { key = "hotkeys", label = "Hotkeys", getItems = GetHotkeyOptions },
}
ns.Localize(TOPICS)

-- Drawing the items --------------------------------------------------------------------------

local function AddLine(content, y, left, right)
    local line = content:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", left or LEFT, -y)
    line:SetSize((right or RIGHT) - (left or LEFT), 1)
    ns.SetTone(line, "raise", 0.08, true)
end

-- Every change shows at once, also in the rest of the window.
local function Change(option)
    return function(value)
        option.set(value)
        ns.UpdateDashboard()
    end
end

-- An option with its name and explanation on the left and a control on the right.
-- item.more: a second line of the explanation.
local function AddRow(content, item, y, createControl)
    ui.CreateCaption(content, "GameFontNormal", "LEFT", LEFT, y + (item.note and 12 or 19), "label", item.label)
    if item.note then
        ui.CreateCaption(content, "GameFontHighlightSmall", "LEFT", LEFT, y + 27, "muted", item.note)
    end
    local height = 38
    if item.more then
        ui.CreateCaption(content, "GameFontHighlightSmall", "LEFT", LEFT, y + 40, "muted", item.more)
        height = 51
    end
    AddLine(content, y + height)
    return createControl(y + 19), height
end

-- Each creator draws an item at y and returns its updater, or nil, and its height.
local CREATORS = {
    heading = function(content, item, y)
        local space = y > 10 and 14 or 0
        ui.CreateCaption(content, "GameFontNormal", "LEFT", LEFT, y + space + 8, "heading", item.label)
        AddLine(content, y + space + 20)
        return nil, space + 21
    end,
    text = function(content, item, y)
        local text = ui.CreateText(content, "GameFontHighlightSmall", "LEFT", LEFT, y + 12)
        return function() text:SetText(ns.COLORS.muted:format(item.getText())) end, 18
    end,
    check = function(content, item, y)
        return AddRow(content, item, y, function(middle)
            return ui.CreateCheck(content, RIGHT, middle, item.get, Change(item))
        end)
    end,
    choice = function(content, item, y)
        return AddRow(content, item, y, function(middle)
            return (ui.CreateChoice(content, RIGHT, middle, 20, item.choices, item.get, Change(item), true))
        end)
    end,
    dropdown = function(content, item, y)
        return AddRow(content, item, y, function(middle)
            if item.button then
                local button = ui.CreateTextButton(content, LEFT, middle, item.button.label, item.button.onClick)
                button:ClearAllPoints()
                button:SetPoint("RIGHT", content, "TOPLEFT", RIGHT - DROPDOWN_WIDTH - 8, -middle)
            end
            return ui.CreateDropdown(pageFrame, content, RIGHT, middle, DROPDOWN_WIDTH, item.getChoices, item.get,
                Change(item))
        end)
    end,
    slider = function(content, item, y)
        return AddRow(content, item, y, function(middle)
            return ui.CreateSlider(content, RIGHT, middle, item.limits, item.get, Change(item),
                item.isLate)
        end)
    end,
    key = function(content, item, y)
        local replaced = ui.CreateText(content, "GameFontHighlightSmall", "RIGHT", RIGHT - 120, y + 19)
        local ShowKey, height = AddRow(content, item, y, function(middle)
            return ui.CreateKeyButton(content, RIGHT, middle, item.get, Change(item))
        end)
        return function()
            ShowKey()
            local action = item.get() and GetBindingAction(item.get()) or ""
            replaced:SetText(action ~= "" and ns.COLORS.muted:format(L["instead of: "] .. GetBindingName(action)) or "")
        end, height
    end,
    button = function(content, item, y)
        ui.CreateTextButton(content, LEFT, y + 24, item.label, item.onClick)
        return nil, 40
    end,
    -- Ticks in two columns, first down, then to the right.
    checks = function(content, item, y)
        local updaters = {}
        local width = (RIGHT - LEFT - COLUMN_GAP) / 2
        local perColumn = math.ceil(#item.options / 2)
        for index, option in ipairs(item.options) do
            local left = index <= perColumn and LEFT or LEFT + width + COLUMN_GAP
            local top = y + (index - 1) % perColumn * 23
            ui.CreateText(content, "GameFontHighlightSmall", "LEFT", left, top + 12):SetText(option.label)
            updaters[index] = ui.CreateCheck(content, left + width, top + 12, option.get, Change(option))
            AddLine(content, top + 23, left, left + width)
        end
        return function()
            for _, update in ipairs(updaters) do
                update()
            end
        end, perColumn * 23
    end,
    -- The two columns of the mini view: their titles, then a line per section or value.
    columns = function(content, item, y)
        ui.CreateCaption(content, "GameFontNormal", "LEFT", LEFT, y + 22, "heading", item.label)
        ui.CreateCaption(content, "GameFontHighlightSmall", "CENTER", OUTSIDE_X, y + 22, "heading", L["Outside BGs"])
        ui.CreateCaption(content, "GameFontHighlightSmall", "CENTER", INSIDE_X, y + 22, "heading", L["In BGs"])
        return nil, 33
    end,
    -- Two sliders per window of a section: background, bars and tiles.
    opacityTitles = function(content, item, y)
        ui.CreateCaption(content, "GameFontNormal", "LEFT", LEFT, y + 22, "heading", item.label)
        for index, opacity in ipairs(ns.WINDOW_OPACITIES) do
            ui.CreateCaption(content, "GameFontHighlightSmall", "RIGHT", OPACITY_X[index], y + 22, "heading",
                opacity.label)
        end
        AddLine(content, y + 33)
        return nil, 34
    end,
    opacities = function(content, item, y)
        ui.CreateText(content, "GameFontHighlightSmall", "LEFT", LEFT, y + 12):SetText(item.label)
        local updaters = {}
        for index, option in ipairs(item.options) do
            updaters[index] = ui.CreateSlider(content, OPACITY_X[index], y + 12, WINDOW_OPACITY, option.get,
                Change(option))
        end
        AddLine(content, y + 24)
        return function()
            for _, update in ipairs(updaters) do
                update()
            end
        end, 24
    end,
    pair = function(content, item, y)
        if item.isSection then
            AddLine(content, y)
        end
        local middle = y + 11
        if item.isSection then
            ui.CreateCaption(content, "GameFontNormal", "LEFT", LEFT, middle, "label", item.label)
        else
            ui.CreateText(content, "GameFontHighlightSmall", "LEFT", LEFT + 16, middle):SetText(item.label)
        end
        local ShowOutside = item.outside and
            ui.CreateCheck(content, OUTSIDE_X + 7, middle, item.outside.get, Change(item.outside))
        local ShowInside = ui.CreateCheck(content, INSIDE_X + 7, middle, item.inside.get, Change(item.inside))
        return function()
            if ShowOutside then
                ShowOutside()
            end
            ShowInside()
        end, 22
    end,
}

-- The right side of a topic: an area to scroll with all of its items. Returns { frame, Update, options }.
local function CreateTopic(panel, topic)
    local area, content, scroll = ui.CreateScrollArea(panel, 6, CONTENT_WIDTH, HEIGHT - 12)
    local updaters, options = {}, {}
    local y = 6
    for _, item in ipairs(topic.getItems()) do
        if item.option then
            item.default, item.get, item.set = item.option.default, item.option.get, item.option.set
        elseif item.kind == "slider" then
            item.default = item.limits.default
        end
        for _, option in ipairs(item.options or { item, item.outside or item.inside, item.inside }) do
            if option.default ~= nil or option.hasNoKeyByDefault then
                options[#options + 1] = option
            end
        end
        local update, height = CREATORS[item.kind](content, item, y)
        updaters[#updaters + 1] = update
        y = y + height
    end
    scroll.SetHeight(y + 10)
    return {
        frame = area,
        options = options,
        Update = function()
            for _, update in ipairs(updaters) do
                update()
            end
        end,
    }
end

-- The page -----------------------------------------------------------------------------------

ns.pages[ns.OPTIONS_PAGE] = function(page)
    pageFrame = page
    local list = ui.CreatePanel(page, MARGIN, TOP, TOPICS_WIDTH, HEIGHT)
    local panel = ui.CreatePanel(page, MARGIN + TOPICS_WIDTH + GAP, TOP, CONTENT_WIDTH, HEIGHT)
    local created, titles = {}, {}
    for index, topic in ipairs(TOPICS) do
        local button = CreateFrame("Button", nil, list)
        button:SetSize(TOPICS_WIDTH - 12, TOPIC_HEIGHT)
        button:SetPoint("TOPLEFT", 6, -6 - (index - 1) * TOPIC_HEIGHT)
        local selection, edge = ns.CreateBox(button, 5, "BORDER", 0)
        ns.SetTone(edge, "raise", 0)
        local text = ns.CreateFontString(button, "GameFontNormal")
        text:SetPoint("LEFT", 10, 0)
        ns.AddHover(button, 5)
        button:SetScript("OnClick", function()
            openTopic = topic.key
            Update()
        end)
        titles[index] = function()
            local isOpen = topic.key == openTopic
            selection:SetShown(isOpen)
            ns.SetTone(selection, "selected", 0.55)
            text:SetText(ns.COLORS[isOpen and "heading" or "label"]:format(topic.label))
        end
    end
    local reset = ui.CreateTextButton(list, 10, HEIGHT - 22, L["Reset this page"], function()
        for _, option in ipairs(created[openTopic].options) do
            option.set(option.default)
        end
        ns.UpdateDashboard()
    end)
    ui.SetTooltip(reset, function()
        ui.SetTooltipTitle(L["Reset this page"])
        GameTooltip:AddLine(L["Sets every option of this topic to its default."], 1, 1, 1)
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Your recorded data stays as it is."]))
    end)

    Update = function()
        for index, topic in ipairs(TOPICS) do
            titles[index]()
            if topic.key == openTopic and not created[topic.key] then
                created[topic.key] = CreateTopic(panel, topic)
            end
            if created[topic.key] then
                created[topic.key].frame:SetShown(topic.key == openTopic)
            end
        end
        created[openTopic].Update()
    end
    return { Update = Update, hasNoRanges = true }
end

function ns.commands.options()
    ns.OpenDashboard(ns.OPTIONS_PAGE)
end

-- key: of a topic.
function ns.OpenOptions(key)
    openTopic = key
    ns.commands.options()
end

-- The options of a topic by their label, for the setup. Those in columns are found by the name of the column, too:
-- options["Goals outside"], options["Goals inside"]. The labels are those in the language of the addon.
function ns.GetOptions(key)
    local options = {}
    for _, topic in ipairs(TOPICS) do
        for _, item in ipairs(topic.key == key and topic.getItems() or {}) do
            local option = item.option or item
            if item.label and option.get then
                options[item.label] = { kind = item.kind, label = item.label, note = item.note, get = option.get,
                    set = option.set, choices = item.choices, getChoices = item.getChoices, limits = item.limits }
            elseif item.kind == "pair" then
                options[item.label .. " outside"], options[item.label .. " inside"] = item.outside, item.inside
            elseif item.kind == "checks" then
                for _, check in ipairs(item.options) do
                    options[check.label] = check
                end
            elseif item.onClick then
                options[#options + 1] = item
            end
        end
    end
    return options
end
