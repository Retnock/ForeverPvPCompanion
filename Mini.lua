-- Mini view: a small movable frame with a title bar, which also names the time range. The settings
-- button and right-click open the menu.
-- Below the title follow sections, divided by lines; the menu has one entry for each.
--   Rank & Honor        one line each: state, gain of the range, forecast, honor per hour
--   BG Companion        only while in a battleground: first its numbers, only what this one brought so far; below a
--                       line objectives and callouts, which can have a window of their own, see Companion.lua; their
--                       clicks work during a fight, too
--   Battlegrounds       all of them in columns, for the selected range
--   Goals               the first ones, each a bar with its numbers; only if there are any
-- A click on the time range shows the next one. A click on rank or honor opens the overview, on "Battlegrounds" their
-- page, on a column or the current battleground the same page with this battleground, on the goal the page of goals.
-- During a fight these clicks do nothing.
-- A click on the handle of a dividing line moves the section below it into a window of its own: only its content, with
-- its own size, open and closed together with the mini view. It hangs below the mini view until it is dragged somewhere
-- else; dragged back to the mini view, it becomes a section again. The first section always stays.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local INDENT = 16 -- of the values below their section in the menu
local LIGHT_OPACITY = 0.2 -- under the mouse; half of that in the dashboard, because the areas are large
local LATE_JOIN_SECONDS = 90 -- shorter differences are loading time, not a late join

local FormatChange, FormatDuration = ns.FormatChange, ns.FormatDuration
local IsSecret = ns.IsSecret

ns.MINI_OPACITY = 0.9 -- of the background, by default
ns.GOAL_COUNTS = {} -- how many goals mini view and tooltip can show
for count = 1, 5 do
    ns.GOAL_COUNTS[count] = { key = count, label = tostring(count) }
end
ns.GOAL_COUNT = 3 -- by default
local settings
local frame
local ShowRows
local SetTitle
local painters = {} -- paint the backgrounds of all windows again
local rangeButton -- over the time range in the title
local areaLights = {} -- under the mouse, on everything that can be clicked; not during a fight
local dockLight -- on the mini view, while a window dragged there would become a section again
local windows = {} -- of the detached sections by key: { frame, ShowRows }

local function GetRange()
    return ns.ResolveRange(settings.range)
end

-- What the battleground in progress, or the example of the options, brought.
local function GetGain(key)
    if ns.example then
        return ns.example.gains[key] or ns.example.gains.reputation
    end
    return ns.GetMatchGain(key)
end

local function MatchChange(key)
    local gain = GetGain(key) or 0
    return gain == 0 and "0" or FormatChange(gain, -gain)
end

-- The two lines of the current battleground: "Current AB" with the reputation, below it the clock with honor
-- and kills. "Current", because this section is not about the time range.
-- After a late join a third line tells how long the match had been running and how long the player has been in it.
local function GetMatchRows()
    local match = ns.example or ns.char.pending
    local bg = ns.GetBattlegroundByName(match.name)
    local first = { text = ns.COLORS.heading:format((ns.example and L["Example "] or L["Current "])
        .. (bg and bg.key:upper() or L[match.name])) }
    local own = time() - match.start
    local seconds = ns.example and own or C_PvP.GetActiveMatchDuration()
    if not seconds or IsSecret(seconds) then
        return first, { spread = {} }
    end
    local second = { spread = { ns.FormatClock(seconds) }, reserve = { "00:00", "Honor  +000" } }
    if seconds - own >= LATE_JOIN_SECONDS then
        return first, second, { text = ns.COLORS.muted:format(L["Joined after %s, played %s"]:format(
            FormatDuration(seconds - own), FormatDuration(own))) }
    end
    return first, second
end

-- The sections, in this order in the mini view and in the menu. parent: this one is switched on and off with that
-- section and has no entry of its own in the menu. windowLabel: where its window is meant.
local SECTIONS = {
    { key = "overall", label = "Rank & Honor", isFixed = true },
    { key = "current", label = "BG Companion", windowLabel = "BG Companion: numbers", isInsideOnly = true },
    { key = "companion", label = "Objectives & Callouts", isInsideOnly = true, parent = "current",
        windowLabel = "BG Companion: objectives, callouts" },
    { key = "battlegrounds", label = "Battlegrounds" },
    { key = "goals", label = "Goals" },
}
ns.Localize(SECTIONS)
ns.MINI_SECTIONS = SECTIONS

