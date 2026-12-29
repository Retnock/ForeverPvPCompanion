-- Parts shared by the addon's windows: rounded surfaces, buttons and bars, and the title bar of the mini view and the
-- tooltip.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
local BUTTON_SIZE = 14
local LOGO_SIZE = 14
local MAP_BUTTON, MAP_BUTTON_LIT = { 0.72, 0.68, 0.6 }, { 1, 1, 1 }
local MARGIN = 8
local SHADOW_SIZE = 16 -- how far the shadow of a window reaches
local TITLE_GAP = 12 -- between the title and the buttons

ns.TITLE_BAR_HEIGHT = 24

-- Runs as soon as a new second begins: a timer of one second is always a little late and skips one now and then.
function ns.OnNewSecond(run)
    local last
    C_Timer.NewTicker(0.1, function()
        if time() ~= last then
            last = time()
            run()
        end
    end)
end

-- info: { symbol = file in Media, tooltip = title, note = explanation or nil, onClick = function,
--         isActive = function or nil: lights up in the color of an open page,
--         isOnMap = the surface is dark in every style }
-- button.ShowNormal() shows the current color.
function ns.AddButton(frame, info, right, top)
    local button = CreateFrame("Button", nil, frame)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -right, -top)
    local symbol = button:CreateTexture(nil, "ARTWORK")
    symbol:SetAllPoints()
    symbol:SetTexture(MEDIA .. info.symbol)
    local function ShowNormal()
        local color = info.isActive and info.isActive() and ns.style.chartLine
            or info.isOnMap and MAP_BUTTON or ns.style.button
        symbol:SetVertexColor(color[1], color[2], color[3])
    end
    ns.Paint(ShowNormal)
    button.ShowNormal = ShowNormal
    button:SetScript("OnClick", info.onClick)
    button:SetScript("OnEnter", function()
        local color = info.isOnMap and MAP_BUTTON_LIT or ns.style.light
        symbol:SetVertexColor(color[1], color[2], color[3])
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:SetText(ns.COLORS.heading:format(info.tooltip))
        if info.note then
            GameTooltip:AddLine(ns.COLORS.muted:format(info.note))
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        ShowNormal()
        GameTooltip:Hide()
    end)
    return button
end

-- The parts only appear while the mouse is over the frame; more can be added to the list later. part.IsLocked() keeps a
-- part hidden, part.isDragging keeps it visible.
function ns.ShowOnHover(frame, parts)
    -- Not OnEnter and OnLeave: the frame gets OnLeave when the mouse moves on to a button.
    frame:SetScript("OnUpdate", function()
        local isOver = frame:IsMouseOver()
        for _, part in ipairs(parts) do
            isOver = isOver or part.isDragging == true
        end
        for _, part in ipairs(parts) do
            part:SetShown(isOver and not (part.IsLocked and part.IsLocked()))
        end
    end)
end

-- A small handle of two short lines on a dividing line, to detach what is below it or to put it back. Hidden at first,
-- see ns.ShowOnHover. note: for its tooltip; onRightClick: optional.
local HANDLE_WIDTH, HANDLE_HEIGHT = 44, 9
function ns.CreateHandle(frame, note, onClick, onRightClick)
    local handle = CreateFrame("Button", nil, frame)
    handle:SetSize(HANDLE_WIDTH, HANDLE_HEIGHT)
    ns.AddHover(handle, 3)
    for index = 1, 2 do
        local line = handle:CreateTexture(nil, "OVERLAY")
        line:SetSize(12, 1)
        line:SetPoint("CENTER", 0, index == 1 and 2 or -2)
        ns.Paint(function(style)
            line:SetColorTexture(style.ornament[1], style.ornament[2], style.ornament[3], 0.4)
        end)
    end
    handle:SetShown(false)
    handle:SetFrameLevel(frame:GetFrameLevel() + 5) -- above everything else that can be clicked
    handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    handle:SetScript("OnClick", function(_, mouseButton)
        GameTooltip:Hide()
        if mouseButton == "RightButton" then
            onRightClick()
        else
            onClick(handle)
        end
    end)
    handle:SetScript("OnEnter", function()
        GameTooltip:SetOwner(handle, "ANCHOR_TOP")
        GameTooltip:SetText(note, 1, 1, 1)
        GameTooltip:Show()
    end)
    handle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return handle
end

