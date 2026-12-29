-- The setup: a narrow window that leads through the most important options, one step after the other. The real windows
-- change at once, so the player sees what an option does. It uses the options of Options.lua and changes only what is
-- touched. On the very first start it opens by itself; the guide opens it again. During a fight and in a battleground it
-- is hidden and comes back afterwards.
-- Positions are measured from the top left corner of a frame; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local WIDTH, HEIGHT = 400, 510
local LEFT, RIGHT = 20, WIDTH - 20
local ROW_HEIGHT = 27
local EXPLAIN_Y, BUTTON_Y = HEIGHT - 82, HEIGHT - 26
local CARD_HEIGHT = 58
local WAIT_SECONDS = 1

-- Objectives and callouts have the size and opacity of the mini view, or their own in a window of their own.
local function IsDetached() return ns.db.mini.windows.companion.isDetached end
local COMPANION_SIZE = { kind = "slider", label = "Size", get = function()
    return IsDetached() and ns.db.mini.windows.companion.size or ns.db.mini.size
end, set = function(size)
    if IsDetached() then
        ns.SetWindowSize("companion", size)
    else
        ns.SetMiniSize(size)
    end
end }
ns.Localize(COMPANION_SIZE)
local COMPANION_OPACITY = { kind = "slider", label = "Opacity", get = function()
    return IsDetached() and ns.db.mini.windows.companion.opacity or ns.db.mini.opacity
end, set = function(opacity)
    if IsDetached() then
        for _, field in ipairs(ns.WINDOW_OPACITIES) do
            ns.SetWindowOpacity("companion", field.key, opacity)
        end
    else
        ns.SetMiniOpacity(opacity)
    end
end }
ns.Localize(COMPANION_OPACITY)
-- Of the map that is shown as the example.
local function GetMapKey() return ns.GetExampleKey() == "off" and "ab" or ns.GetExampleKey() end
local MAP_SIZE = { kind = "slider", label = "Size of this map", get = function() return ns.GetMapSize(GetMapKey()) end,
    set = function(size) ns.SetMapSize(GetMapKey(), size) end,
    save = function() return CopyTable(ns.db.map.sizes) end, -- all of them, for "Skip"
    restore = function(sizes)
        for _, bg in ipairs(ns.BATTLEGROUNDS) do
            ns.SetMapSize(bg.key, sizes[bg.key] or 1)
        end
    end }
ns.Localize(MAP_SIZE)

