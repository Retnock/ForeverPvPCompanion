-- Controls of the options. Each creator returns a function that shows the current value.
-- right: right edge, y: middle, both measured from the top left corner of the parent; y is positive downwards.
-- get() returns the value, set(value) changes it; the options show the new value themselves.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local CHECK_SIZE = 15
local DROPDOWN_HEIGHT, ENTRY_HEIGHT = 22, 20
local SLIDER_WIDTH, SLIDER_STEP = 140, 0.05
local KEY_WIDTH = 110

-- A dark box with a thin line. The surface of a button lights up while the mouse is over it.
local function CreateSurface(button, isButton)
    if isButton then
        ns.AddHover(button, 3)
    end
    local fill, edge = ns.CreateBox(button, 3, "BACKGROUND", 0)
    ns.SetTone(fill, "well", 0.35)
    ns.SetTone(edge, "raise", 0.22)
    return fill, edge
end
ui.CreateSurface = CreateSurface

function ui.CreateCheck(parent, right, y, get, set)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(CHECK_SIZE, CHECK_SIZE)
    button:SetPoint("RIGHT", parent, "TOPLEFT", right, -y)
    button:SetHitRectInsets(-6, -6, -4, -4)
    CreateSurface(button, true)
    local mark = button:CreateTexture(nil, "ARTWORK")
    mark:SetTexture(MEDIA .. "Check")
    mark:SetSize(CHECK_SIZE - 2, CHECK_SIZE - 2)
    mark:SetPoint("CENTER")
    button:SetScript("OnClick", function() set(not get()) end)
    return function()
        local color = ns.style.ornament
        mark:SetShown(get() and true or false)
        mark:SetVertexColor(color[1], color[2], color[3], 1)
    end
end