-- buttons, from right to left: { symbol = file in Media, tooltip, note = explanation or nil, onClick }
-- isHoverOnly: the buttons only appear while the mouse is over the frame; their place stays reserved.
-- Returns a function that sets the title and returns the width the bar needs, the list of what only appears on
-- mouseover, see ns.ShowOnHover, and the text of the title.
function ns.CreateTitleBar(frame, buttons, isHoverOnly)
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(MEDIA .. "Logo")
    logo:SetSize(LOGO_SIZE, LOGO_SIZE)
    logo:SetPoint("TOPLEFT", MARGIN, -(ns.TITLE_BAR_HEIGHT - LOGO_SIZE) / 2)

    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", MARGIN, -ns.TITLE_BAR_HEIGHT)
    line:SetPoint("TOPRIGHT", -MARGIN, -ns.TITLE_BAR_HEIGHT)
    ns.SetTone(line, "raise", 0.1, true)

    local title = ns.CreateFontString(frame, "GameFontNormalSmall")
    local titleX = MARGIN + LOGO_SIZE + 5
    title:SetPoint("TOPLEFT", titleX, -7)

    local right = MARGIN
    local created = {}
    for index, info in ipairs(buttons) do
        created[index] = ns.AddButton(frame, info, right, (ns.TITLE_BAR_HEIGHT - BUTTON_SIZE) / 2)
        right = right + BUTTON_SIZE + 5
    end
    if isHoverOnly then
        ns.ShowOnHover(frame, created)
    end

    return function(text)
        title:SetText(text)
        return titleX + title:GetStringWidth() + TITLE_GAP + right
    end, created, title
end

-- Surfaces -----------------------------------------------------------------------------------

-- The decorative font of quest texts, in the version for the player's language.
function ns.SetTitleFont(text, size)
    local file = QuestFont_Enormous:GetFont()
    text:SetFont(file, size, "")
    text:SetShadowOffset(2, -2)
    ns.RegisterText(text, false)
end

-- The usual font of the game in any size, for numbers.
function ns.SetNumberFont(text, size)
    local file = GameFontNormal:GetFont()
    text:SetFont(file, size, "")
    text:SetShadowOffset(1, -1)
    ns.RegisterText(text)
end

-- A texture whose outer pixels keep their size when it is stretched.
local function CreateSliced(frame, file, margin, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer, nil, sublevel)
    texture:SetTexture(MEDIA .. file)
    texture:SetTextureSliceMargins(margin, margin, margin, margin)
    return texture
end

-- The part of a box of radius 3 that fills up from the left, over its full height; the width is to be set.
function ns.CreateBoxPart(frame, layer, sublevel)
    local part = CreateSliced(frame, "Left3", 4, layer, sublevel)
    part:SetPoint("TOPLEFT")
    part:SetPoint("BOTTOMLEFT")
    return part
end

-- A rounded box over the whole frame, to be colored with ns.SetTone or SetVertexColor. radius: 8, 5 or 3, a style may
-- have smaller ones. isWindow: some styles have a wider line around windows.
-- Returns the surface, which gets darker towards the bottom in the style Original, and the line around it.
function ns.CreateBox(frame, radius, layer, sublevel, isWindow)
    local fill = frame:CreateTexture(nil, layer, nil, sublevel)
    local edge = frame:CreateTexture(nil, layer, nil, sublevel + 1)
    ns.RegisterBox(fill, radius)
    ns.RegisterBox(edge, radius, true, isWindow)
    fill:SetAllPoints()
    edge:SetAllPoints()
    return fill, edge
end

-- Everything that can be clicked in the large windows lights up while the mouse is over it. The game shows the layer
-- HIGHLIGHT only then, so no scripts are needed. radius: as for ns.CreateBox; padding: how far the light reaches
-- beyond the button, left and right. Returns the texture, to be hidden while a click does nothing.
function ns.AddHover(button, radius, padding)
    local light = button:CreateTexture(nil, "HIGHLIGHT", nil, 0)
    ns.RegisterBox(light, radius)
    light:SetPoint("TOPLEFT", -(padding or 0), 0)
    light:SetPoint("BOTTOMRIGHT", padding or 0, 0)
    ns.Paint(function(style)
        -- It lies above the texts and must not cover them. Adding light would show nothing on a bright surface.
        light:SetBlendMode(style.isLight and "BLEND" or "ADD")
        light:SetVertexColor(style.selected[1], style.selected[2], style.selected[3], style.isLight and 0.18 or 0.4)
    end)
    return light
end

