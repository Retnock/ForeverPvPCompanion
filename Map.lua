-- A map of the battleground in a window of its own: only the field, darkened, with the bases, towers and graveyards of
-- Objectives.lua, the flags, the team and the player. The wheel zooms, dragging moves the enlarged map, a right-click
-- shows all of it again; at its normal size, or by its edge, dragging moves the window. Nothing on it can be clicked.
--
-- The game draws the player and the team itself (UnitPositionFrame): addons cannot read these places, so the map cannot
-- follow the player. The pictures are the maps of the game. Parts of the field, places and files: game tables
-- UiMapAssignment, AreaPOI, UiMapArtTile and WorldMapOverlay of build 1.60.1.71619.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local ART_WIDTH, ART_HEIGHT, TILE = 1002, 668, 256 -- of every map of the game
local EDGE = 4 -- of the window, around the map
local MAX_ZOOM, ZOOM_STEP = 5, 1.25
local UNIT_SECONDS = 0.5 -- colors and members of the team; the game moves the dots by itself
local TEAM_SIZE, PLAYER_SIZE, FLAG_SIZE = 9, 20, 14
local HOVER_SECONDS, MAX_NAMES = 0.1, 10 -- names of the team under the mouse
local LINE_HEIGHT = 11
local CLOCK_WIDTH = 24 -- of any time

-- field: left, top, right, bottom as shares of the map; height: of the window at its normal size.
-- symbol: size of the points; dot and arrow: of the team and the player, if not TEAM_SIZE and PLAYER_SIZE.
-- extra: parts the game only shows on maps that were explored: { file, x, y, width, height, width and height of the
-- file }
local MAPS = {
    ab = { id = 1461, field = { 0.27, 0.04, 0.70, 0.765 }, height = 300, symbol = 18 },
    di = { id = 2524, field = { 0.33, 0.09, 0.74, 0.99 }, height = 290, symbol = 12, dot = 6, arrow = 16 },
    wsg = { id = 1460, field = { 0.30, 0.03, 0.70, 0.99 }, height = 290 },
    av = { id = 1459, field = { 0.33, 0.02, 0.66, 0.96 }, height = 400, symbol = 12, extra = {
        { 8097530, 348, 13, 256, 256, 256, 256 }, { 8097531, 604, 13, 32, 256, 32, 256 },
        { 8097534, 335, 172, 256, 256, 256, 256 }, { 8097535, 591, 172, 64, 256, 64, 256 },
        { 8097536, 335, 428, 256, 64, 256, 64 }, { 8097537, 591, 428, 64, 64, 64, 64 },
        { 8097532, 399, 375, 256, 256, 256, 256 }, { 8097533, 399, 631, 256, 37, 256, 64 },
    } },
}

-- Of the points: x, y as shares of the map, then a shift of 3 pixels at most where a name would be hidden. Overlapping
-- is fine, a wrong place is not; the shift shrinks as the map is enlarged.
local PLACES = {
    stables = { 0.383, 0.279 }, mill = { 0.385, 0.594 }, smith = { 0.482, 0.444 }, mine = { 0.590, 0.282 },
    farm = { 0.587, 0.584 },
    camp = { 0.421, 0.624 }, cove = { 0.415, 0.434 }, tower = { 0.616, 0.452 }, ruins = { 0.612, 0.621 },
    dbNorth = { 0.451, 0.148, 2, -2 }, dbSouth = { 0.439, 0.182, 0, 3 }, icewing = { 0.505, 0.307 },
    stonehearth = { 0.528, 0.441 }, iceblood = { 0.485, 0.583, -2, 2 }, towerPoint = { 0.502, 0.653 },
    fwEast = { 0.493, 0.845, 2, -2 }, fwWest = { 0.483, 0.844, -3, 0 }, aid = { 0.425, 0.158, -2, 2 },
    stormpike = { 0.492, 0.148, 3, 0 }, shYard = { 0.518, 0.361 }, snowfall = { 0.447, 0.456 },
    ibYard = { 0.516, 0.572, 2, -2 }, fwYard = { 0.493, 0.768 }, hut = { 0.493, 0.885, 0, 3 },
}