-- x: left edge. isPrimary: filled, for the most important button. button.SetLabel(label) changes the text,
-- button.SetActive(isActive) makes it grey and useless.
function ui.CreateTextButton(parent, x, y, label, onClick, isPrimary)
    local button = CreateFrame("Button", nil, parent)
    local fill = CreateSurface(button, true)
    if isPrimary then
        ns.SetTone(fill, "selected")
    end
    local text = ns.CreateFontString(button, "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    ns.SetBrightness(text, 1, isPrimary)
    function button.SetLabel(newLabel)
        text:SetText(newLabel)
        button:SetSize(text:GetStringWidth() + 24, DROPDOWN_HEIGHT)
    end
    function button.SetActive(isActive)
        button:SetAlpha(isActive and 1 or 0.4)
        button:EnableMouse(isActive)
    end
    button.SetLabel(label)
    button:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    button:SetScript("OnClick", onClick)
    return button
end

-- "Set as goal" or "Remove goal". Returns a function that takes the goal the button is about; nil hides it.
function ui.CreateGoalButton(parent, x, y)
    local goal
    local add = ui.CreateTextButton(parent, x, y, L["Set as goal"], function() ns.AddGoal(goal) end, true)
    local remove = ui.CreateTextButton(parent, x, y, L["Remove goal"], function()
        ns.RemoveGoal(ns.GetGoalKey(goal))
    end)
    return function(shown)
        goal = shown
        local isSet = goal ~= nil and ns.HasGoal(ns.GetGoalKey(goal))
        add:SetShown(goal ~= nil and not isSet)
        remove:SetShown(isSet)
    end
end

-- A field for a whole number. get() returns it, set(number) is called with every change; number is 0 if it is empty.
function ui.CreateNumberBox(parent, x, y, width, get, set)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, DROPDOWN_HEIGHT + 4)
    box:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    CreateSurface(box)
    box:SetFontObject(GameFontHighlight)
    ns.RegisterText(box)
    box:SetTextInsets(10, 10, 0, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(5)
    box:SetScript("OnTextChanged", function(_, isUserInput)
        if isUserInput then
            set(tonumber(box:GetText()) or 0)
        end
    end)
    box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
    box:SetScript("OnEscapePressed", function() box:ClearFocus() end)
    box:SetScript("OnHide", function() box:ClearFocus() end)
    return function()
        if not box:HasFocus() then
            box:SetText(tostring(get()))
        end
    end
end

-- The open list of a dropdown. There is one per page, above everything else; a click beside it closes it.
local function CreateList(page)
    local catcher = CreateFrame("Button", nil, page)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetAllPoints(UIParent)
    catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    catcher:Hide()
    catcher:SetScript("OnClick", function() catcher:Hide() end)
    page:HookScript("OnHide", function() catcher:Hide() end)
    local list = CreateFrame("Frame", nil, catcher)
    local fill, edge = ns.CreateBox(list, 5, "BACKGROUND", 0)
    ns.Paint(function(style)
        fill:SetVertexColor(style.background[1], style.background[2], style.background[3], 1)
        ns.SetTone(edge, "selected")
    end)
    local entries = {}
    local function GetEntry(index)
        if not entries[index] then
            local entry = CreateFrame("Button", nil, list)
            ns.AddHover(entry, 3)
            entry:SetPoint("TOPLEFT", 3, -3 - (index - 1) * ENTRY_HEIGHT)
            local selection = entry:CreateTexture(nil, "BORDER")
            selection:SetAllPoints()
            local text = ns.CreateFontString(entry, "GameFontHighlightSmall")
            text:SetPoint("LEFT", 8, 0)
            entries[index] = {
                button = entry,
                Show = function(label, isCurrent)
                    text:SetText(label)
                    ns.SetTone(selection, "selected", isCurrent and 0.6 or 0, true)
                end,
            }
        end
        return entries[index]
    end
    return function(button, choices, current, set)
        local width = button:GetWidth()
        for index, choice in ipairs(choices) do
            local entry = GetEntry(index)
            entry.button:SetSize(width - 6, ENTRY_HEIGHT)
            entry.Show(choice.label, choice.key == current)
            entry.button:SetScript("OnClick", function()
                catcher:Hide()
                set(choice.key)
            end)
        end
        for index, entry in ipairs(entries) do
            entry.button:SetShown(choices[index] ~= nil)
        end
        list:SetSize(width, #choices * ENTRY_HEIGHT + 6)
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -3)
        catcher:Show()
    end
end

local lists = {} -- by page

-- page: the frame above which the list opens. getChoices() returns { { key, label }, ... }.
function ui.CreateDropdown(page, parent, right, y, width, getChoices, get, set)
    lists[page] = lists[page] or CreateList(page)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, DROPDOWN_HEIGHT)
    button:SetPoint("RIGHT", parent, "TOPLEFT", right, -y)
    CreateSurface(button, true)
    local text = ns.CreateFontString(button, "GameFontHighlightSmall")
    text:SetPoint("LEFT", 8, 0)
    local arrow = button:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(MEDIA .. "Arrow")
    arrow:SetSize(8, 8)
    arrow:SetPoint("RIGHT", -8, 0)
    button:SetScript("OnClick", function() lists[page](button, getChoices(), get(), set) end)
    return function()
        for _, choice in ipairs(getChoices()) do
            if choice.key == get() then
                text:SetText(choice.label)
            end
        end
        local color = ns.style.ornament
        arrow:SetVertexColor(color[1], color[2], color[3], 1)
    end
end