-- The surface of every window: rounded, with a thin line and a soft shadow. getOpacity: optional, returns 0 to 1 for
-- a window the player can see through. Returns a function that paints it again after a change of the opacity.
function ns.AddWindowBackground(frame, getOpacity)
    local shadow = CreateSliced(frame, "Shadow", 24, "BACKGROUND", -8)
    shadow:SetPoint("TOPLEFT", -SHADOW_SIZE, SHADOW_SIZE - 4)
    shadow:SetPoint("BOTTOMRIGHT", SHADOW_SIZE, -SHADOW_SIZE - 4)
    local fill, edge = ns.CreateBox(frame, 8, "BACKGROUND", -7, true)
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    grain:SetTexture(MEDIA .. "Grain", "REPEAT", "REPEAT")
    grain:SetHorizTile(true)
    grain:SetVertTile(true)
    grain:SetPoint("TOPLEFT", 3, -3)
    grain:SetPoint("BOTTOMRIGHT", -3, 3)
    local ring = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    ns.RegisterBox(ring, 3, true)
    local function Paint(style)
        local opacity = getOpacity and getOpacity() or style.window[4]
        shadow:SetAlpha(0.8 * opacity)
        fill:SetVertexColor(style.window[1], style.window[2], style.window[3], opacity)
        edge:SetVertexColor(style.windowEdge[1], style.windowEdge[2], style.windowEdge[3], opacity)
        grain:SetShown(style.hasGrain == true)
        grain:SetAlpha(opacity)
        ring:SetShown(style.ring ~= nil)
        if style.ring then
            ring:SetPoint("TOPLEFT", style.ring, -style.ring)
            ring:SetPoint("BOTTOMRIGHT", -style.ring, style.ring)
            ring:SetVertexColor(style.ringColor[1], style.ringColor[2], style.ringColor[3], opacity)
        end
    end
    ns.Paint(Paint)
    return function() Paint(ns.style) end
end

-- Lets the player drag the frame. The place is kept in settings[key]; x and y are the default,
-- measured from the center of the screen.
function ns.MakeMovable(frame, settings, key, x, y)
    local position = settings[key]
    if position then
        frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    else
        frame:SetPoint("CENTER", x, y)
    end
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() frame:StartMoving() end)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, relativePoint, left, top = frame:GetPoint(1)
        settings[key] = { point, relativePoint, left, top }
    end)
end

-- Sizes are shares of the normal size of a window, the same limits everywhere. A window is never larger than the
-- screen; width and height are those of its normal size.
ns.MIN_SIZE, ns.MAX_SIZE = 0.5, 2

function ns.LimitSize(size, width, height)
    local highest = math.min(ns.MAX_SIZE, UIParent:GetWidth() / width, UIParent:GetHeight() / height)
    return math.max(ns.MIN_SIZE, math.min(size, highest))
end

-- Changes the scale of a window and keeps its top left corner in place, or puts the corner at left and top, in
-- pixels of the screen. The place is saved in settings[key].
function ns.ScaleWindow(frame, settings, key, scale, left, top)
    if not left and frame:GetLeft() then
        local pixels = frame:GetEffectiveScale()
        left, top = frame:GetLeft() * pixels, frame:GetTop() * pixels
    end
    frame:SetScale(scale)
    if left then
        local pixels = frame:GetEffectiveScale()
        settings[key] = { "TOPLEFT", "BOTTOMLEFT", left / pixels, top / pixels }
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / pixels, top / pixels)
    end
end