ns.MAP_OPACITY = 0.9

local settings -- ns.db.map: { opens, locked, sizeLocked, opacity, sizes and positions = by key,
--         choice = { game, isOpen } }
local window, view, canvas, art, team, player, top, exampleText
local painters = {}
local current -- key of the map that is shown
local zoom, left, up = 1, 0, 0 -- left and up: the part of the enlarged map that is cut off
local Update

-- Zoom ----------------------------------------------------------------------------------------

local markers = {} -- by key of the point or side of the carrier

local points = {} -- markers of the points that are shown, in their order

-- Where a name can stand next to its symbol, the best place first: its anchor, the direction from the symbol, and a
-- function that returns the left and upper edge of the text, measured from the middle of the symbol, y downwards.
local SIDES = {
    { "TOP", 0, 1, function(half, width) return -width / 2, half end },
    { "LEFT", 1, 0, function(half, _, height) return half + 1, -height / 2 end },
    { "RIGHT", -1, 0, function(half, width, height) return -half - 1 - width, -height / 2 end },
    { "BOTTOM", 0, -1, function(half, width, height) return -width / 2, -half - height end },
}

local function GetOverlap(a, b)
    return math.max(0, math.min(a[3], b[3]) - math.max(a[1], b[1]))
        * math.max(0, math.min(a[4], b[4]) - math.max(a[2], b[2]))
end

