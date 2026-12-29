-- "Objectives" and "Callouts" in the section "BG Companion" of the mini view:
-- tiles for bases, towers, graveyards and flags, and buttons
-- that write a call for the chosen one into the chat.
--   Objectives  a line with the forecast or the score, below it the tiles. A click on a tile chooses it, a right-click
--               posts its state or timer, a click on the line posts the line.
--   Callouts    the name of the chosen one, below it the calls. It is the place where the player stands, until another
--               one is chosen; a click on the name goes on to the next one.
-- Nothing is ever sent by itself.
--
-- During a match the game drops chat that comes from an addon, even after a click. Only a macro of the game on a
-- protected button gets through (https://github.com/kemicofa/highground/pull/412, build 71542). So an invisible
-- protected button lies over everything that can be clicked here, see "Clicks". During a fight the game
-- lets nobody move, hide or rewrite such a button, only its own small scripts may do so. That is why during a fight
--   the layout of the mini view stands still (ns.IsLayoutFrozen), and the place of the player changes nothing
--   the calls name no carrier, and reports are not sent: both would be as old as the fight
local _, ns = ...
local L, C = ns.L, ns.C -- C: for the chat

-- Calls go to the team, those of an example to the player only.
local function GetChannel() return ns.example and "/w " .. ns.GetOwnName("-") .. " " or "/i " end

local MIN_WIDTH = 216
local LINE_HEIGHT = 15
local TILE_HEIGHT, TILE_GAP = 29, 4
local BUTTON_HEIGHT, BUTTON_GAP = 15, 3
local KEY_SPACE = 1 -- buttons that show their hotkey are higher
local LIGHT_OPACITY = 0.2 -- as everywhere in the mini view

local OTHER = ns.OTHER_SIDE
local ENEMY, OWN, FLAG = "enemy", "own", "flag" -- besides the keys of points: what can be chosen, too

local chosen -- key of a point, or one of the above
local here -- key of the point where the player stands

-- Words ---------------------------------------------------------------------------------------

local function GetClassName(class) return class and (ns.GetClassName(class) or class) or nil end

-- "Grom Hellscream (Warrior)", or nil if there is no name.
local function GetCarrierName(carrier)
    local class = GetClassName(carrier.class)
    return carrier.name and (class and ("%s (%s)"):format(carrier.name, class) or carrier.name) or nil
end

local function FindPoint(state, key)
    for _, point in ipairs(state.points) do
        if point.key == key then
            return point
        end
    end
end

-- The one flag of Darkspear Islands: its carrier and the side of the carrier.
local function GetFlagCarrier(state)
    for side in pairs(OTHER) do
        if state.carriers[side] then
            return state.carriers[side], side
        end
    end
end

-- What the calls for a key are about: title for the section, subject for the chat. FC and EFC: the own and the enemy
-- flag carrier. isLasting: true for a text that has to be right for a whole fight.
local function DescribeTarget(state, key, isLasting)
    local point = FindPoint(state, key)
    if point then
        return L[point.name], C[point.name]
    end
    local side, carrier
    if key == FLAG then
        carrier, side = GetFlagCarrier(state)
        if not carrier or carrier.isDropped then
            return L["Flag"], C["Flag"]
        end
    else
        side = key == ENEMY and OTHER[state.side] or state.side
        carrier = state.carriers[side] or {}
    end
    local label = side == state.side and "FC" or "EFC"
    if isLasting then
        return label, key == FLAG and C["Flag carrier"] or label -- the one flag may change sides
    end
    local name = GetCarrierName(carrier)
    return label, label .. (name and " " .. name or "") .. (carrier.near and C[", near "] .. C[carrier.near] or "")
end

-- All texts are short, begin with a capital letter after a colon and end with "!", which CreateMacro adds:
-- "Stables: Help!", "EFC Grom Hellscream: Tunnel!", "OMW: Stables!".
local function About(text) return function(subject) return subject .. ": " .. C[text] end end
local function Incoming(count) return About(count .. L[" inc"]) end
local At = About

-- A call: its text on the button, a function for the text in the chat, the key of its hotkey, see Hotkeys.lua. The
-- numbers and the places of Warsong Gulch share six hotkeys by their position.
local CALLS = {
    safe = { "Safe", About("Safe"), "safe" },
    help = { "Help", About("Help"), "help" },
    omw = { "OMW", function(subject) return "OMW: " .. subject end, "omw" },
    attack = { "Attack", function(subject) return C["Attack "] .. subject end, "attack" },
    defend = { "Defend", function(subject) return C["Defend "] .. subject end, "defend" },
    leaving = { "Leaving", function(subject) return C["Leaving "] .. subject end, "leaving" },
}
local ACTIONS = { CALLS.help, CALLS.omw, CALLS.attack, CALLS.defend }
local POINT_CALLS = {
    { { "1", Incoming("1"), "call1" }, { "2", Incoming("2"), "call2" }, { "3", Incoming("3"), "call3" },
      { "4", Incoming("4"), "call4" }, { "5+", Incoming("5+"), "call5" }, CALLS.safe },
    { CALLS.help, CALLS.omw, CALLS.attack, CALLS.defend, CALLS.leaving },
}
local LARGE_CALLS = { -- 40 against 40
    { { "1-3", Incoming("1-3"), "call1" }, { "4-6", Incoming("4-6"), "call2" }, { "7-9", Incoming("7-9"), "call3" },
      { "10-14", Incoming("10-14"), "call4" }, { "15+", Incoming("15+"), "call5" }, CALLS.safe },
    POINT_CALLS[2],
}
local CARRIER_CALLS = {
    { { "Flag room", At("Flag room"), "call1" }, { "Roof", At("Roof"), "call2" }, { "Tunnel", At("Tunnel"), "call3" },
      isEven = true },
    { { "Ramp", At("Ramp"), "call4" }, { "Graveyard", At("Graveyard"), "call5" }, { "Middle", At("Middle"), "call6" },
      isEven = true },
    ACTIONS,
}
-- For the one flag of Darkspear Islands: the place of its carrier is known. The others stay, but are grey, so that
-- nothing moves when it is chosen during a fight.
local FLAG_CALLS = {}
for _, call in ipairs(ACTIONS) do
    FLAG_CALLS[call] = true
end

local function GetCalls(state)
    return state.key == "wsg" and CARRIER_CALLS or state.key == "av" and LARGE_CALLS or POINT_CALLS
end

-- The text of a call for a key, nil if there is none.
local function GetCallText(state, call, key, isLasting)
    if key ~= FLAG or FLAG_CALLS[call] then
        local _, subject = DescribeTarget(state, key, isLasting)
        return call[2](subject)
    end
end

-- What a right-click on a tile posts: "Blacksmith: Ours in 0:38!", "Tower Point: Falls in 2:14!", "Farm: Horde!".
local function GetPointReport(state, point)
    local text = point.owner and (point.owner == state.side and C["Ours"] or C[point.owner]) or C["Neutral"]
    if point.attacker then
        text = state.key == "av" and point.group ~= "Graveyards" and C["Falls"]
            or point.attacker == state.side and C["Ours"] or C["Lost"]
        text = text .. (point.left and C[" in "] .. ns.FormatClock(point.left) or C[" soon"])
    end
    return C[point.name] .. ": " .. text
end

-- "EFC: Grom Hellscream (Warrior)", or where the flag is.
local function GetCarrierReport(state, side)
    local carrier = state.carriers[side]
    if carrier and not carrier.isDropped then
        return ("%s: %s%s"):format(side == state.side and "FC" or "EFC", GetCarrierName(carrier) or C["Unknown"],
            carrier.near and C[", near "] .. C[carrier.near] or "")
    end
    local flag = state.key == "di" and C["Flag"] or side == state.side and C["Their flag"] or C["Our flag"]
    if carrier then
        return flag .. ": " .. C["Dropped"]
    end
    return flag .. ": " .. (state.backIn and C["Back in ~"] .. ns.FormatClock(state.backIn)
        or state.key == "di" and C["Middle"] or C["At base"])
end

-- Parts ---------------------------------------------------------------------------------------
-- Each part is a frame that a table of the mini view puts into one of its rows, see Table.lua. They stay the same while
-- a section moves into a window of its own, so nothing has to be created twice.

-- Lets the player drag the window of the section by something inside it.
local function ForwardDrag(frame, holder)
    frame:RegisterForDrag("LeftButton")
    for _, script in ipairs({ "OnDragStart", "OnDragStop" }) do
        frame:SetScript(script, function()
            local window = holder:GetParent()
            window:GetScript(script)(window)
            ns.UpdateMini()
        end)
    end
end

local function CreateHolder()
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetShown(false)
    holder:EnableMouse(true) -- no menu of the mini view here: a right-click next to a tile must not open it
    ForwardDrag(holder, holder)
    return holder
end

local function CreateText(frame)
    local text = ns.CreateFontString(frame, "GameFontHighlightSmall")
    text:SetWordWrap(false)
    return text
end

-- Everything that can be clicked, for the protected buttons. Fields of an entry, all optional:
--   key                  of what a left-click chooses
--   isNext               a left-click chooses the next one
--   call                 one of the calls: a left-click sends it for what is chosen
--   report()             returns the text that a click sends; reportButton: 1 for left, 2 for right
local clickables = {}
local function AddClickable(frame, holder)
    frame.holder, frame.info, frame.button = holder, false, false
    clickables[#clickables + 1] = frame
    return frame
end

-- A line with a text on each side. info: see clickables, nil if it cannot be clicked.
local function CreateLine()
    local holder = CreateHolder()
    local line = AddClickable(CreateFrame("Frame", nil, holder), holder)
    line:SetPoint("TOPLEFT", -4, 2)
    line:SetPoint("BOTTOMRIGHT", 4, 0)
    local left, right = CreateText(line), CreateText(line)
    left:SetPoint("LEFT", 4, 0)
    right:SetPoint("RIGHT", -4, 0)
    return function(leftText, rightText, info)
        left:SetText(leftText)
        right:SetText(rightText or "")
        line.info = info or false
        return { holder = holder, height = LINE_HEIGHT, minWidth = MIN_WIDTH, Arrange = function() end }
    end
end

-- Several of the same kind side by side, created as needed. create(holder) returns one.
local function CreatePool(holder, create)
    local buttons = {}
    return function(count)
        for index = #buttons + 1, count do
            buttons[index] = AddClickable(create(holder), holder)
        end
        for index, button in ipairs(buttons) do
            button:SetShown(index <= count)
        end
        return buttons
    end
end

local function CreateTile(holder)
    local tile = CreateFrame("Frame", nil, holder)
    tile.fill, tile.edge = ns.CreateBox(tile, 3, "BORDER", 0)
    tile.attack = ns.CreateBoxPart(tile, "ARTWORK", 0)
    tile.edge:SetDrawLayer("ARTWORK", 1) -- around both colors
    tile.ring = CreateFrame("Frame", nil, tile)
    tile.ring:SetPoint("TOPLEFT", -2, 2)
    tile.ring:SetPoint("BOTTOMRIGHT", 2, -2)
    local inside, line = ns.CreateBox(tile.ring, 5, "OVERLAY", 1)
    inside:SetShown(false)
    ns.Paint(function(style) line:SetVertexColor(style.chartLine[1], style.chartLine[2], style.chartLine[3], 1) end)
    tile.text, tile.note = CreateText(tile), CreateText(tile)
    ns.SetBrightness(tile.text, 1, true) -- the colors of the sides are the same in every style
    ns.SetBrightness(tile.note, 1, true)
    tile.caption = ns.CreateFontString(tile, "GameFontHighlightSmall")
    tile.caption:SetPoint("BOTTOMLEFT", tile, "TOPLEFT", 0, 3)
    return tile
end

-- Of the tiles and buttons: that of the mini view, or their own while they are in a window of their own.
local function GetOpacity()
    local window = ns.db.mini.windows.companion
    return window.isDetached and window.barOpacity or ns.db.mini.opacity
end

local function PaintTile(tile, info, width)
    local opacity = GetOpacity()
    local color = ns.SIDE_COLORS[info.owner or "none"]
    tile.info = info
    tile:SetSize(width, TILE_HEIGHT)
    tile.fill:SetVertexColor(color[1], color[2], color[3], opacity)
    ns.SetTone(tile.edge, "raise", 0.12 * opacity)
    tile.attack:SetShown(info.attacker ~= nil)
    if info.attacker then
        local attacker = ns.SIDE_COLORS[info.attacker] -- the same as on a base that is held
        tile.attack:SetWidth(math.max(4, width * (info.share or 0)))
        tile.attack:SetVertexColor(attacker[1], attacker[2], attacker[3], opacity)
    end
    tile.ring:SetShown(info.key == chosen)
    tile.caption:SetText(info.caption and ns.COLORS.label:format(info.caption) or "")
    tile.text:SetText(info.text)
    if info.secretClass then -- the game lets addons show it, but not read it
        tile.note:SetFormattedText(info.near and L["%s, near %s"] or "%s", info.secretClass, L[info.near])
    else
        tile.note:SetText(info.note or "")
    end
    tile.text:SetWidth(width - 4)
    tile.note:SetWidth(width - 4)
    tile.text:ClearAllPoints()
    tile.text:SetPoint("CENTER", 0, (info.note or info.secretClass) and 6 or 0)
    tile.note:SetPoint("CENTER", 0, -6)
end

-- list: { key, text, note, secretClass, near, caption, owner, attacker, share, report }
local function CreateTiles()
    local holder = CreateHolder()
    local Get = CreatePool(holder, CreateTile)
    return function(list)
        local top = 1 + (list[1].caption and 13 or 0)
        return { holder = holder, height = top + TILE_HEIGHT + 5, minWidth = MIN_WIDTH, Arrange = function(width)
            local tiles = Get(#list)
            local size = (width - TILE_GAP * (#list - 1)) / #list
            for index, info in ipairs(list) do
                PaintTile(tiles[index], info, size)
                tiles[index]:ClearAllPoints()
                tiles[index]:SetPoint("TOPLEFT", (index - 1) * (size + TILE_GAP), -top)
            end
        end }
    end
end

local function CreateCallButton(holder)
    local button = CreateFrame("Frame", nil, holder)
    local fill, edge = ns.CreateBox(button, 3, "BORDER", 0)
    button.Paint = function()
        local color, below, opacity = ns.style.callButton or ns.style.windowEdge, ns.style.window, GetOpacity()
        local function Mix(index) return 0.6 * color[index] + 0.4 * below[index] end -- also without a background
        fill:SetVertexColor(Mix(1), Mix(2), Mix(3), opacity)
        ns.SetTone(edge, "raise", 0.15 * opacity)
    end
    button.text = CreateText(button)
    button.key = CreateText(button)
    button.key:SetPoint("TOPRIGHT", -2, -1)
    local file, size = GameFontHighlightSmall:GetFont()
    button.key:SetFont(file, size * 0.65, "")
    return button
end

-- The hotkeys as short texts by their key, and isShown. Empty unless the option is on; nothing changes during a fight,
-- as the layout stands still.
local keyTexts = {}
local function UpdateKeyTexts()
    if ns.IsLayoutFrozen() then
        return
    end
    keyTexts = { isShown = ns.db.mini.showsHotkeys or nil }
    for _, hotkey in ipairs(keyTexts.isShown and ns.HOTKEYS or {}) do
        local key = hotkey.isCall and ns.db.hotkeys[hotkey.key]
        keyTexts[hotkey.key] = key and ns.GetShortKey(key) or nil
    end
end

-- The buttons share the width by the length of their texts, or evenly (calls.isEven). A hotkey stands in the corner at
-- the top right, half of it above the text.
local function CreateCallRow()
    local holder = CreateHolder()
    local Get = CreatePool(holder, CreateCallButton)
    return function(calls, state)
        local buttons = Get(#calls)
        local needed, total, widest = {}, 0, 0 -- widths
        for index, call in ipairs(calls) do
            local button = buttons[index]
            button.info = { call = call }
            button.text:SetText(GetCallText(state, call, chosen) and L[call[1]] or ns.COLORS.muted:format(L[call[1]]))
            button.key:SetText(ns.COLORS.faint:format(keyTexts[call[3]] or ""))
            local keyWidth = keyTexts[call[3]] and button.key:GetStringWidth() or 0
            button.text:ClearAllPoints()
            button.text:SetPoint("CENTER", -keyWidth / 4, keyTexts.isShown and -1 or 0)
            needed[index] = button.text:GetStringWidth() + keyWidth / 2 + 6
            total, widest = total + needed[index], math.max(widest, needed[index])
        end
        if calls.isEven then
            total = widest * #calls
        end
        local gaps = BUTTON_GAP * (#calls - 1)
        local height = BUTTON_HEIGHT + (keyTexts.isShown and KEY_SPACE or 0)
        return { holder = holder, height = height + BUTTON_GAP, minWidth = math.max(MIN_WIDTH, total + gaps),
            Arrange = function(width)
                local free, x = (width - gaps - total) / #calls, 0
                for index = 1, #calls do
                    local size = (calls.isEven and widest or needed[index]) + free
                    buttons[index].Paint()
                    buttons[index]:SetSize(size, height)
                    buttons[index]:ClearAllPoints()
                    buttons[index]:SetPoint("TOPLEFT", x, 0)
                    x = x + size + BUTTON_GAP
                end
            end }
    end
end

-- Clicks --------------------------------------------------------------------------------------

local header -- of the small scripts that work during a fight
local active = 0 -- how many protected buttons are shown

-- During a fight nothing below the protected buttons may move.
function ns.IsLayoutFrozen() return active > 0 and InCombatLockdown() or false end

-- Runs inside the game: each call button has the text for each key as an attribute.
local CHOOSE = [[
    local key = ...
    self:SetAttribute("chosen", key)
    for index = 1, self:GetAttribute("calls") do
        local call = self:GetFrameRef("call" .. index)
        call:SetAttribute("*macrotext1", call:GetAttribute("macro-" .. key) or "")
    end
]]
local ON_CLICK = [[
    if button == "LeftButton" then
        local key = self:GetAttribute("key")
        if self:GetAttribute("isnext") then
            key = owner:GetAttribute("next-" .. (owner:GetAttribute("chosen") or ""))
        end
        if key then
            owner:RunAttribute("choose", key)
        end
    end
]]

local function CreateMacro(text) return text and GetChannel() .. text .. "!" or "" end

local function SetReport(button, info, isLasting)
    if info.report then
        button:SetAttribute("*macrotext" .. info.reportButton, isLasting and "" or CreateMacro(info.report()))
    end
end

-- The "*" in the attributes: the same with Shift, Ctrl or Alt, which may be part of a hotkey.
local created = 0
local function CreateButton(frame)
    created = created + 1
    local name = "ForeverPvPCompanionCall" .. created -- hotkeys need one
    local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    button.name = name
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetAttribute("useOnKeyDown", false)
    local light = ns.AddHover(button, 3)
    button.isLit = true
    button.PaintLight = function()
        local color = ns.style.selected
        light:SetVertexColor(color[1], color[2], color[3], button.isLit and LIGHT_OPACITY or 0)
    end
    ns.Paint(button.PaintLight)
    SecureHandlerWrapScript(button, "OnClick", header, ON_CLICK)
    button:SetScript("PreClick", function()
        if frame.info and not InCombatLockdown() then
            SetReport(button, frame.info) -- with the time of right now
        end
    end)
    button:SetScript("PostClick", function(_, mouseButton)
        local info = frame.info or {}
        if mouseButton == "LeftButton" and (info.key or info.isNext) then
            chosen = header:GetAttribute("chosen")
            ns.UpdateMini()
        end
    end)
    ForwardDrag(button, frame.holder)
    return button
end

local GetChoices -- further down

local hotkeyButtons = {} -- names of the buttons by the key of their hotkey, only of those that are shown

-- Nil while there is no such button: then the key does what it does in the game.
function ns.GetCallButton(key) return hotkeyButtons[key] end

local function SetHotkeyButtons(buttons)
    local hasChanged = false
    for _, hotkey in ipairs(ns.HOTKEYS) do
        hasChanged = hasChanged or buttons[hotkey.key] ~= hotkeyButtons[hotkey.key]
    end
    hotkeyButtons = buttons
    if hasChanged then
        ns.UpdateHotkeys()
    end
end

-- Lays the protected buttons over what is shown now. isLasting: a fight begins, see the top.
local function UpdateButtons(isLasting)
    if InCombatLockdown() then
        return
    end
    if not header then
        header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        header:SetAttribute("choose", CHOOSE)
    end
    local state = ns.GetBattleState()
    local choices = state and GetChoices(state) or {}
    local calls, hotkeys = 0, {}
    active = 0
    for _, frame in ipairs(clickables) do
        local info = state and frame.info
        local isShown = info and frame:IsVisible() and frame:GetLeft() ~= nil or false
        if isShown and not frame.button then
            frame.button = CreateButton(frame)
        end
        local button = frame.button
        if button then
            button:SetShown(isShown)
        end
        if isShown then
            active = active + 1
            button:SetFrameStrata(frame:GetFrameStrata())
            button:SetFrameLevel(frame:GetFrameLevel() + 5)
            button:SetScale(frame:GetEffectiveScale() / UIParent:GetEffectiveScale())
            button:SetSize(frame:GetWidth(), frame:GetHeight())
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", frame:GetLeft(), frame:GetTop())
            button:SetAttribute("key", info.key)
            button:SetAttribute("isnext", info.isNext)
            button:SetAttribute("*type1", (info.call or info.reportButton == 1) and "macro" or nil)
            button:SetAttribute("*type2", info.reportButton == 2 and "macro" or nil)
            SetReport(button, info, isLasting)
            button.isLit = not (isLasting and info.reportButton == 1) -- a click on a line does nothing then
            button.PaintLight()
            local hotkey = info.isNext and "next" or info.call and info.call[3]
            if hotkey then
                hotkeys[hotkey] = button.name
            end
            if info.call then
                calls = calls + 1
                SecureHandlerSetFrameRef(header, "call" .. calls, button)
                for _, key in ipairs(choices) do
                    button:SetAttribute("macro-" .. key, CreateMacro(GetCallText(state, info.call, key, isLasting)))
                end
                button:SetAttribute("*macrotext1", button:GetAttribute("macro-" .. (chosen or "")) or "")
            end
        end
    end
    header:SetAttribute("calls", calls)
    header:SetAttribute("chosen", chosen)
    for index, key in ipairs(choices) do
        header:SetAttribute("next-" .. key, choices[index % #choices + 1])
    end
    SetHotkeyButtons(hotkeys)
end
ns.UpdateCallButtons = UpdateButtons

-- Called by Core.lua.
function ns.StartCompanion()
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED") -- comes just before the buttons are locked
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event)
        ns.UpdateMini()
        if event == "PLAYER_REGEN_DISABLED" then
            UpdateButtons(true)
        end
    end)
end

local parts = {} -- by name, created with their first use
local function Part(name, create)
    parts[name] = parts[name] or create()
    return parts[name]
end

-- The sections --------------------------------------------------------------------------------

GetChoices = function(state)
    if state.key == "wsg" then
        return { ENEMY, OWN }
    end
    local keys = {}
    for _, point in ipairs(state.points) do
        if not point.isDestroyed then
            keys[#keys + 1] = point.key
        end
    end
    if state.key == "di" then
        keys[#keys + 1] = FLAG
    end
    return keys
end

-- The place and the names of the game have the language of the game.
local function IsPlace(place, point)
    place = ns.ToLower(place)
    return place:find(ns.ToLower(point.name), 1, true) or point.clientName
        and place:find(ns.ToLower(point.clientName), 1, true)
end

-- Follows the player from place to place. That places and points have the same names is assumed.
local function UpdateChoice(state)
    if ns.IsLayoutFrozen() then
        return
    end
    local place = GetSubZoneText()
    local found
    if place and not ns.IsSecret(place) and place ~= "" then
        for _, point in ipairs(state.points) do
            if not point.isDestroyed and IsPlace(place, point) then
                found = point.key
            end
        end
    end
    if found and found ~= here then
        chosen = found
    end
    here = found
    local choices = GetChoices(state)
    for _, key in ipairs(choices) do
        if key == chosen then
            return
        end
    end
    chosen = choices[1]
end

local function CreatePointTile(state, point)
    local note
    if point.attacker then
        note = point.left and ns.FormatClock(point.left) or "?"
    end
    return { key = point.key, text = L[point.short], note = note, owner = point.owner, attacker = point.attacker,
        share = point.share, reportButton = 2, report = function() return GetPointReport(state, point) end }
end

-- side: of the carrier, nil if nobody has the flag. home: what to say then.
local function CreateFlagTile(state, key, caption, side, home)
    local carrier = side and state.carriers[side]
    local tile = { key = key, caption = caption, text = home, reportButton = 2,
        report = function() return GetCarrierReport(state, side or state.side) end }
    if carrier and carrier.isDropped then
        tile.text = L["dropped"]
    elseif carrier then
        tile.owner, tile.text = side, carrier.name or L["carried"]
        tile.secretClass, tile.near = carrier.secretClass, carrier.near
        local notes = { GetClassName(carrier.class) }
        notes[#notes + 1] = carrier.near and L["near "] .. L[carrier.near] or nil
        tile.note = notes[1] and table.concat(notes, ", ") or nil
    elseif state.backIn then
        tile.text = L["back in ~"] .. ns.FormatClock(state.backIn)
    end
    return tile
end

local function Color(side, text)
    local color = ns.SIDE_COLORS[side]
    local r, g, b = ns.Lighten(color, 0.4) -- readable as a text
    return ns.ForWindow(("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)) .. text .. "|r"
end

local function AddForecast(state, add)
    local winner, seconds, hold = ns.GetWinForecast(state)
    if not winner then
        add(Part("line", CreateLine)(ns.COLORS.muted:format(L["No forecast yet"])))
        return
    end
    local clock = (state.isRough and "~" or "") .. ns.FormatClock(seconds)
    local label = ns.COLORS.label
    add(Part("line", CreateLine)(Color(winner, L[winner]) .. L[" wins in "] .. clock,
        hold and label:format(L["We need"]) .. " " .. hold .. " " .. label:format(L["to win"]),
        { reportButton = 1, report = function()
            return C["%s wins in %s%s"]:format(C[winner], clock, hold and C[", we need %d to win"]:format(hold) or "")
        end }))
end

local standing = {} -- towers by key; one that is destroyed during a fight keeps its tile until the fight is over
local function AddTowers(state, add)
    local isFrozen = ns.IsLayoutFrozen()
    local destroyed = { Alliance = 0, Horde = 0 }
    for _, point in ipairs(state.points) do
        if point.isDestroyed then
            destroyed[point.group] = destroyed[point.group] + 1
        end
    end
    for _, group in ipairs({ "Alliance", "Horde", "Graveyards" }) do
        local tiles = {}
        for _, point in ipairs(state.points) do
            if not isFrozen then
                standing[point.key] = not point.isDestroyed
            end
            if point.group == group and standing[point.key] then
                tiles[#tiles + 1] = CreatePointTile(state, point)
            end
        end
        local count = destroyed[group]
        add(Part("line" .. group, CreateLine)(ns.COLORS.label:format(L[count and group .. " towers" or group]),
            count and ns.COLORS.label:format(L["Destroyed"]) .. " " .. count,
            count and { reportButton = 1, report = function()
                return C["Towers destroyed: Alliance %d, Horde %d"]:format(destroyed.Alliance, destroyed.Horde)
            end }))
        if tiles[1] then
            add(Part("tiles" .. group, CreateTiles)(tiles))
        end
    end
end

local function AddFlags(state, add)
    local enemy = OTHER[state.side]
    local score = state.score or { Alliance = 0, Horde = 0 }
    add(Part("line", CreateLine)(ns.COLORS.label:format(L["Flags"]) .. "  " .. Color("Alliance", score.Alliance)
        .. " : "
        .. Color("Horde", score.Horde), nil, { reportButton = 1, report = function()
            local report = { C["Flags %d : %d"]:format(score.Alliance, score.Horde) }
            for _, side in ipairs({ enemy, state.side }) do
                if state.carriers[side] then
                    report[#report + 1] = GetCarrierReport(state, side)
                end
            end
            return table.concat(report, ", ")
        end }))
    add(Part("tiles", CreateTiles)({
        CreateFlagTile(state, ENEMY, L["Our flag"], enemy, L["at its base"]),
        CreateFlagTile(state, OWN, L["Their flag"], state.side, L["at its base"]),
    }))
end

-- Rows for the table of the mini view, see Table.lua; empty outside of battlegrounds.
function ns.GetObjectiveRows()
    local rows = {}
    local state = ns.GetBattleState()
    if not state then
        return rows
    end
    local function add(row) rows[#rows + 1] = row end
    UpdateChoice(state)
    if state.key == "av" then
        AddTowers(state, add)
    elseif state.key == "wsg" then
        AddFlags(state, add)
    else
        AddForecast(state, add)
        local tiles = {}
        for index, point in ipairs(state.points) do
            tiles[index] = CreatePointTile(state, point)
        end
        add(Part("tiles", CreateTiles)(tiles))
        if state.key == "di" then
            local _, side = GetFlagCarrier(state)
            add(Part("tilesFlag", CreateTiles)({ CreateFlagTile(state, FLAG, L["Flag"], side, L["in the middle"]) }))
        end
    end
    return rows
end

function ns.GetCalloutRows()
    local state = ns.GetBattleState()
    if not state then
        return {}
    end
    UpdateChoice(state)
    UpdateKeyTexts()
    local title = DescribeTarget(state, chosen)
    if keyTexts.next then
        title = title .. "  " .. ns.COLORS.faint:format(keyTexts.next)
    end
    local rows = { Part("title", CreateLine)(ns.COLORS.label:format(L["Call"]) .. "  " .. title,
        here and chosen == here and ns.COLORS.muted:format(L["you are here"]) or nil, { isNext = true }) }
    for index, calls in ipairs(GetCalls(state)) do
        rows[#rows + 1] = Part("calls" .. index, CreateCallRow)(calls, state)
    end
    return rows
end