-- The grip in the bottom right corner, as in the chat window of the game. It scales everything, because the layouts
-- are fixed; the top left corner stays where it is. A right-click returns to the normal size.
-- getSize() returns the current size; setSize(size, left, top): see ns.ScaleWindow.
-- onChange(isDragging) shows the size while dragging and hides it afterwards.
function ns.CreateGrip(frame, size, getSize, setSize, onChange)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(size, size)
    grip:SetFrameLevel(frame:GetFrameLevel() + 5) -- above everything else that can be clicked
    grip:SetPoint("BOTTOMRIGHT", -size / 4, size / 4)
    grip:SetNormalTexture(GRIP .. "Up")
    grip:SetHighlightTexture(GRIP .. "Highlight")
    grip:SetPushedTexture(GRIP .. "Down")
    grip.isDragging = false
    grip:SetScript("OnMouseDown", function(_, mouseButton)
        local pixels = frame:GetEffectiveScale()
        local left, top = frame:GetLeft() * pixels, frame:GetTop() * pixels
        if mouseButton == "RightButton" then
            setSize(1, left, top)
            return
        end
        grip.isDragging = true
        -- The window at its normal size, in pixels. The size follows the mouse along the diagonal.
        local cursorX, cursorY = GetCursorPosition()
        local width, height = cursorX - left, top - cursorY
        local startSize = getSize()
        width, height = width / startSize, height / startSize
        grip:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            setSize(((x - left) * width + (top - y) * height) / (width * width + height * height), left, top)
            onChange(true)
        end)
    end)
    local function Stop()
        if grip.isDragging then
            grip.isDragging = false
            grip:SetScript("OnUpdate", nil)
            onChange(false)
        end
    end
    grip:SetScript("OnMouseUp", Stop)
    grip:SetScript("OnHide", Stop)
    grip:SetScript("OnEnter", function()
        GameTooltip:SetOwner(grip, "ANCHOR_TOP")
        GameTooltip:SetText(ns.COLORS.heading:format(L["Resize"]))
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Drag to resize, right-click for the normal size."]))
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return grip
end

-- Fills a texture with a color that gets darker towards the bottom, down to the share bottom. opacity: optional.
function ns.SetGradient(texture, r, g, b, bottom, opacity)
    opacity = opacity or 1
    texture:SetColorTexture(1, 1, 1, 1)
    texture:SetGradient("VERTICAL", CreateColor(r * bottom, g * bottom, b * bottom, opacity),
        CreateColor(r, g, b, opacity))
end

-- The lighter shades of a bar, for what was gained.
ns.RANGE_SHADE, ns.LAST_SHADE = 0.28, 0.62

function ns.Lighten(color, share)
    return color[1] + (1 - color[1]) * share, color[2] + (1 - color[2]) * share, color[3] + (1 - color[3]) * share
end

-- The surface and the line of an empty bar. opacity: optional, 0 to 1.
function ns.PaintTrack(track, edge, opacity)
    ns.SetTone(track, "track", opacity)
    ns.SetTone(edge, "raise", 0.12 * (opacity or 1))
end

-- A part of a bar. white: how much lighter than the color of the bar. opacity: optional, 0 to 1.
function ns.PaintBar(texture, color, white, opacity)
    local style = ns.style
    local r, g, b = ns.Lighten(color, style.barLight + (1 - style.barLight) * white)
    ns.SetGradient(texture, r, g, b, style.isLight and 0.9 or 0.68, opacity)
end

-- A bar with its text inside, in up to three shades of its color: what was there before, what the time
-- range brought, and brightest what the last battleground brought. x and y: middle of its left edge from
-- the top left corner of the frame; y is negative, like everywhere in the game.
-- Returns function(bar, needed, rangeGain, lastGain): needed is the size of the whole bar in points, the
-- gain of the range includes the last one. Without a bar nothing is shown. bar.reserved: see Table.lua.
function ns.CreateGainBar(frame, x, y, width, height, fontObject)
    -- The track is a box; the parts lie one pixel inside it.
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetSize(width, height)
    holder:SetPoint("LEFT", frame, "TOPLEFT", x, y)
    local track, edge = ns.CreateBox(holder, 3, "BORDER", 0)
    ns.PaintTrack(track, edge)
    width, height = width - 2, height - 2
    local textures = {}
    for index = 1, 3 do
        textures[index] = holder:CreateTexture(nil, "ARTWORK", nil, index)
    end
    local fill, rangeFill, lastFill = textures[1], textures[2], textures[3]
    local reserved = holder:CreateTexture(nil, "ARTWORK", nil, 0)
    reserved:SetPoint("LEFT", 1, 0)
    fill:SetPoint("LEFT", 1, 0)
    rangeFill:SetPoint("RIGHT", fill, "RIGHT")
    lastFill:SetPoint("RIGHT", fill, "RIGHT")
    local text = ns.CreateFontString(holder, fontObject)
    text:SetPoint("CENTER")

    return function(bar, needed, rangeGain, lastGain)
        text:SetText(bar and bar.text or "")
        holder:SetShown(bar ~= nil)
        local filled = bar and width * math.min(1, bar.fraction) or 0
        local function ShowPart(texture, size, white, color)
            texture:SetShown(size > 0)
            if size > 0 then
                texture:SetSize(math.max(1, size), height)
                ns.PaintBar(texture, color or bar.color, white)
            end
        end
        local function GetSize(gain)
            -- After a rank up more was gained than the new bar holds.
            return needed and needed > 0 and math.min(filled, width * (gain or 0) / needed) or 0
        end
        ShowPart(reserved, bar and width * (bar.reserved or 0) or 0, 0, ns.style.reserved)
        ShowPart(fill, filled, 0)
        ShowPart(rangeFill, GetSize(rangeGain), ns.RANGE_SHADE)
        ShowPart(lastFill, GetSize(lastGain), ns.LAST_SHADE)
    end
end