-- Whose items a step shows: { topic of Options.lua, name of the option there, label = another name here }, or
-- { option = an own one, like = { topic, name } of the option it takes its limits from }.
-- isEssential: also part of the short way. page: of the dashboard, which opens; hasMini: shows the mini view;
-- example: shows the example of a battleground; chapter: of the guide, with explain as the question it answers.
local STEPS = {
    { title = "Style", isEssential = true, page = "overview",
      text = "How all windows look. Try them out, they change at once.",
      items = { { "general", "Style" } } },
    { title = "Pages", isEssential = true, page = "overview", chapter = "help", explain = "What is on which page?",
      text = "What are you interested in? Everything else disappears from the dashboard. Overview and Goals always stay.",
      items = { { "dashboard", "Gear" }, { "dashboard", "Quests & Legacy" }, { "dashboard", "Battlegrounds" },
          { "dashboard", "Duels" }, { "dashboard", "Open world" }, { "dashboard", "History" } } },
    { title = "Your first goal", page = "goals", chapter = "why", explain = "What is there to get in PvP?",
      text = "What do you play for? The addon shows what is missing and how long it takes. For a piece of gear, choose one in the "
          .. "window and click \"Set as goal\". You can also do this later.",
      hasGoals = true },
    { title = "Time ranges", isEssential = true, page = "overview", chapter = "week", explain = "When do a day and a week begin?",
      text = "Which time do the numbers count? What you earned today, this week or this season. What you own always stays the same.\n"
          .. "The mini view and the summary follow the dashboard, or have a time of their own.\n"
          .. "You can change it at any time: with the buttons at the top of the dashboard, with a click on the time in the title of the mini "
          .. "view, or in the options under \"Time ranges\".",
      items = { { "ranges", "Dashboard" }, { "ranges", "Mini view" }, { "ranges", "Summary" } } },
    { title = "Mini view", isEssential = true, hasMini = true, chapter = "helpMini", explain = "What do its numbers mean?",
      text = "A small window that stays on the screen. Drag it to where you want it. This is how it looks outside of battlegrounds. "
          .. "\"Goals\" shows the goals you set, as soon as you have one.\n"
          .. "In the options under \"Mini view\" you choose for each section and each value whether it is shown everywhere, only outside or only "
          .. "inside of battlegrounds.",
      items = { { "mini", "Open by itself outside", label = "Always on the screen" },
          { "mini", "Open by itself inside", label = "In battlegrounds" },
          { "mini", "Rank & Honor outside", label = "Rank & Honor" },
          { "mini", "Battlegrounds outside", label = "Battlegrounds" },
          { "mini", "Goals outside", label = "Goals" },
          { "mini", "Size" }, { "mini", "Opacity" } } },
    { title = "BG Companion", example = true, chapter = "helpCompanion", explain = "How do objectives and callouts work?",
      text = "Your help during a battleground, part of the mini view. This is an example. In a window of their own, objectives and "
          .. "callouts can stand anywhere: drag them there. They then have a size and opacity of their own, "
          .. "later with the corner and a right-click on the edge.",
      items = { { "mini", "BG Companion inside", label = "BG Companion" },
          { "mini", "Objectives inside", label = "Objectives" }, { "mini", "Callouts inside", label = "Callouts" },
          { "mini", "BG Companion: objectives, callouts", label = "In a window of their own" },
          { option = COMPANION_SIZE, like = { "mini", "Size" } }, { option = COMPANION_OPACITY, like = { "mini", "Opacity" } },
          { "mini", "Show an example", label = "Example" } } },
    { title = "Map", example = true, chapter = "helpMap", explain = "What does the map show?",
      text = "The whole battleground with bases, flags and your team. Drag it to its place. The slider or the corner at the bottom "
          .. "right changes its size. Each battleground has a place and a size of its own: choose one after the other below \"Example\".",
      items = { { "map", "Open in battlegrounds" }, { option = MAP_SIZE, like = { "map", "Size AB" } },
          { "map", "Opacity" }, { "map", "Show an example", label = "Example" } } },
    { title = "Summary", chapter = "helpMessages", explain = "What do the shades of the bars mean?",
      text = "Opens after each battleground and shows what it brought.",
      items = { { "summary", "Show after a battleground" }, { "summary", "Closes after" }, { "summary", "Size" },
          { "summary", 1 } } },
    { title = "Messages", chapter = "helpMessages", explain = "When does a message come?",
      text = "Small messages at the top of the screen, never inside a battleground. They can be dragged.",
      items = { { "warnings", "Goal messages" }, { "warnings", 2, label = "Show an example of a goal" },
          { "warnings", "Warn before a cap" }, { "warnings", "Honor from" }, { "warnings", "Marks from" },
          { "warnings", 1, label = "Show an example of a cap" } } },
    { title = "Hotkeys", chapter = "helpCompanion", explain = "What are the callouts?",
      text = "Click a button, then press a key. A right-click removes it. The callouts of the BG Companion have hotkeys, too.",
      items = { { "hotkeys", "Mini view" }, { "hotkeys", "Dashboard" }, { "hotkeys", "Map" } }, hasCalls = true },
}
ns.Localize(STEPS)