-- Each name takes the first side of its symbol where it covers nothing, or the least. So the names move with the zoom:
-- with more room they stand below again. The most crowded points choose first. Neither the digits of a clock nor
-- scrolling count, so that nothing jumps.
-- list: markers with x and y; half: of a symbol; width, height: of the whole map.
local function PlaceNames(list, field, half, width, height)
    local taken, order = {}, {} -- areas: left, top, right, bottom, marker
    for index, marker in ipairs(list) do
        local inner = half - 1
        taken[index] = { marker.x - inner, marker.y - inner, marker.x + inner, marker.y + inner, marker }
        order[index], marker.index, marker.neighbors = marker, index, 0
        for _, other in ipairs(list) do
            if math.abs(marker.x - other.x) < 30 and math.abs(marker.y - other.y) < 26 then
                marker.neighbors = marker.neighbors + 1
            end
        end
    end
    table.sort(order, function(a, b)
        if a.neighbors ~= b.neighbors then
            return a.neighbors > b.neighbors
        end
        return a.index < b.index
    end)
    for _, marker in ipairs(order) do
        local textWidth, textHeight = marker.name:GetStringWidth(), LINE_HEIGHT
        if marker.hasClock then
            textWidth, textHeight = math.max(textWidth, CLOCK_WIDTH), 2 * LINE_HEIGHT
        end
        local best, lowest, area
        for _, side in ipairs(SIDES) do
            local x, y = side[4](half, textWidth, textHeight)
            x, y = marker.x + x, marker.y + y
            local tried = { x, y, x + textWidth, y + textHeight, marker }
            local cost = 0
            for _, other in ipairs(taken) do
                cost = cost + (other[5] ~= marker and GetOverlap(tried, other) or 0)
            end
            if x < field[1] * width or tried[3] > field[3] * width or tried[4] > field[4] * height then
                cost = cost + 500
            end
            if not best or cost < lowest then
                best, lowest, area = side, cost, tried
            end
        end
        taken[#taken + 1] = area
        if marker.side ~= best or marker.textHeight ~= textHeight then
            marker.side, marker.textHeight = best, textHeight
            local anchor, x, y = best[1], best[2], best[3]
            marker.text:SetHeight(textHeight)
            marker.text:ClearAllPoints()
            marker.text:SetPoint(anchor, marker, "CENTER", x * (half + 1), -y * half)
            local edge = x == 0 and "TOP" or x > 0 and "TOPLEFT" or "TOPRIGHT"
            for line, text in ipairs({ marker.name, marker.clock }) do
                text:ClearAllPoints()
                text:SetPoint(edge, 0, -(line - 1) * LINE_HEIGHT)
            end
        end
    end
end

local function PlaceMarkers()
    for _, marker in pairs(markers) do
        local place = marker.place
        if place then
            marker.x = place[1] * canvas:GetWidth() + (place[3] or 0) / zoom
            marker.y = place[2] * canvas:GetHeight() + (place[4] or 0) / zoom
            marker:ClearAllPoints()
            marker:SetPoint("CENTER", canvas, "TOPLEFT", marker.x, -marker.y)
        end
    end
    PlaceNames(points, MAPS[current].field, (MAPS[current].symbol or 0) / 2, canvas:GetWidth(), canvas:GetHeight())
end

-- The size of the whole map at a zoom: only its field fills the window.
local function GetCanvasSize(value)
    local field = MAPS[current].field
    local width = view:GetWidth() / (field[3] - field[1]) * value
    return width, width * ART_HEIGHT / ART_WIDTH
end

local function Scroll(newLeft, newUp)
    local field = MAPS[current].field
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    left = math.max(field[1] * width, math.min(newLeft, field[3] * width - view:GetWidth()))
    up = math.max(field[2] * height, math.min(newUp, field[4] * height - view:GetHeight()))
    view:SetHorizontalScroll(left)
    view:SetVerticalScroll(up)
end

-- x, y: the spot in the window that stays where it is.
local function SetZoom(value, x, y)
    value = math.max(1, math.min(MAX_ZOOM, value))
    local oldWidth, oldHeight = GetCanvasSize(zoom)
    zoom = value
    local width, height = GetCanvasSize(zoom)
    canvas:SetSize(width, height)
    art:SetScale(width / ART_WIDTH)
    team:SetSize(width, height)
    player:SetSize(width, height)
    Scroll((left + x) / oldWidth * width - x, (up + y) / oldHeight * height - y)
    PlaceMarkers()
end

-- The mouse, measured from the top left corner of the map in the window.
local function GetMouse()
    local x, y = GetCursorPosition()
    local scale = view:GetEffectiveScale()
    return x / scale - view:GetLeft(), view:GetTop() - y / scale
end

-- The picture ---------------------------------------------------------------------------------

local pictures, used = {}, 0
local function AddPicture(file, x, y, width, height, fileWidth, fileHeight, layer)
    used = used + 1
    local picture = pictures[used] or art:CreateTexture(nil, "BACKGROUND")
    pictures[used] = picture
    picture:SetDrawLayer("BACKGROUND", layer)
    picture:SetTexture(file)
    picture:SetTexCoord(0, width / fileWidth, 0, height / fileHeight)
    picture:SetSize(width, height)
    picture:SetPoint("TOPLEFT", x, -y)
    picture:SetDesaturation(0.55)
    picture:SetVertexColor(0.62, 0.62, 0.62)
    picture:SetShown(true)
end

-- Returns false as long as the game does not have the map.
local function DrawPicture(map)
    local files = C_Map.GetMapArtLayerTextures(map.id, 1)
    if not files or not files[1] then
        return false
    end
    used = 0
    local columns = math.ceil(ART_WIDTH / TILE)
    for index, file in ipairs(files) do
        local x, y = (index - 1) % columns * TILE, math.floor((index - 1) / columns) * TILE
        AddPicture(file, x, y, TILE, TILE, TILE, TILE, 0)
    end
    for _, extra in ipairs(map.extra or {}) do
        AddPicture(extra[1], extra[2], extra[3], extra[4], extra[5], extra[6], extra[7], 1)
    end
    for index = used + 1, #pictures do
        pictures[index]:SetShown(false)
    end
    return true
end

-- Bases and flags -----------------------------------------------------------------------------

local function CreateText(frame)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetWordWrap(false)
    return text
end

-- The symbol of the game with the name and, during an attack, the clock. Both lines hang on
-- the upper edge of marker.text, see PlaceNames.
local function CreatePoint(parent, size)
    local marker = CreateFrame("Frame", nil, parent)
    marker:SetSize(size, size)
    marker.symbol = marker:CreateTexture(nil, "ARTWORK")
    marker.symbol:SetAllPoints()
    marker.symbol:SetTexture("Interface\\Minimap\\POIIcons")
    marker.text = CreateFrame("Frame", nil, marker)
    marker.text:SetSize(1, 1)
    marker.name, marker.clock = CreateText(marker.text), CreateText(marker.text)
    marker.clock:SetTextColor(1, 0.88, 0.55)
    marker.place, marker.side, marker.hasClock = false, false, false
    return marker
end

local function ShowPoint(point)
    local marker = markers[point.key] or CreatePoint(top, MAPS[current].symbol)
    markers[point.key], ns.ui.regions["map." .. point.key] = marker, marker
    marker.place = PLACES[point.key]
    marker:SetShown(point.icon ~= nil)
    if point.icon then
        marker.symbol:SetTexCoord(C_Minimap.GetPOITextureCoords(point.icon))
        marker.name:SetText(L[point.short])
        marker.hasClock = point.attacker and point.left and true or false
        marker.clock:SetText(marker.hasClock and ns.FormatClock(point.left) or "")
        points[#points + 1] = marker
    end
end

-- In the color of the side that carries it, as on the tiles; no text.
local function ShowFlag(side, carrier)
    local marker = markers[side]
    local isShown = carrier and carrier.x and not carrier.isDropped or false
    if isShown and not marker then
        marker = CreateFrame("Frame", nil, top)
        marker:SetSize(FLAG_SIZE, FLAG_SIZE)
        local flag = marker:CreateTexture(nil, "ARTWORK")
        flag:SetAllPoints()
        flag:SetTexture(MEDIA .. "Flag")
        flag:SetVertexColor(ns.Lighten(ns.SIDE_COLORS[side], 0.15))
        markers[side] = marker
    end
    if marker then
        marker:SetShown(isShown)
        marker.place = isShown and { carrier.x, carrier.y } or false
    end
end

-- A picture for the guide -----------------------------------------------------------------------

-- The two bases of Warsong Gulch, which the game does not list as points: label, side, x, y.
local BASES = { wsg = { { "Alliance base", "Alliance", 0.49, 0.10 }, { "Horde base", "Horde", 0.52, 0.93 } } }

-- The field of a battleground as it is at the start, with the names of its points; not a window, nothing moves.
-- Returns the frame, its width and height, and a function that draws it as soon as the game has the map.
function ns.CreateMapPicture(parent, key, maxWidth, maxHeight)
    local map = MAPS[key]
    local field = map.field
    local scale = math.min(maxWidth / ((field[3] - field[1]) * ART_WIDTH),
        maxHeight / ((field[4] - field[2]) * ART_HEIGHT))
    local width, height = ART_WIDTH * scale, ART_HEIGHT * scale -- of the whole map
    local holder = CreateFrame("Frame", nil, parent)
    local shownWidth, shownHeight = (field[3] - field[1]) * width, (field[4] - field[2]) * height
    holder:SetSize(shownWidth, shownHeight)

    -- One file of the map, cut to the field.
    local function AddPart(file, x, y, partWidth, partHeight, fileWidth, fileHeight, layer)
        local from, to = math.max(x, field[1] * ART_WIDTH), math.min(x + partWidth, field[3] * ART_WIDTH)
        local upper, lower = math.max(y, field[2] * ART_HEIGHT), math.min(y + partHeight, field[4] * ART_HEIGHT)
        if from >= to or upper >= lower then
            return
        end
        local picture = holder:CreateTexture(nil, "BACKGROUND", nil, layer)
        picture:SetTexture(file)
        picture:SetTexCoord((from - x) / fileWidth, (to - x) / fileWidth, (upper - y) / fileHeight,
            (lower - y) / fileHeight)
        picture:SetSize((to - from) * scale, (lower - upper) * scale)
        picture:SetPoint("TOPLEFT", (from - field[1] * ART_WIDTH) * scale, -(upper - field[2] * ART_HEIGHT) * scale)
        picture:SetDesaturation(0.25)
        picture:SetVertexColor(0.8, 0.8, 0.8)
    end
    local list = {}
    for _, point in ipairs(ns.GetStartPoints(key)) do
        local marker, place = CreatePoint(holder, map.symbol), PLACES[point.key]
        marker.x, marker.y = place[1] * width, place[2] * height
        marker:SetPoint("CENTER", holder, "TOPLEFT", marker.x - field[1] * width, -(marker.y - field[2] * height))
        marker.symbol:SetTexCoord(C_Minimap.GetPOITextureCoords(point.icon))
        marker.name:SetText(L[key == "av" and point.short or point.name])
        marker:EnableMouse(true)
        ns.ui.SetTooltip(marker, function() ns.ui.SetTooltipTitle(L[point.name]) end)
        list[#list + 1] = marker
    end
    PlaceNames(list, field, (map.symbol or 0) / 2, width, height)
    for _, base in ipairs(BASES[key] or {}) do
        local text = CreateText(holder)
        text:SetPoint("CENTER", holder, "TOPLEFT", (base[3] - field[1]) * width, -(base[4] - field[2]) * height)
        text:SetText(L[base[1]])
        text:SetTextColor(ns.Lighten(ns.SIDE_COLORS[base[2]], 0.4))
    end
    local fill, edge = ns.CreateBox(holder, 5, "BORDER", 0)
    ns.SetTone(fill, "raise", 0)
    ns.Paint(function(style) edge:SetVertexColor(style.windowEdge[1], style.windowEdge[2], style.windowEdge[3], 1) end)

    local isDrawn = false
    return holder, shownWidth, shownHeight, function()
        local files = not isDrawn and C_Map.GetMapArtLayerTextures(map.id, 1)
        if not files or not files[1] then
            return
        end
        isDrawn = true
        local columns = math.ceil(ART_WIDTH / TILE)
        for index, file in ipairs(files) do
            local x, y = (index - 1) % columns * TILE, math.floor((index - 1) / columns) * TILE
            AddPart(file, x, y, TILE, TILE, TILE, TILE, 0)
        end
        for _, extra in ipairs(map.extra or {}) do
            AddPart(extra[1], extra[2], extra[3], extra[4], extra[5], extra[6], extra[7], 1)
        end
    end
end

-- The window ----------------------------------------------------------------------------------

-- Of the field in the window at its normal size.
local function GetFieldSize(map)
    local field = map.field
    return map.height * (field[3] - field[1]) * ART_WIDTH / ((field[4] - field[2]) * ART_HEIGHT), map.height
end

-- Each battleground has a place and a size of its own, as the maps differ.
local function PlaceWindow()
    local position = settings.positions[current]
    window:SetScale(ns.GetMapSize(current))
    window:ClearAllPoints()
    if position then
        window:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    else
        window:SetPoint("RIGHT", -60, 0)
    end
end

-- Changes to another battleground.
local function OpenMap(key)
    local map = MAPS[key]
    if not DrawPicture(map) then
        return false
    end
    current = key
    local width = GetFieldSize(map)
    window:SetSize(width + 2 * EDGE, map.height + 2 * EDGE)
    view:SetSize(width, map.height)
    PlaceWindow()
    points = {}
    for _, marker in pairs(markers) do
        marker:SetShown(false)
        marker.place = false
    end
    for _, units in ipairs({ team, player }) do
        units:SetUiMapID(map.id)
        units:SetPinSize("party", map.dot or TEAM_SIZE)
        units:SetPinSize("raid", map.dot or TEAM_SIZE)
        units:SetPinSize("player", map.arrow or PLAYER_SIZE)
        units:SetNeedsFullUpdate()
    end
    zoom = 1
    SetZoom(1, 0, 0)
    return true
end

-- What the choice of the player belongs to: opened or closed by hand counts for one battleground.
local function GetGame() return ns.char.pending and ns.char.pending.start or 0 end

local function IsOpen()
    if ns.example then
        return not ns.example.isMapClosed
    end
    local choice = settings.choice
    if choice and choice.game == GetGame() then
        return choice.isOpen
    end
    return settings.opens
end

Update = function()
    if not ns.ready then
        return
    end
    local state = IsOpen() and ns.GetBattleState() or nil
    if not state then
        current = nil
        window:Hide()
        return
    end
    if current ~= state.key and not OpenMap(state.key) then
        window:Hide()
        return
    end
    points = {}
    for _, point in ipairs(state.points) do
        ShowPoint(point)
    end
    for side in pairs(ns.OTHER_SIDE) do
        ShowFlag(side, state.carriers[side])
    end
    PlaceMarkers()
    exampleText:SetShown(ns.example ~= nil)
    window:Show()
end
ns.UpdateMap = Update

function ns.ToggleMap()
    if not ns.GetBattleState() then
        ns.Print(L["The map opens in a battleground."])
        return
    end
    if ns.example then
        ns.example.isMapClosed = not ns.example.isMapClosed
    else
        settings.choice = { game = GetGame(), isOpen = not IsOpen() }
    end
    Update()
end
ns.commands.map = function() ns.ToggleMap() end

function ns.GetMapSize(key) return settings.sizes[key] or 1 end

-- key: of the battleground. x, y: the corner that stays, see ns.ScaleWindow; only for the map that is shown.
function ns.SetMapSize(key, size, x, y)
    local old = ns.GetMapSize(key)
    local width, height = GetFieldSize(MAPS[key])
    size = ns.LimitSize(size, width + 2 * EDGE, height + 2 * EDGE)
    settings.sizes[key] = size
    local position = settings.positions[key]
    if key == current then
        ns.ScaleWindow(window, settings.positions, key, size, x, y)
    elseif position then -- its offsets count in the scale of the window
        position[3], position[4] = position[3] * old / size, position[4] * old / size
    end
end

-- Of the window and the picture; bases, flags and players stay.
function ns.SetMapOpacity(opacity)
    settings.opacity = opacity
    art:SetAlpha(opacity)
    for _, Paint in ipairs(painters) do
        Paint()
    end
end

-- The dots of the game. For a unit type: size and texture as Blizzard's GroupMembersDataProvider.lua sets them.
local function CreateUnits(level, shown)
    local units = CreateFrame("UnitPositionFrame", nil, canvas, "UnitPositionFrameTemplate")
    units:SetPoint("TOPLEFT")
    units:SetFrameLevel(level)
    units:SetPinTexture("player", "UI-WorldMapArrow")
    for _, kind in ipairs({ "player", "party", "raid" }) do
        units:SetShouldShowUnits(kind, shown[kind] == true)
    end
    local waited = UNIT_SECONDS
    units:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited >= UNIT_SECONDS then
            waited = 0
            local isDone, problem = pcall(units.UpdatePlayerPins, units)
            if not isDone then
                ns.mapProblem = tostring(problem) -- shown by /fpc diag
            end
        end
    end)
    return units
end

-- The names of the players under the mouse, in the color of their class; many of them end with "+ 5".
local function GetNames()
    local names, count = {}, 0
    for _, unit in ipairs({ team:GetMouseOverUnits() }) do
        local name, surname = UnitName(unit)
        if unit ~= "player" and name and not ns.IsSecret(name) then
            count = count + 1
            if count <= MAX_NAMES then
                local _, class = UnitClass(unit)
                class = not ns.IsSecret(class) and class or nil
                names[count] = ns.ui.FormatClass(class, ns.GetFullName(name, surname))
            end
        end
    end
    if count > MAX_NAMES then
        names[MAX_NAMES + 1] = ns.COLORS.muted:format("+ " .. count - MAX_NAMES)
    end
    return table.concat(names, "\n")
end

local shownNames = ""
local function ShowNames()
    local isRead, names = pcall(GetNames)
    if not isRead then
        ns.mapProblem, names = tostring(names), ""
    end
    if not view:IsMouseOver() then
        names = ""
    end
    if names ~= "" and (names ~= shownNames or GameTooltip:GetOwner() ~= view) then
        GameTooltip:SetOwner(view, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(names)
    elseif names == "" and shownNames ~= "" and GameTooltip:GetOwner() == view then
        GameTooltip:Hide()
    end
    shownNames = names
end

local function StartMoving()
    if not settings.locked then
        window:StartMoving()
    end
end
local function StopMoving()
    window:StopMovingOrSizing()
    if current then
        local point, _, relativePoint, x, y = window:GetPoint(1)
        settings.positions[current] = { point, relativePoint, x, y }
    end
end

local function CreateView()
    view = CreateFrame("ScrollFrame", nil, window)
    view:SetPoint("TOPLEFT", EDGE, -EDGE)
    view:SetFrameLevel(window:GetFrameLevel() + 1)
    canvas = CreateFrame("Frame", nil, view)
    view:SetScrollChild(canvas)
    local level = view:GetFrameLevel()
    art = CreateFrame("Frame", nil, canvas)
    art:SetPoint("TOPLEFT")
    art:SetSize(ART_WIDTH, ART_HEIGHT)
    art:SetFrameLevel(level + 1)
    local shade = art:CreateTexture(nil, "ARTWORK")
    shade:SetAllPoints()
    shade:SetColorTexture(0.235, 0.165, 0.39, 0.22)
    team = CreateUnits(level + 2, { party = true, raid = true })
    top = CreateFrame("Frame", nil, canvas)
    top:SetAllPoints()
    top:SetFrameLevel(level + 3)
    player = CreateUnits(level + 10, { player = true })
    local waited = 0
    top:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited >= HOVER_SECONDS then
            waited = 0
            ShowNames()
        end
    end)
    top:SetScript("OnHide", function()
        if GameTooltip:GetOwner() == view then
            GameTooltip:Hide()
        end
        shownNames = ""
    end)

    view:EnableMouse(true)
    view:RegisterForDrag("LeftButton")
    view:SetScript("OnDragStart", function()
        if zoom == 1 then
            StartMoving()
            return
        end
        local startX, startY = GetMouse()
        local startLeft, startUp = left, up
        view:SetScript("OnUpdate", function()
            local x, y = GetMouse()
            Scroll(startLeft + startX - x, startUp + startY - y)
        end)
    end)
    local function Stop()
        if view:GetScript("OnUpdate") then
            view:SetScript("OnUpdate", nil)
        else
            StopMoving()
        end
    end
    view:SetScript("OnDragStop", Stop)
    view:SetScript("OnHide", function() view:SetScript("OnUpdate", nil) end)
    view:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            SetZoom(1, 0, 0)
        end
    end)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta)
        local x, y = GetMouse()
        SetZoom(zoom * ZOOM_STEP ^ delta, x, y)
    end)