-- read(context) adds rows to the element's section, or to its block if it has one:
--   context.addRow(row)                a row across the full width, see Table.lua
--   context.addAll(label, getCell)     one column per battleground
-- context.first, context.second  the two rows of the current battleground
-- context.bg            battleground the player is in, if it is a known one
-- context.IsShown(key)  whether another element is ticked
-- context.totals        { gained, spent } per key in the selected range
local ELEMENTS = {
    {
        key = "rank", label = "Rank", section = "overall",
        read = function(context)
            local info = ns.GetRankInfo()
            if not info then
                return
            end
            -- Without the title of the rank: some are very long.
            local label, target = ns.COLORS.label:format("R" .. info.renownLevel), "overview"
            if info.renownLevel >= info.maxLevel then
                context.addRow({ text = label, value = L["highest rank"], target = target })
                return
            end
            local change = context.totals.rank
            local bar = ns.GetRankBar(info, change and change[1])
            if change and change[1] > 0 then
                bar.text = ("%s (%s)"):format(bar.text, FormatChange(change[1]))
            end
            local games = context.IsShown("forecast") and ns.GetRankForecast(info)
            context.addRow({ text = label, bar = bar, right = games and L["~%s BGs"]:format(ns.Format(games)) or nil,
                target = target })
        end,
    },
    {
        key = "forecast", label = "BGs to the next rank", section = "overall", -- part of the rank bar
    },
    {
        key = "honor", label = "Honor", section = "overall",
        read = function(context)
            local change = context.totals.honor or {}
            local rate = context.IsShown("honorRate") and ns.GetHonorPerHour(GetRange(), settings.honorRateBasis)
            context.addRow({
                text = ns.COLORS.label:format(L["Honor"]),
                value = ns.FormatWithChange(ns.char.last.honor or 0, change[1], change[2]),
                right = rate and ns.Format(rate) .. "/h" or nil,
                target = "overview",
            })
        end,
    },
    {
        key = "honorRate", label = "Honor/h (next to honor)", section = "overall", -- part of the honor line
    },
    {
        key = "currentReputation", label = "Rep", section = "current",
        read = function(context)
            local bar, points
            if context.bg then
                bar, points = ns.GetReputationBar(context.bg, GetGain("rep:" .. context.bg.key))
            end
            if bar then
                local change = MatchChange("rep:" .. context.bg.key)
                bar.text = points > 0 and change ~= "0" and ("%s (%s)"):format(bar.text, change) or bar.text
                context.first.bar, context.first.barLabel = bar, ns.COLORS.label:format(L["Rep"])
            end
        end,
    },
    {
        key = "currentHonor", label = "Honor", section = "current",
        read = function(context)
            table.insert(context.second.spread, ns.FormatLabeled(L["Honor"], MatchChange("honor")))
        end,
    },
    {
        key = "currentKills", label = "KB/HK/D (killing blows, honorable kills, deaths)", section = "current",
        read = function(context)
            local killingBlows, kills, deaths
            if ns.example then
                killingBlows, kills, deaths = unpack(ns.example.kills)
            else
                killingBlows, kills, deaths = ns.GetMatchKills()
            end
            context.second.locked = {
                ns.FormatLabeled("KB/HK/D", "%s / %s / %s"), killingBlows, kills, deaths,
                widest = "KB/HK/D  00 / 000 / 00", usual = "KB/HK/D  0 / 00 / 0",
            }
        end,
    },
    {
        key = "objectives", label = "Objectives", section = "current", block = "companion",
        read = function(context)
            for _, row in ipairs(ns.GetObjectiveRows()) do
                context.addRow(row)
            end
        end,
    },
    {
        key = "callouts", label = "Callouts", section = "current", block = "companion",
        read = function(context)
            for _, row in ipairs(ns.GetCalloutRows()) do
                context.addRow(row)
            end
        end,
    },
    {
        key = "record", label = "W/L", section = "battlegrounds",
        read = function(context)
            context.addAll("W/L", function(bg)
                return ns.FormatRecord(ns.GetRecord(GetRange(), bg))
            end)
        end,
    },
    {
        key = "time", label = "Time", section = "battlegrounds",
        read = function(context)
            context.addAll(L["Time"], function(bg)
                local seconds = ns.GetBattlegroundTime(GetRange(), bg)
                return seconds > 0 and FormatDuration(seconds) or "-"
            end)
        end,
    },
    {
        key = "marks", label = "Marks", section = "battlegrounds",
        read = function(context)
            context.addAll(L["Marks"], function(bg)
                local key = "mark:" .. bg.key
                local change = context.totals[key] or {}
                return ns.FormatWithChange(ns.char.last[key] or 0, change[1], change[2])
            end)
        end,
    },
    {
        key = "reputation", label = "Rep", section = "battlegrounds",
        read = function(context)
            context.addAll(L["Rep"], function(bg)
                local change = context.totals["rep:" .. bg.key]
                return (ns.GetReputationBar(bg, change and change[1]))
            end)
        end,
    },
    {
        key = "goal", label = "Progress", section = "goals",
        read = function(context)
            for _, row in ipairs(ns.GetGoalRows()) do -- without a goal the section is hidden
                row.target = "goals"
                context.addRow(row)
            end
        end,
    },
}
ns.Localize(ELEMENTS)