local WAYS = {
    { key = "nothing", title = "Nothing", note = "Start with the default settings.", right = "now" },
    { key = "essentials", title = "The essentials", note = "Style, pages, time ranges, mini view." },
    { key = "everything", title = "Everything", note = "Also a goal, BG Companion, map, summary and more." },
}
ns.Localize(WAYS)

local frame
local isOpen = false -- also while it waits for the end of a fight or a battleground
local way = "essentials"
local position = 0 -- 0: the start, one more than there are steps: the end
local showsExample = false -- switched on here, so it is switched off again
local pages = {} -- by step, "start" or "end": { frame, Update, options }
local before = {} -- by option of the open step: its value when the step was opened
local title, count, back, skip, forward
local bars = {}
local Show

local function GetSteps()
    local steps = {}
    for _, step in ipairs(STEPS) do
        if way == "everything" or step.isEssential then
            steps[#steps + 1] = step
        end
    end
    return steps
end

local function GetPage() return pages[position == 0 and "start" or GetSteps()[position] or "end"] end

-- The pages of the steps depend on the way.
local function ForgetSteps()
    for key, page in pairs(pages) do
        if type(key) == "table" then
            page.frame:Hide()
            pages[key] = nil
        end
    end
end

local function UpdatePage()
    local page = GetPage()
    if page and page.Update then
        page.Update()
    end
end

local function Refresh()
    ns.UpdateDashboard()
    ns.UpdateMini()
    UpdatePage()
end

-- Drawing ----------------------------------------------------------------------------------------

local function CreateWrapped(parent, y, content, color)
    local text = ui.CreateText(parent, "GameFontHighlight", "TOPLEFT", LEFT, y)
    text:SetWidth(RIGHT - LEFT)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetSpacing(4)
    ns.Paint(function() text:SetText(color and ns.COLORS[color]:format(content) or content) end)
    return text, y + text:GetStringHeight()
end

local function CreatePageFrame()
    local page = CreateFrame("Frame", nil, frame)
    page:SetAllPoints()
    return page
end

-- An option with its control on the right. y: middle. Returns its updater.
local function CreateControl(page, option, label, y)
    ui.CreateCaption(page, "GameFontHighlight", "LEFT", LEFT, y, "label", label)
    local function Set(value)
        option.set(value)
        Refresh()
    end
    if option.kind == "choice" then
        return (ui.CreateChoice(page, RIGHT, y, 20, option.choices, option.get, Set, true))
    elseif option.kind == "dropdown" then
        return ui.CreateDropdown(frame, page, RIGHT, y, 150, option.getChoices, option.get, Set)
    elseif option.kind == "slider" then
        return ui.CreateSlider(page, RIGHT, y, option.limits, option.get, Set, option.isLate)
    elseif option.kind == "key" then
        return ui.CreateKeyButton(page, RIGHT, y, option.get, Set)
    end
    return ui.CreateCheck(page, RIGHT, y, option.get, Set)
end

local function CreateGoalButtons(page, y)
    local function GetNextRank()
        local info = ns.GetRankInfo()
        return info and info.renownLevel < info.maxLevel and { kind = "rank", rank = info.renownLevel + 1 } or nil
    end
    ui.CreateTextButton(page, LEFT, y + 12, L["A piece of gear"], function() ns.OpenGear("armor", "slot") end, true)
    local rank = ui.CreateTextButton(page, LEFT + 130, y + 12, L["The next rank"], function()
        ns.AddGoal(GetNextRank())
        ns.OpenGoals()
        Refresh()
    end)
    local chosen = ui.CreateText(page, "GameFontHighlight", "TOPLEFT", LEFT, y + 40)
    chosen:SetJustifyH("LEFT")
    chosen:SetSpacing(4)
    return function()
        local goal, names = GetNextRank(), {}
        rank.SetActive(goal ~= nil and not ns.HasGoal(ns.GetGoalKey(goal)))
        local goals = ns.GetGoals(true)
        for index = 1, math.min(3, #goals) do
            names[index] = goals[index].name
        end
        chosen:SetText(names[1] and ns.COLORS.heading:format(L["Your goals"]) .. "\n" .. table.concat(names, "\n") or "")
    end
end

-- The box that leads to the guide.
local function CreateExplanation(page, step)
    local BOX_HEIGHT = 34
    local box = ui.CreatePanel(page, LEFT, EXPLAIN_Y - BOX_HEIGHT / 2, RIGHT - LEFT, BOX_HEIGHT, nil, "Button")
    ui.CreateCaption(box, "GameFontNormal", "LEFT", 12, BOX_HEIGHT / 2, "label", "?")
    ui.CreateCaption(box, "GameFontHighlightSmall", "LEFT", 28, BOX_HEIGHT / 2, "muted", step.explain)
    box:SetScript("OnClick", function() ns.OpenGuide(step.chapter) end)
end

-- name: in English, as in STEPS, or a number; the options know their translated names.
local function GetOption(topic, name)
    local base, place = tostring(name):match("^(.+) (%a+side)$")
    return ns.GetOptions(topic)[base and L[base] .. " " .. place
        or type(name) == "string" and L[name] or name]
end

local function CreateStep(step)
    local page, updaters, options = CreatePageFrame(), {}, {}
    local _, y = CreateWrapped(page, 78, step.text)
    y = y + 14
    if step.hasGoals then
        updaters[1] = CreateGoalButtons(page, y)
    end
    for _, item in ipairs(step.items or {}) do
        local option = item.option or GetOption(item[1], item[2])
        if item.like then
            option.limits = GetOption(item.like[1], item.like[2]).limits
        end
        local label = L[item.label] or option.label or item[2]
        if option.onClick then
            ui.CreateTextButton(page, LEFT, y + ROW_HEIGHT / 2, label, option.onClick)
        else
            options[#options + 1] = option
            updaters[#updaters + 1] = CreateControl(page, option, label, y + ROW_HEIGHT / 2)
        end
        y = y + ROW_HEIGHT
    end
    if step.hasCalls then
        ui.CreateTextButton(page, LEFT, y + ROW_HEIGHT / 2, L["Hotkeys for the callouts"], function()
            ns.OpenOptions("hotkeys")
        end)
    end
    if step.chapter then
        CreateExplanation(page, step)
    end
    return { frame = page, options = options, Update = function()
        for _, update in ipairs(updaters) do
            update()
        end
    end }
end

local function CreateStart()
    local page = CreatePageFrame()
    local _, y = CreateWrapped(page, 54, L["The addon works right away. How much do you want to set up?"])
    y = y + 14
    local cards = {}
    for index, info in ipairs(WAYS) do
        local card, edge, fill = ui.CreatePanel(page, LEFT, y, RIGHT - LEFT, CARD_HEIGHT, nil, "Button")
        ui.CreateCaption(card, "GameFontNormal", "LEFT", 14, 19, "label", info.title)
        ui.CreateCaption(card, "GameFontHighlightSmall", "LEFT", 14, 39, "muted", info.note)
        local right = ui.CreateText(card, "GameFontHighlightSmall", "RIGHT", RIGHT - LEFT - 14, 19)
        local current = way
        way = info.key
        right:SetText(info.right or #GetSteps() .. L[" steps"])
        way = current
        card:SetScript("OnClick", function()
            ForgetSteps()
            way = info.key
            Show(0)
        end)
        cards[index] = { key = info.key, edge = edge, fill = fill }
        y = y + CARD_HEIGHT + 8
    end
    ui.CreateCaption(page, "GameFontNormal", "LEFT", LEFT, y + 18, "label", L["New to PvP in Forever?"])
    ui.CreateCaption(page, "GameFontHighlightSmall", "LEFT", LEFT, y + 36, "muted", L["Honor, marks, ranks and what you get."])
    local basics = ui.CreateTextButton(page, 0, 0, L["PvP Primer"], function() ns.OpenGuide("why") end)
    basics:ClearAllPoints()
    basics:SetPoint("RIGHT", page, "TOPLEFT", RIGHT, -(y + 27))
    ui.CreateCaption(page, "GameFontHighlightSmall", "LEFT", LEFT, y + 66, "muted",
        L["You find all of this again behind the \"?\" in the dashboard."])
    return { frame = page, Update = function()
        for _, card in ipairs(cards) do
            local isChosen = card.key == way
            ns.SetTone(card.fill, isChosen and "selected" or "panel", 0.45)
            ns.SetTone(card.edge, isChosen and "raise" or "panelEdge", 0.6)
        end
    end }
end

local END_TEXTS = {
    { "The button at the minimap", "Left-click opens the dashboard, right-click the mini view, Ctrl-click the options." },
    { "The \"?\" in the dashboard", "Left-click opens the guide with everything about PvP, and this setup. Right-click explains the open page." },
    { "The gear in the dashboard", "All options, each with a short explanation." },
}
ns.Localize(END_TEXTS)

local function CreateEnd()
    local page, y = CreatePageFrame(), 60
    for _, entry in ipairs(END_TEXTS) do
        ui.CreateCaption(page, "GameFontNormal", "LEFT", LEFT, y + 8, "label", entry[1])
        local _, bottom = CreateWrapped(page, y + 22, entry[2])
        y = bottom + 18
    end
    return { frame = page }
end

-- The steps --------------------------------------------------------------------------------------

local function StopExample()
    if showsExample then
        showsExample = false
        ns.SetExample("off")
    end
end

-- Opens what a step is about and closes the rest. step: nil at the start and at the end.
local function ShowWindows(step)
    ns.isMiniPreview = step ~= nil and step.hasMini or nil
    if step and step.example then
        if ns.GetExampleKey() == "off" then
            showsExample = true
            ns.SetExample("ab")
        end
    else
        StopExample()
    end
    if step and step.page then
        ns.OpenDashboard(step.page)
    else
        ns.HideDashboard()
    end
    ns.UpdateMini()
end

local function Close()
    isOpen = false
    frame:Hide()
    ns.isMiniPreview = nil
    StopExample()
    ns.UpdateMini()
    ns.UpdateDashboard() -- the guide has a button for the way back
end

-- The start is 0; again the same position: only a card was chosen there.
function Show(newPosition)
    local hasMoved = newPosition ~= position
    position = newPosition
    local steps = GetSteps()
    local step = steps[position]
    local isStart, isEnd = position == 0, position > #steps
    local key = isStart and "start" or isEnd and "end" or step
    if not pages[key] then
        pages[key] = isStart and CreateStart() or isEnd and CreateEnd() or CreateStep(step)
    end
    for other, page in pairs(pages) do
        page.frame:SetShown(other == key)
    end
    title:SetText(ns.COLORS.heading:format(isStart and "Forever PvP Companion" or isEnd and L["All set"] or step.title))
    count:SetText(step and ns.COLORS.muted:format(L["Step %d of %d"]:format(position, #steps)) or "")
    local space = 6
    local width = (RIGHT - LEFT - (#steps - 1) * space) / #steps
    for index = 1, #STEPS do
        local bar = bars[index]
        bar:SetShown(step ~= nil and index <= #steps)
        bar:SetSize(width, 4)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", LEFT + (index - 1) * (width + space), -62)
        if index <= position then
            ns.SetTone(bar, "selected", 1, true)
        else
            ns.SetTone(bar, "well", 0.4, true)
        end
    end
    back:SetShown(not isStart)
    skip:SetShown(step ~= nil)
    forward.SetLabel(isStart and (way == "nothing" and L["Close"] or L["Start"]) or isEnd and L["Open dashboard"] or L["Next"])
    if hasMoved then
        before = {}
        for _, option in ipairs(pages[key].options or {}) do
            before[option] = { value = (option.save or option.get)() }
        end
        ShowWindows(step)
    end
    UpdatePage()
end

-- Goes on and takes back what was changed in this step.
local function Skip()
    for _, option in ipairs(GetPage().options or {}) do
        if option.restore then
            option.restore(before[option].value)
        elseif option.get() ~= before[option].value then
            option.set(before[option].value)
        end
    end
    Refresh()
    Show(position + 1)
end

local function GoOn()
    if position == 0 and way == "nothing" then
        Close()
    elseif position > #GetSteps() then
        Close()
        ns.OpenDashboard("overview")
    else
        Show(position + 1)
    end
end

-- The window -------------------------------------------------------------------------------------

local function MustWait() return not ns.ready or ns.char.pending ~= nil or InCombatLockdown() or ns.IsWindowHelpOpen() end

local function Create()
    ns.db.setup = ns.db.setup or {}
    frame = CreateFrame("Frame", "ForeverPvPCompanionSetup", UIParent)
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    ns.MakeMovable(frame, ns.db.setup, "position", -430, -50)
    tinsert(UISpecialFrames, "ForeverPvPCompanionSetup") -- closes with Escape
    ns.AddWindowBackground(frame)
    title = ui.CreateText(frame, "GameFontNormal", "LEFT", LEFT, 28, 18)
    count = ui.CreateText(frame, "GameFontHighlightSmall", "LEFT", LEFT, 49)
    for index = 1, #STEPS do
        bars[index] = frame:CreateTexture(nil, "ARTWORK")
    end
    ns.AddButton(frame, { symbol = "Close", tooltip = L["Close"], onClick = Close }, 16, 18)
    back = ui.CreateTextButton(frame, LEFT, BUTTON_Y, L["Back"], function() Show(position - 1) end)
    skip = ui.CreateTextButton(frame, 0, 0, L["Skip"], Skip)
    skip:ClearAllPoints()
    skip:SetPoint("LEFT", back, "RIGHT", 8, 0)
    ui.SetTooltip(skip, function()
        ui.SetTooltipTitle(L["Skip"])
        GameTooltip:AddLine(L["Goes on without changing anything in this step."], 1, 1, 1)
    end)
    forward = ui.CreateTextButton(frame, 0, 0, L["Start"], GoOn, true)
    forward:ClearAllPoints()
    forward:SetPoint("RIGHT", frame, "TOPLEFT", RIGHT, -BUTTON_Y)
    frame:SetScript("OnHide", function()
        if isOpen and not MustWait() and not frame:IsShown() then -- with Escape
            Close()
        end
    end)
    ns.Paint(function()
        if frame:IsShown() then
            Show(position)
        end
    end)
end

function ns.IsSetupOpen() return isOpen end

-- Hides it while it has to wait, or shows it again.
function ns.UpdateSetup()
    if isOpen then
        frame:SetShown(not MustWait())
    end
end

-- From the guide: shows again what the open step is about.
function ns.ReturnToSetup()
    ShowWindows(GetSteps()[position])
    UpdatePage()
end

function ns.OpenSetup()
    if MustWait() then
        ns.Print(L["the setup opens after the fight or battleground."])
    end
    if not frame then
        Create()
    end
    ForgetSteps()
    way, isOpen = "essentials", true
    position = -1 -- so that the windows are arranged anew
    Show(0)
    frame:SetShown(not MustWait())
end

-- Called by Core.lua. isFirstStart: there was no saved data at all.
function ns.StartSetup(isFirstStart)
    if isFirstStart then
        ns.db.setup = { isDue = true }
    end
    C_Timer.NewTicker(WAIT_SECONDS, function()
        if ns.db.setup and ns.db.setup.isDue and not MustWait() then
            ns.db.setup.isDue = nil
            ns.OpenSetup()
        elseif isOpen and frame:IsShown() == MustWait() then
            frame:SetShown(not MustWait())
        end
    end)
end