end

-- Called by Core.lua once the saved data is available.
function ns.StartMap()
    ns.db.map = ns.db.map or {}
    settings = ns.db.map
    if settings.opens == nil then
        settings.opens = true
    end
    settings.positions = settings.positions or {}
    settings.sizes = settings.sizes or {}
    settings.opacity = settings.opacity or ns.MAP_OPACITY

    window = CreateFrame("Frame", "ForeverPvPCompanionMap", UIParent)
    window:SetSize(1, 1)
    window:SetPoint("RIGHT", -60, 0)
    ns.ui.regions["map.window"] = window
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", StartMoving)
    window:SetScript("OnDragStop", StopMoving)
    window:Hide()
    painters[1] = ns.AddWindowBackground(window, function() return settings.opacity end)
    CreateView()

    local controls = CreateFrame("Frame", nil, window)
    controls:SetAllPoints()
    controls:SetFrameLevel(window:GetFrameLevel() + 20)
    exampleText = controls:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    exampleText:SetPoint("TOPLEFT", EDGE + 4, -EDGE - 4)
    ns.Paint(function() exampleText:SetText(ns.ForDark(ns.COLORS.heading:format(L["Example"]))) end) -- the map is dark
    local close = ns.AddButton(controls, { symbol = "Close", tooltip = L["Close"], onClick = ns.ToggleMap,
        isOnMap = true }, 8, 8)
    local grip = ns.CreateGrip(window, 12, function() return ns.GetMapSize(current) end, function(size, x, y)
        ns.SetMapSize(current, size, x, y)
    end, function(isDragging)
        if isDragging then
            GameTooltip:SetText(ns.COLORS.heading:format(("%d%%"):format(ns.GetMapSize(current) * 100 + 0.5)))
        else
            GameTooltip:Hide()
        end
    end)
    grip:SetFrameLevel(window:GetFrameLevel() + 21)
    grip.IsLocked = function() return settings.sizeLocked end
    ns.ShowOnHover(window, { close, grip })
    ns.SetMapOpacity(settings.opacity)
    ns.OnNewSecond(Update)
end