ns.MINI_ELEMENTS = ELEMENTS

-- What is ticked is kept separately for inside and outside battlegrounds.
-- The example shows what is chosen for battlegrounds. ns.miniExplained: everything, while Help.lua explains it.
local function GetShown()
    if ns.miniExplained then
        return ns.miniExplained
    end
    return ns.char and (ns.char.pending or ns.example) and settings.shown.inside or settings.shown.outside
end

-- Heading of the battlegrounds with the sums of all of them: "1 / 4 (20%)   1h 14m".
local function GetBattlegroundsHeading(context)
    local parts = {}
    if context.IsShown("record") then
        local played, won = ns.GetRecord(GetRange())
        parts[1] = played > 0 and ns.FormatRecord(played, won) or nil
    end
    if context.IsShown("time") then
        parts[#parts + 1] = FormatDuration(ns.GetBattlegroundTime(GetRange()))
    end
    return ns.COLORS.heading:format(L["Battlegrounds"]) .. "   " .. table.concat(parts, "   ")
end

local CreateSectionWindow -- further down

-- The edges of a frame in pixels: left, right, bottom, top.
local function GetEdges(window)
    local pixels = window:GetEffectiveScale()
    local left, top = window:GetLeft() * pixels, window:GetTop() * pixels
    return left, left + window:GetWidth() * pixels, top - window:GetHeight() * pixels, top
end

-- Windows without a place of their own hang below the mini view, one below the other; above it if there is no room.
local WINDOW_GAP = 8
local function PlaceSectionWindows()
    if ns.IsLayoutFrozen() then
        return
    end
    local hanging, height = {}, 0
    for _, section in ipairs(SECTIONS) do
        local window = windows[section.key] and windows[section.key].frame
        if window and window:IsShown() and not window.isMoving
            and not settings.windows[section.key].position then
            hanging[#hanging + 1] = window
            height = height + (window:GetHeight() + WINDOW_GAP) * window:GetEffectiveScale()
        end
    end
    if not hanging[1] then
        return
    end
    local _, _, bottom, top = GetEdges(frame)
    local screen = UIParent:GetHeight() * UIParent:GetEffectiveScale()
    local isAbove = height > bottom and height <= screen - top
    local previous = frame
    for _, window in ipairs(hanging) do
        window:ClearAllPoints()
        if isAbove then
            window:SetPoint("BOTTOMLEFT", previous, "TOPLEFT", 0, WINDOW_GAP)
        else
            window:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -WINDOW_GAP)
        end
        previous = window
    end
end

-- rows: nil while the section has nothing to show or stands in the mini view.
local function ShowSectionWindow(key, rows)
    local window = windows[key]
    if rows and not window then
        window = CreateSectionWindow(key)
        windows[key] = window
    end
    if window then
        window.frame:SetShown(rows ~= nil)
        if rows then
            window.ShowRows(rows)
        end
    end
end

-- The kind of each row: the same text means that everything stands at the same place.
local function GetLayout(allRows, detached)
    local kinds = {}
    local function Add(rows)
        for _, row in ipairs(rows) do
            kinds[#kinds + 1] = row.isDivider and "-" or tostring(row.height or "")
        end
        kinds[#kinds + 1] = "/"
    end
    Add(allRows)
    for _, section in ipairs(SECTIONS) do
        Add(detached[section.key] or {})
    end
    return table.concat(kinds, " ")
end

local lastLayout
local function Update()
    if not ns.ready then
        return
    end
    local match = ns.example or ns.char.pending
    local isOpen
    if ns.miniExplained then
        isOpen = true
    elseif ns.example then
        isOpen = not ns.example.isMiniClosed
    elseif match then
        isOpen = settings.openInside
    else
        isOpen = settings.openOutside or ns.isMiniPreview -- see Setup.lua
    end
    local isFrozen = ns.IsLayoutFrozen()
    isOpen = isOpen or isFrozen -- closes after the fight
    frame:SetShown(isOpen)
    if not isOpen then
        ns.UpdateCallButtons()
        for key in pairs(windows) do
            ShowSectionWindow(key, nil)
        end
        return
    end

    local shown = GetShown()
    local range = ns.GetRangeLabel(GetRange())
    local rows
    local context = {
        IsShown = function(key)
            return shown[key]
        end,
        bg = match and ns.GetBattlegroundByName(match.name),
        totals = ns.GetRangeTotals(GetRange()),
        addRow = function(row)
            rows[#rows + 1] = row
        end,
    }

    local allRows = {}
    local detached = {} -- rows by section
    for _, section in ipairs(SECTIONS) do
        rows = {}
        shown = section.isInsideOnly and not ns.miniExplained and settings.shown.inside or GetShown()
        if shown[section.parent or section.key] and (match or not section.isInsideOnly) then
            context.addAll = ns.CreateBattlegroundRows(rows)
            if section.key == "current" and (shown.currentReputation or shown.currentHonor or shown.currentKills) then
                rows[1], rows[2], rows[3] = GetMatchRows()
                context.first, context.second = rows[1], rows[2]
                for _, row in ipairs(rows) do
                    row.target = context.bg
                end
            end
            for _, element in ipairs(ELEMENTS) do
                if element.read and (element.block or element.section) == section.key
                    and context.IsShown(element.key) then
                    local count = #rows
                    element.read(context)
                    for index = count + 1, ns.miniExplained and #rows or 0 do -- see Help.lua
                        local name = "mini." .. element.key
                        rows[index].regions = { name, name .. "." .. index - count }
                    end
                end
            end
        end
        if #rows > 0 and section.key == "battlegrounds" then
            table.insert(rows, 1, { text = GetBattlegroundsHeading(context), target = "battlegrounds" })
        end
        for _, row in ipairs(ns.miniExplained and rows or {}) do
            row.regions = row.regions or {}
            table.insert(row.regions, "mini." .. section.key)
        end
        if ns.miniExplained then
            if #rows > 0 and #allRows > 0 then
                allRows[#allRows + 1] = { isDivider = true, key = section.key }
            end
            for _, row in ipairs(rows) do
                allRows[#allRows + 1] = row
            end
        elseif settings.windows[section.key].isDetached then
            detached[section.key] = rows[1] and rows
        else
            settings.windows[section.key].position = nil -- detached again, it begins below the mini view
            if #rows > 0 and #allRows > 0 then
                allRows[#allRows + 1] = { isDivider = true, key = section.key }
            end
            for _, row in ipairs(rows) do
                allRows[#allRows + 1] = row
            end
        end
    end
    -- Whatever would move something during a fight has to wait, see Companion.lua.
    local layout = GetLayout(allRows, detached)
    if isFrozen and layout ~= lastLayout then
        return
    end
    lastLayout = layout
    rangeButton:SetSize(rangeButton.GetTextWidth(range) + 8, 16)
    local selected = ns.style.selected
    for _, light in ipairs(areaLights) do
        -- As part of the color: SetAlpha might replace the opacity set with it instead of reducing it.
        light:SetVertexColor(selected[1], selected[2], selected[3], InCombatLockdown() and 0 or LIGHT_OPACITY)
    end
    ShowRows(allRows, SetTitle(ns.GetTitle() .. "   " .. ns.COLORS.value:format(range)))
    for _, section in ipairs(SECTIONS) do
        ShowSectionWindow(section.key, detached[section.key])
    end
    PlaceSectionWindows()
    ns.UpdateCallButtons()
end

-- Shows a value at the right edge of a menu entry. The game runs this again after every choice,
-- so the width has to fit the longest value from the start.
local function ShowValue(entry, values, getValue)
    entry:AddInitializer(function(button)
        local text = button:AttachFontString()
        text:SetFontObject(GameFontHighlightSmall)
        text:SetPoint("RIGHT", -20, 0) -- left of the submenu arrow
        text:SetTextColor(0.6, 0.6, 0.6)
        text:SetText(getValue())
        local widest = text:GetStringWidth()
        for _, value in ipairs(values) do
            text:SetText(value)
            widest = math.max(widest, text:GetStringWidth())
        end
        -- Texts in menus are 150 wide and left-aligned unless told otherwise.
        widest = widest + 10 -- digits differ in width, and text that does not fit is cut off
        text:SetWidth(widest)
        text:SetJustifyH("RIGHT")
        text:SetText(getValue())
        return button.fontString:GetStringWidth() + 20 + widest + 20, 20
    end)
end

-- Adds a submenu in which exactly one of the options is selected. notes: optional explanation, one
-- menu line per line of text. isRange: the options are time ranges, incomplete ones get a star.
local function AddChoice(root, label, options, get, set, notes, isRange)
    local submenu = root:CreateButton(label)
    local labels = {}
    local hasStar = false
    for index, option in ipairs(options) do
        labels[index] = option.label
        local star = isRange and ns.GetRangeLabel(option.key) and ns.GetRangeStar(option.key) or ""
        hasStar = hasStar or star ~= ""
        submenu:CreateRadio(option.label .. star,
            function(key) return get() == key end,
            function(key)
                set(key)
                Update()
            end,
            option.key):SetResponse(MenuResponse.Refresh) -- by default a choice closes the menu
    end
    ShowValue(submenu, labels, function()
        for _, option in ipairs(options) do
            if option.key == get() then
                return option.label
            end
        end
        return ""
    end)
    for line in (notes or ""):gmatch("[^\n]+") do
        submenu:CreateTitle(ns.ForDark(ns.COLORS.muted:format(line)))
    end
    if hasStar then
        submenu:CreateTitle(ns.ForDark(ns.COLORS.muted:format(ns.GetStarNote())))
    end
end

local OPACITIES = { { key = "opacity", label = "Background" }, { key = "barOpacity", label = "Bars and tiles" } }
ns.Localize(OPACITIES)
ns.WINDOW_OPACITIES = OPACITIES -- each window of a section has both of its own

-- The two opacities of the window of a section, in steps of 10 %; the options have all values.
local function AddOpacities(root, key)
    local store = settings.windows[key]
    root:CreateTitle(L["Opacity of this window"])
    for _, opacity in ipairs(OPACITIES) do
        local submenu = root:CreateButton(opacity.label)
        local function GetPercent() return math.floor(store[opacity.key] * 100 + 0.5) end
        for percent = 0, 100, 10 do
            submenu:CreateRadio(percent .. " %",
                function(value) return GetPercent() == value end,
                function(value) ns.SetWindowOpacity(key, opacity.key, value / 100) end,
                percent):SetResponse(MenuResponse.Refresh)
        end
        ShowValue(submenu, { "100 %" }, function() return GetPercent() .. " %" end)
    end
    root:CreateDivider()
end

local function AddToggle(root, label, target, key)
    return root:CreateCheckbox(label,
        function() return target[key] end,
        function()
            target[key] = not target[key]
            Update()
        end)
end

-- A submenu per section of the mini view: a tick for all of it, then one for each value, once for
-- outside and once for inside battlegrounds.
local function AddSection(root, section)
    local submenu = root:CreateButton(section.label)
    local function AddList(title, shown)
        submenu:CreateTitle(title)
        AddToggle(submenu, ns.ForDark(ns.COLORS.heading:format(section.label)), shown, section.key)
        for _, element in ipairs(ELEMENTS) do
            if element.section == section.key then
                AddToggle(submenu, element.label, shown, element.key):AddInitializer(function(button)
                    button.leftTexture1:SetPoint("LEFT", INDENT, 0) -- the label is attached to the box
                end)
            end
        end
    end
    if not section.isFixed then
        AddToggle(submenu, L["Own window"], settings.windows[section.key], "isDetached")
        for _, child in ipairs(SECTIONS) do
            if child.parent == section.key then
                AddToggle(submenu, L["Own window for "] .. ns.ToSentence(child.label), settings.windows[child.key],
                    "isDetached")
            end
        end
        if section.key == "goals" then
            AddChoice(submenu, L["How many"], ns.GOAL_COUNTS, function() return settings.goalCount end,
                function(count) settings.goalCount = count end, L["In the tooltip, too."])
        end
        submenu:CreateDivider()
    end
    if not section.isInsideOnly then
        AddList(L["Outside battlegrounds"], settings.shown.outside)
        submenu:CreateDivider()
    end
    AddList(L["In battlegrounds"], settings.shown.inside)

    -- The list that applies right now.
    ShowValue(submenu, { "9 / 9", L["Off (outside BG)"] }, function()
        local shown = section.isInsideOnly and settings.shown.inside or GetShown()
        if not shown[section.key] then
            local other = shown == settings.shown.inside and settings.shown.outside or settings.shown.inside
            if section.isInsideOnly or not other[section.key] then
                return L["Off"]
            end
            return shown == settings.shown.inside and L["Off (in BG)"] or L["Off (outside BG)"]
        end
        local count, total = 0, 0
        for _, element in ipairs(ELEMENTS) do
            if element.section == section.key then
                total = total + 1
                count = count + (shown[element.key] and 1 or 0)
            end
        end
        return ("%d / %d"):format(count, total)
    end)
end

-- window: the key of the section whose own window was clicked, nil for the mini view.
local function OpenMenu(window)
    MenuUtil.CreateContextMenu(frame, function(_, root)
        root:CreateTitle(ns.ForDark(ns.GetTitle()))
        if window then
            AddOpacities(root, window)
        end
        AddChoice(root, L["Time range"], ns.MINI_RANGES,
            function() return settings.range end,
            function(key) settings.range = key end,
            L["Week: "] .. ns.GetRangeNote("week"), true)
        root:CreateDivider()
        for _, section in ipairs(SECTIONS) do
            if not section.parent then
                AddSection(root, section)
            end
        end
        root:CreateDivider()
        AddToggle(root, L["Open in battlegrounds"], settings, "openInside")
        AddToggle(root, L["Open outside battlegrounds"], settings, "openOutside")
        AddToggle(root, L["Lock position"], settings, "locked")
        AddToggle(root, L["Lock size"], settings, "sizeLocked")
        root:CreateDivider()
        root:CreateButton(L["All options"], function() ns.OpenDashboard(ns.OPTIONS_PAGE) end)
    end)
end

local function LoadSettings()
    ns.db.mini = ns.db.mini or {}
    settings = ns.db.mini
    if settings.openInside == nil then
        -- First start, or settings from 0.2.0, where "bg" was the default for every element.
        settings.openInside = true
        settings.openOutside = settings.pinned or false
        settings.pinned, settings.recordRange = nil, nil
        settings.elements = settings.elements or {}
        for key, mode in pairs(settings.elements) do
            settings.elements[key] = mode == "bg" and "on" or mode
        end
    end
    settings.honorRateBasis = settings.honorRateBasis or "pvp"
    if not settings.shown then
        -- Earlier each element had one mode: "on", "bg" (only in battlegrounds) or "off".
        settings.shown = { inside = {}, outside = {} }
        for key, mode in pairs(settings.elements or {}) do
            settings.shown.inside[key] = mode ~= "off"
            settings.shown.outside[key] = mode == "on"
        end
        settings.elements = nil
    end
    if settings.shown.inside.current == nil then
        -- The current battleground has its own section now, so the table of all of them starts off.
        settings.shown.inside.battlegrounds = false
    end
    for _, shown in pairs(settings.shown) do
        if shown.ranks ~= nil then -- rank and honor were two sections for a while
            shown.overall = shown.ranks or shown.honors
            shown.rank = shown.rank and (shown.ranks or not shown.overall)
            shown.honor = shown.honor and (shown.honors or not shown.overall)
            shown.ranks, shown.honors = nil, nil
        end
        for _, list in ipairs({ SECTIONS, ELEMENTS }) do
            for _, entry in ipairs(list) do
                if shown[entry.key] == nil then
                    shown[entry.key] = true
                end
            end
        end
    end
    settings.range = ns.GetValidRange(settings.range or "dashboard")
    if not settings.canFollow then -- once: the range used to be separate, now it follows the dashboard by default
        settings.canFollow, settings.range = true, "dashboard"
    end
    settings.size = settings.size or 1
    settings.goalCount = settings.goalCount or ns.GOAL_COUNT
    settings.opacity = settings.opacity or ns.MINI_OPACITY
    settings.windows = settings.windows or {} -- per section: { isDetached, position, size, opacity, barOpacity }
    for _, section in ipairs(SECTIONS) do
        settings.windows[section.key] = settings.windows[section.key] or { isDetached = false, size = 1 }
        for _, opacity in ipairs(OPACITIES) do -- they begin with that of the mini view
            local window = settings.windows[section.key]
            window[opacity.key] = window[opacity.key] or settings.opacity
        end
    end
    ns.db.weekMode = nil
end

local function GetOpacity() return settings.opacity end

-- What the mini view and the windows of its sections share. store: their settings with position, size and opacity.
-- key: of the section, nil for the mini view.
local function CreateWindow(name, store, setSize, key)
    local window = CreateFrame("Frame", name, UIParent)
    window:SetSize(1, 1)
    window:SetScale(store.size)
    local position = store.position
    if position then
        window:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    else
        window:SetPoint("CENTER", 0, 200)
    end
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function()
        if not settings.locked and not ns.IsLayoutFrozen() then
            window:StartMoving()
        end
    end)
    window:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        local point, _, relativePoint, x, y = window:GetPoint(1)
        store.position = { point, relativePoint, x, y }
    end)
    window:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            OpenMenu(key)
        end
    end)
    window:Hide()
    painters[#painters + 1] = ns.AddWindowBackground(window, function() return store.opacity end)
    local grip = ns.CreateGrip(window, 12, function() return store.size end, setSize, function(isDragging)
        if isDragging then
            GameTooltip:SetText(ns.COLORS.heading:format(("%d%%"):format(store.size * 100 + 0.5)))
        else
            GameTooltip:Hide()
        end
    end)
    grip.IsLocked = function() return settings.sizeLocked or ns.IsLayoutFrozen() end
    return window, grip
end

-- A button over a part of a window, for clicks outside of fights. The window can still be dragged there, and a
-- right-click opens the menu.
local function CreateClickArea(window, onClick, key)
    local area = CreateFrame("Button", nil, window)
    area:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    area:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            OpenMenu(key)
        elseif not InCombatLockdown() then
            onClick()
        end
    end)
    area:RegisterForDrag("LeftButton")
    for _, script in ipairs({ "OnDragStart", "OnDragStop" }) do
        area:SetScript(script, function() window:GetScript(script)(window) end)
    end
    areaLights[#areaLights + 1] = ns.AddHover(area, 3)
    return area
end

-- For the tables: an area that opens a page. Targets: the key of a page or one of ns.BATTLEGROUNDS.
local function CreateTargetArea(window, getTarget, key)
    return CreateClickArea(window, function()
        local target = getTarget()
        if type(target) == "table" then
            ns.OpenBattleground(target)
        elseif target == "battlegrounds" then
            ns.OpenBattleground(nil)
        else
            ns.OpenDashboard(target)
        end
    end, key)
end

-- title: the text of the title bar, which ends with the time range.
local function CreateRangeButton(title)
    local function ShowTooltip()
        local range = GetRange()
        GameTooltip:SetOwner(rangeButton, "ANCHOR_TOP")
        GameTooltip:SetText(ns.COLORS.heading:format(ns.GetRangeLabel(range)))
        GameTooltip:AddLine(ns.GetRangeNote(range), 1, 1, 1, true)
        if ns.IsRangePartial(range) then
            GameTooltip:AddLine(ns.COLORS.muted:format(ns.GetStarNote()))
        end
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Click for the next time range."]))
        GameTooltip:Show()
    end
    rangeButton = CreateClickArea(frame, function()
        local nextRange = ns.GetNextRange(GetRange())
        if settings.range == "dashboard" then
            ns.SetDashboardRange(nextRange)
        else
            settings.range = nextRange
            Update()
            ns.UpdateDashboard() -- the options may be open
        end
        ShowTooltip()
    end)
    rangeButton:SetPoint("RIGHT", title, "RIGHT", 4, 0)
    rangeButton:SetScript("OnEnter", ShowTooltip)
    rangeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local ruler = ns.CreateFontString(frame, "GameFontNormalSmall")
    ruler:SetShown(false)
    rangeButton.GetTextWidth = function(text)
        ruler:SetText(text)
        return ruler:GetStringWidth()
    end
end

local function SetDetached(key, isDetached)
    settings.windows[key].isDetached = isDetached
    Update()
    ns.UpdateDashboard() -- the options may be open
end

-- Whether letting go of a dragged window puts its section back: the mouse has to be over the mini view, so that the
-- window can be placed right next to it.
local function IsAtMini() return frame:IsMouseOver() end

CreateSectionWindow = function(key)
    local store = settings.windows[key]
    local window, grip
    local function SetSize(size, left, top)
        store.size = ns.LimitSize(size, window:GetWidth(), window:GetHeight())
        if store.position then
            ns.ScaleWindow(window, store, "position", store.size, left, top)
        else
            window:SetScale(store.size)
            PlaceSectionWindows()
        end
    end
    window, grip = CreateWindow("ForeverPvPCompanionMini_" .. key, store, SetSize, key)

    -- Dragging: the mini view lights up as soon as letting go would put the section back.
    local watcher = CreateFrame("Frame", nil, window)
    window.isMoving = false
    local function StopMoving()
        window:StopMovingOrSizing()
        window.isMoving = false
        watcher:SetScript("OnUpdate", nil)
        dockLight:SetShown(false)
    end
    window:SetScript("OnDragStart", function()
        if settings.locked or ns.IsLayoutFrozen() then
            return
        end
        window.isMoving = true
        PlaceSectionWindows() -- others hang on this one
        window:StartMoving()
        watcher:SetScript("OnUpdate", function() dockLight:SetShown(IsAtMini()) end)
    end)
    window:SetScript("OnDragStop", function()
        if not window.isMoving then
            return
        end
        StopMoving()
        if IsAtMini() then
            SetDetached(key, false)
        else
            ns.ScaleWindow(window, store, "position", store.size) -- remembers the place
        end
    end)
    window:SetScript("OnHide", function()
        if window.isMoving then
            StopMoving()
        end
    end)

    local handle = ns.CreateHandle(window, L["Click to put this section back into the mini view, or drag it there."],
        function() SetDetached(key, false) end, function() OpenMenu(key) end)
    handle:SetPoint("TOP", 0, 1)
    ns.ShowOnHover(window, { handle, grip })
    local function GetBarOpacity() return store.barOpacity end
    return { frame = window, SetSize = SetSize, ShowRows = ns.CreateTable(window, 0, GetBarOpacity, function(getTarget)
        return CreateTargetArea(window, getTarget, key)
    end) }
end

-- Called by Core.lua once the saved data is available.
function ns.StartMini()
    LoadSettings()
    local grip, hoverParts, title
    frame, grip = CreateWindow("ForeverPvPCompanionMini", settings, function(...) ns.SetMiniSize(...) end)
    SetTitle, hoverParts, title = ns.CreateTitleBar(frame, {
        { symbol = "Close", onClick = ns.ToggleMini,
            tooltip = L["Close"],
            note = L["Right-click the minimap button to open it again."] },
        { symbol = "Gear", onClick = function() OpenMenu() end, tooltip = L["Settings"] },
    }, true)
    hoverParts[#hoverParts + 1] = grip
    CreateRangeButton(title)
    ns.ui.regions["mini.window"], ns.ui.regions["mini.range"] = frame, rangeButton
    ShowRows = ns.CreateTable(frame, ns.TITLE_BAR_HEIGHT, GetOpacity, function(getTarget)
        return CreateTargetArea(frame, getTarget)
    end, function(getKey)
        local handle = ns.CreateHandle(frame, L["Click to move this section into its own window."],
            function() SetDetached(getKey(), true) end, function() OpenMenu() end)
        handle.IsLocked = function() return getKey() == nil end
        hoverParts[#hoverParts + 1] = handle
        return handle
    end)
    dockLight = CreateFrame("Frame", nil, frame)
    dockLight:SetAllPoints()
    dockLight:SetShown(false)
    local fill, edge = ns.CreateBox(dockLight, 8, "OVERLAY", 0)
    ns.SetTone(fill, "selected", 0.3)
    ns.SetTone(edge, "selected")

    ns.OnNewSecond(Update)
end

-- Shows a change of the options right away.
ns.UpdateMini = Update

-- Of the background and the bars, 0 to 1: texts always stay readable.
local function PaintWindows()
    for _, Paint in ipairs(painters) do
        Paint()
    end
    Update()
end

function ns.SetMiniOpacity(opacity)
    settings.opacity = opacity
    PaintWindows()
end

-- key: of the section. It only shows while the section has a window of its own.
function ns.SetWindowSize(key, size)
    local store, window = settings.windows[key], windows[key]
    if window then
        window.SetSize(size)
    else
        store.size = size
    end
end

-- The same for the opacity. field: one of ns.WINDOW_OPACITIES.
function ns.SetWindowOpacity(key, field, opacity)
    settings.windows[key][field] = opacity
    PaintWindows()
end

-- left and top: the corner that stays, in pixels of the screen; without them it is the current one.
function ns.SetMiniSize(size, left, top)
    if ns.IsLayoutFrozen() then
        return
    end
    settings.size = ns.LimitSize(size, frame:GetWidth(), frame:GetHeight())
    ns.ScaleWindow(frame, settings, "position", settings.size, left, top)
end

-- Opens or closes the mini view. The choice is kept separately for inside and outside battlegrounds.
function ns.IsMiniShown() return frame:IsShown() end

function ns.ToggleMini()
    if not ns.ready then
        return
    end
    if ns.example then
        ns.example.isMiniClosed = not ns.example.isMiniClosed
    else
        local key = ns.char.pending and "openInside" or "openOutside"
        settings[key] = not settings[key]
    end
    Update()
end

ns.commands.mini = ns.ToggleMini