-- A slider. limits: { lowest, highest, default, step, Format, width }; without Format the values are shares such as
-- 0.5, shown in percent. A right-click sets the default. isLate: the value only changes when the mouse button is
-- released, for the size of the window the slider itself is in.
function ui.CreateSlider(parent, right, y, limits, get, set, isLate)
    local width = limits.width or SLIDER_WIDTH
    local lowest, highest, step = limits.lowest, limits.highest, limits.step or SLIDER_STEP
    local Format = limits.Format or function(value) return ("%d %%"):format(value * 100 + 0.5) end
    local function FormatLimit(value) return limits.Format and Format(value) or tostring(value * 100) end
    local percent = ui.CreateText(parent, "GameFontHighlightSmall", "RIGHT", right, y)
    local span = highest - lowest
    ui.CreateCaption(parent, "GameFontHighlightSmall", "RIGHT", right - 42, y, "muted", FormatLimit(highest))
    local left = right - 42 - 36 - width
    ui.CreateCaption(parent, "GameFontHighlightSmall", "RIGHT", left - 8, y, "muted", FormatLimit(lowest))
    local slider = CreateFrame("Button", nil, parent)
    slider:SetSize(width, 16)
    slider:SetPoint("LEFT", parent, "TOPLEFT", left, -y)
    local track = CreateFrame("Frame", nil, slider)
    track:SetSize(width, 5)
    track:SetPoint("CENTER")
    CreateSurface(track)
    local thumb = CreateFrame("Frame", nil, slider)
    thumb:SetSize(8, 14)
    local thumbFill, thumbEdge = ns.CreateBox(thumb, 3, "ARTWORK", 0)
    ns.SetTone(thumbEdge, "raise", 0.5)

    local function Show(size)
        local color = ns.style.chartLine
        thumbFill:SetVertexColor(color[1], color[2], color[3], 1)
        thumb:ClearAllPoints()
        thumb:SetPoint("CENTER", slider, "LEFT", (size - lowest) / span * width, 0)
        percent:SetText(Format(size))
    end
    local dragged
    local function Stop()
        slider:SetScript("OnUpdate", nil)
        if dragged and isLate then
            set(dragged)
        end
        dragged = nil
        Show(get())
    end
    slider:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "RightButton" then
            set(limits.default)
            Show(get())
            return
        end
        slider:SetScript("OnUpdate", function()
            local x = GetCursorPosition() / slider:GetEffectiveScale() - slider:GetLeft()
            local size = lowest + math.max(0, math.min(1, x / width)) * span
            size = math.floor(size / step + 0.5) * step
            if size ~= dragged then
                dragged = size
                if not isLate then
                    set(size)
                end
                Show(size)
            end
        end)
    end)
    slider:SetScript("OnMouseUp", Stop)
    slider:SetScript("OnHide", Stop)
    return function()
        if not dragged then
            Show(get())
        end
    end
end

-- A button that waits for a key after a click. set(nil) removes the key.
function ui.CreateKeyButton(parent, right, y, get, set)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(KEY_WIDTH, DROPDOWN_HEIGHT)
    button:SetPoint("RIGHT", parent, "TOPLEFT", right, -y)
    CreateSurface(button, true)
    local text = ns.CreateFontString(button, "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    local isListening = false
    local function Show()
        text:SetText(isListening and ns.COLORS.heading:format(L["press a key"]) or get()
            or ns.COLORS.muted:format(L["not set"]))
    end
    local Listen
    function Listen(isOn)
        isListening = isOn
        button:EnableKeyboard(isOn)
        button:SetScript("OnKeyDown", isOn and function(_, input)
            if input == "ESCAPE" then
                Listen(false)
                return
            end
            -- The same steps as in the key bindings of the game (Blizzard_Keybindings.lua).
            local key = GetConvertedKeyOrButton(input)
            if not IsKeyPressIgnoredForBinding(key) then -- Shift, Ctrl and Alt alone
                Listen(false)
                set(CreateKeyChordStringUsingMetaKeyState(key))
            end
        end or nil)
        Show()
    end
    button:EnableKeyboard(false)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            Listen(false)
            set(nil)
        else
            Listen(not isListening)
        end
    end)
    button:SetScript("OnHide", function()
        if isListening then
            Listen(false)
        end
    end)
    ui.SetTooltip(button, function()
        ui.SetTooltipTitle(L["Hotkey"])
        GameTooltip:AddLine(L["Click, then press a key, also with Shift, Ctrl or Alt."], 1, 1, 1)
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Escape cancels, a right-click removes the key."]))
    end)
    return Show
end
