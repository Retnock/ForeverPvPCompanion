-- Searching: how well a text fits what was typed, and the search field with its suggestions.
-- Used by the pages "Quests & Legacy", "Duels" and "Open world".
local _, ns = ...

local ui = ns.ui

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local FIELD_HEIGHT, ROW_HEIGHT, ROW_COUNT = 22, 20, 10
local LIST_WIDTH = 230 -- at least; a field may be wider

-- 1: the text begins with it, 2: one of its words does, 3: it is inside a word, nil: not at all. The second value is
-- the position of the best one.
function ns.FindMatch(text, query)
    text, query = ns.ToLower(text), ns.ToLower(query)
    local first = text:find(query, 1, true)
    local position = first
    while position do
        if position == 1 or not text:sub(position - 1, position - 1):find("[%w'\128-\255]") then
            return position == 1 and 1 or 2, position
        end
        position = text:find(query, position + 1, true)
    end
    return first and 3, first
end

-- The text in a color of ns.COLORS (or "%s" for white), with what was typed in gold.
function ns.MarkMatch(text, query, shade)
    local match, position = nil, nil
    if query ~= "" then
        match, position = ns.FindMatch(text, query)
    end
    if not match then
        return shade:format(text)
    end
    local function Paint(part) return part ~= "" and shade:format(part) or "" end
    return Paint(text:sub(1, position - 1)) .. ns.COLORS.label:format(text:sub(position, position + #query - 1))
        .. Paint(text:sub(position + #query))
end

-- terms: { label, ... }. Returns those that fit, the best ones first; equal ones stay in their order. Counting takes
-- time, so term.GetCount() is only asked for those that fit; those with 0 are left out.
function ns.GetSuggestions(terms, query)
    local found = {}
    for index, term in ipairs(terms) do
        local match = ns.FindMatch(term.label, query)
        if match and term.GetCount then
            term.count = term.GetCount()
        end
        if match and term.count ~= 0 then
            found[#found + 1] = { term = term, rank = match * 10000 + index }
        end
    end
    table.sort(found, function(a, b) return a.rank < b.rank end)
    for index, item in ipairs(found) do
        found[index] = item.term
    end
    return found
end

-- The list below the field. Returns Show(suggestions, query), Hide(), Move(step) and GetLit().
local function CreateSuggestions(box, width, choose)
    local list = CreateFrame("Frame", nil, box)
    list:SetFrameStrata("FULLSCREEN")
    list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -3)
    list:EnableMouse(true)
    list:Hide()
    width = math.max(width, LIST_WIDTH)
    local fill, edge = ns.CreateBox(list, 5, "BACKGROUND", 0)
    ns.Paint(function(style)
        fill:SetVertexColor(style.background[1], style.background[2], style.background[3], 1)
        ns.SetTone(edge, "selected")
    end)
    local suggestions, query, offset, lit = {}, "", 0, 0
    local rows, ShowScrollBar = {}, nil

    local function Update()
        offset = math.max(0, math.min(offset, #suggestions - ROW_COUNT))
        for index, row in ipairs(rows) do
            local suggestion = suggestions[index + offset]
            row.button:SetShown(suggestion ~= nil)
            if suggestion then
                ns.SetTone(row.selection, "selected", index + offset == lit and 0.6 or 0, true)
                row.label:SetText(ns.MarkMatch(suggestion.label, query, suggestion.shade or "%s"))
                row.kind:SetText(suggestion.kind and ns.COLORS.muted:format(suggestion.kind) or "")
                row.count:SetText(suggestion.isDone and ui.GetCheck()
                    or suggestion.count and tostring(suggestion.count) or "")
                -- A long name ends before what stands on the right.
                local hasMore = suggestion.kind or suggestion.count or suggestion.isDone
                row.label:SetWidth(width - (hasMore and 54 or 26) - row.kind:GetStringWidth())
            end
        end
        ShowScrollBar()
    end
    for index = 1, ROW_COUNT do
        local button = CreateFrame("Button", nil, list)
        button:SetSize(width - 14, ROW_HEIGHT)
        button:SetPoint("TOPLEFT", 3, -3 - (index - 1) * ROW_HEIGHT)
        ns.AddHover(button, 3)
        local selection = button:CreateTexture(nil, "BORDER")
        selection:SetAllPoints()
        local label = ui.CreateText(button, "GameFontHighlightSmall", "LEFT", 7, ROW_HEIGHT / 2)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        rows[index] = {
            button = button, selection = selection, label = label,
            kind = ui.CreateText(button, "GameFontHighlightSmall", "RIGHT", width - 40, ROW_HEIGHT / 2),
            count = ui.CreateText(button, "GameFontHighlightSmall", "RIGHT", width - 18, ROW_HEIGHT / 2),
        }
        button:SetScript("OnClick", function() choose(suggestions[index + offset]) end)
    end
    local function Scroll(wanted)
        offset = wanted
        Update()
    end
    ShowScrollBar = ui.CreateScrollBar(list, width - 12, 3, ROW_COUNT * ROW_HEIGHT, ROW_COUNT,
        function() return #suggestions end, function() return offset end, Scroll)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) Scroll(offset - 3 * delta) end)

    return {
        frame = list,
        Show = function(newSuggestions, newQuery)
            suggestions, query, offset, lit = newSuggestions, newQuery, 0, 0
            list:SetShown(#suggestions > 0)
            list:SetSize(width, math.min(#suggestions, ROW_COUNT) * ROW_HEIGHT + 6)
            Update()
        end,
        Move = function(step)
            if #suggestions > 0 then
                lit = (math.max(lit, step > 0 and 0 or 1) + step - 1) % #suggestions + 1
                if lit <= offset or lit > offset + ROW_COUNT then
                    offset = step > 0 and lit - ROW_COUNT or lit - 1
                end
                Update()
            end
        end,
        GetLit = function() return list:IsShown() and suggestions[lit] or nil end,
    }
end

-- A field to search in a page, with a cross that empties it. right: its right edge, y: middle. set(text) is called with
-- every change by the player. getTerms() returns what can be suggested as { label, kind, count or GetCount, isDone,
-- shade }; those that fit equally well stay in its order. choose(term) is called with a click on one, or with Enter
-- after the arrow keys. Returns a function that shows the current text, and the field.
function ui.CreateSearchBox(parent, right, y, width, hint, get, set, getTerms, choose)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, FIELD_HEIGHT)
    box:SetPoint("RIGHT", parent, "TOPLEFT", right, -y)
    ui.CreateSurface(box)
    box:SetFontObject(GameFontHighlightSmall)
    ns.RegisterText(box)
    box:SetTextInsets(24, 20, 0, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    box:SetAltArrowKeyMode(false) -- so that the arrow keys arrive here
    local glass = box:CreateTexture(nil, "ARTWORK")
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 6, -1)
    local note = ns.CreateFontString(box, "GameFontHighlightSmall")
    note:SetPoint("LEFT", 24, 0)
    local clear = CreateFrame("Button", nil, box)
    clear:SetSize(16, 16)
    clear:SetPoint("RIGHT", -3, 0)
    ns.AddHover(clear, 3)
    local cross = clear:CreateTexture(nil, "ARTWORK")
    cross:SetTexture(MEDIA .. "Close")
    cross:SetSize(9, 9)
    cross:SetPoint("CENTER")
    ns.Paint(function(style)
        local color = style.ornament
        glass:SetVertexColor(color[1], color[2], color[3], 1)
        cross:SetVertexColor(color[1], color[2], color[3], 1)
        note:SetText(ns.COLORS.muted:format(hint))
    end)

    local list
    local function Leave()
        box:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        list.frame:Hide()
        box:ClearFocus()
    end
    local function Choose(term)
        Leave()
        choose(term)
    end
    list = CreateSuggestions(box, width, Choose)
    local function Suggest()
        local text = box:GetText()
        local found = text ~= "" and ns.GetSuggestions(getTerms(), text) or {}
        if #found == 1 and found[1].label == text then
            found = {}
        end
        list.Show(found, text)
    end
    local function ShowState()
        local isEmpty = box:GetText() == ""
        note:SetShown(isEmpty)
        clear:SetShown(not isEmpty)
    end
    box:SetScript("OnTextChanged", function(_, isUserInput)
        ShowState()
        if isUserInput then
            set(box:GetText())
            Suggest()
        end
    end)
    clear:SetScript("OnClick", function()
        Leave()
        set("")
    end)
    box:SetScript("OnEnterPressed", function()
        local lit = list.GetLit()
        if lit then
            Choose(lit)
        else
            Leave()
        end
    end)
    box:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" or key == "DOWN" then
            list.Move(key == "DOWN" and 1 or -1)
        end
    end)
    box:SetScript("OnEscapePressed", Leave)
    box:SetScript("OnHide", Leave)
    -- A click anywhere else ends typing, so that the keys move the character again.
    box:SetScript("OnEditFocusGained", function()
        box:RegisterEvent("GLOBAL_MOUSE_DOWN")
        Suggest()
    end)
    -- The game may take the focus away before the click arrives here. A click on a suggestion still has to reach it.
    box:SetScript("OnEditFocusLost", function()
        if not (list.frame:IsShown() and list.frame:IsMouseOver()) then
            Leave()
        end
    end)
    box:SetScript("OnEvent", function()
        if not box:IsMouseOver() and not (list.frame:IsShown() and list.frame:IsMouseOver()) then
            Leave()
        end
    end)
    return function()
        if box:GetText() ~= get() then
            box:SetText(get())
        end
        ShowState()
    end, box
end
