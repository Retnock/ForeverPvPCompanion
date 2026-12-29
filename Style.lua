-- Looks to choose from, and everything that has to change with them. Every color the addon draws comes from the current
-- style: a color of its own, or a role (ns.SetTone for surfaces, ns.SetBrightness for texts) that each style fills.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local WHITE = { 1, 1, 1 }

-- Text colors by role, filled by ns.SetStyle. The same everywhere: mini view, tooltips, windows, menus.
--   heading  the top level: sections, the open page, titles of tooltips, column titles, mouse buttons
--   label    names of values, and the titles of the boxes in the dashboard
--   link     a word in a text of the guide that can be clicked
--   muted    explanations, axes, what is not available
--   value    only needed next to other colors in one text; title: the name of the addon
-- Gains are green and losses red.
ns.COLORS = {}

local function Text(heading, label, muted, faint, link, value, title)
    return { heading = heading, label = label, muted = muted, faint = faint, link = link,
        value = value or "ffffff", title = title or heading }
end

-- What most styles share. raise: lines and light surfaces, well: dark ones; the factors change how strong they are.
-- panel: a box in a large window. radii: of the corners, by the usual one; there are textures for 8, 5 and 3.
local DEFAULTS = {
    raise = WHITE, raiseFactor = 1, well = { 0, 0, 0 }, wellFactor = 1,
    panel = { 1, 1, 1, 0.055 }, panelEdge = { 1, 1, 1, 0.07 },
    track = { 0.03, 0.025, 0.055 }, reserved = { 0.36, 0.35, 0.42 }, light = WHITE,
    radii = { [8] = 8, [5] = 5, [3] = 3 },
    callButton = nil, -- of the callouts, by default the color of the line around a window
    selectedFactor = 1, -- of a selected surface that is not opaque
    barLight = 0, -- how much lighter bars are than their colors
    isFlat = true, -- surfaces do not get darker towards the bottom
}

-- background is for open dropdowns, window for every window, chartLine and chartBar for the dashboard. light: a symbol
-- under the mouse. border: file of a wider line around a window; ring: a second line inside it, at this distance.
local STYLES = {
    -- Violet and gold like the logo.
    original = {
        text = Text("b794ff", "deb862", "9a96a6", "7d7696", "ee9c48"),
        background = { 0.05, 0.05, 0.08 },
        rank = { 0.42, 0.24, 0.72 },
        button = { 0.72, 0.68, 0.6 },
        window = { 0.106, 0.082, 0.165, 0.98 },
        windowEdge = { 0.29, 0.25, 0.39 },
        selected = { 0.41, 0.275, 0.705 },
        ornament = { 0.886, 0.698, 0.29 },
        glow = { 0.5, 0.25, 0.95 },
        chartLine = { 0.67, 0.47, 1 },
        chartBar = { 0.855, 0.65, 0.26 },
        isFlat = false,
    },
    -- The look of the game itself: brown stone, a double golden line, red buttons.
    classic = {
        text = Text("ffd100", "e8c37a", "a3998a", "857b6d", "ff9a4a"),
        background = { 0.075, 0.06, 0.045 },
        rank = { 0.18, 0.38, 0.66 },
        button = { 0.76, 0.68, 0.52 },
        window = { 0.114, 0.09, 0.07, 0.98 },
        windowEdge = { 0.62, 0.48, 0.25 },
        selected = { 0.6, 0.12, 0.08 },
        ornament = { 1, 0.82, 0 },
        glow = { 0.75, 0.5, 0.1 },
        chartLine = { 1, 0.82, 0 },
        chartBar = { 0.73, 0.54, 0.2 },
        raise = { 1, 0.85, 0.55 }, raiseFactor = 1.3,
        panel = { 0.165, 0.133, 0.102, 0.9 }, panelEdge = { 0.42, 0.33, 0.19, 1 },
        track = { 0.05, 0.04, 0.03 },
        radii = { [8] = 3, [5] = 3, [3] = 3 },
        selectedEdge = { 0.79, 0.63, 0.31 },
        border = "Border2", ring = 4, ringColor = { 0.42, 0.33, 0.19 }, hasGrain = true,
        callButton = { 0.42, 0.33, 0.19 },
    },
    -- Nearly black with indigo.
    dark = {
        text = Text("ab86f5", "f4f2ee", "9c978c", "7a766e", "f0a060", nil, "ffffff"),
        background = { 0.045, 0.045, 0.055 },
        rank = { 0.36, 0.42, 0.9 },
        button = { 0.62, 0.6, 0.56 },
        window = { 0.043, 0.043, 0.055, 0.95 },
        windowEdge = { 0.227, 0.227, 0.26 },
        selected = { 0.31, 0.37, 0.82 },
        ornament = { 0.48, 0.54, 0.97 },
        glow = { 0.45, 0.35, 0.95 },
        chartLine = { 0.88, 0.44, 0.55 },
        chartBar = { 0.48, 0.47, 0.91 },
        panel = { 0.09, 0.09, 0.11, 0.9 }, panelEdge = { 0.15, 0.15, 0.173, 1 },
        track = { 0.02, 0.02, 0.025 },
        callButton = { 0.24, 0.24, 0.3 },
        hasCapitals = true, -- titles of boxes
    },
    -- Parchment with violet. The only one with dark texts.
    light = {
        text = Text("5b2fb0", "7c5410", "75664c", "8b7c60", "a8480a", "2b2115"),
        background = { 0.96, 0.925, 0.85 },
        rank = { 0.49, 0.31, 0.8 },
        button = { 0.4, 0.34, 0.24 },
        window = { 0.914, 0.863, 0.753, 0.98 },
        windowEdge = { 0.647, 0.54, 0.36 },
        selected = { 0.41, 0.275, 0.705 },
        ornament = { 0.41, 0.275, 0.705 },
        glow = { 0.95, 0.75, 0.3 },
        chartLine = { 0.42, 0.24, 0.72 },
        chartBar = { 0.77, 0.56, 0.165 },
        raise = { 0.36, 0.25, 0.08 }, raiseFactor = 2, well = { 0.36, 0.25, 0.08 }, wellFactor = 0.45,
        panel = { 0.96, 0.925, 0.847, 1 }, panelEdge = { 0.804, 0.722, 0.56, 1 },
        track = { 0.82, 0.76, 0.65 }, light = { 0.41, 0.275, 0.705 },
        reserved = { 0.62, 0.58, 0.52 }, selectedFactor = 0.6, barLight = 0.38,
        isLight = true,
    },
    alliance = {
        text = Text("f2cc62", "9cc4f5", "8b9ab5", "6f7f9c", "ffa95c"),
        background = { 0.04, 0.08, 0.15 },
        rank = { 0.153, 0.396, 0.753 },
        button = { 0.66, 0.72, 0.82 },
        window = { 0.05, 0.1, 0.19, 0.98 },
        windowEdge = { 0.69, 0.55, 0.243 },
        selected = { 0.137, 0.36, 0.68 },
        ornament = { 0.95, 0.8, 0.385 },
        glow = { 0.2, 0.45, 0.95 },
        chartLine = { 0.39, 0.66, 1 },
        chartBar = { 0.85, 0.675, 0.27 },
        raise = { 0.7, 0.84, 1 },
        panel = { 0.082, 0.157, 0.29, 0.9 }, panelEdge = { 0.204, 0.314, 0.494, 1 }, callButton = { 0.2, 0.33, 0.54 },
        track = { 0.02, 0.045, 0.09 },
    },
    horde = {
        text = Text("ff6a55", "e3c9a4", "9d8c88", "7f706c", "ffb052"),
        background = { 0.07, 0.035, 0.035 },
        rank = { 0.64, 0.14, 0.11 },
        button = { 0.78, 0.68, 0.6 },
        window = { 0.078, 0.043, 0.043, 0.98 },
        windowEdge = { 0.48, 0.122, 0.102 },
        selected = { 0.576, 0.122, 0.098 },
        ornament = { 0.91, 0.627, 0.416 },
        glow = { 0.9, 0.18, 0.12 },
        chartLine = { 1, 0.33, 0.265 },
        chartBar = { 0.66, 0.57, 0.48 },
        raise = { 1, 0.85, 0.8 },
        panel = { 0.141, 0.07, 0.067, 0.9 }, panelEdge = { 0.29, 0.11, 0.1, 1 }, callButton = { 0.42, 0.16, 0.13 },
        track = { 0.04, 0.02, 0.02 },
    },
    -- Black and white with yellow and light blue.
    contrast = {
        text = Text("ffe600", "5fe1ff", "c8c8c8", "b0b0b0", "ffae42"),
        background = { 0, 0, 0 },
        rank = { 0.04, 0.357, 0.847 },
        button = { 0.9, 0.9, 0.9 },
        window = { 0, 0, 0, 1 },
        windowEdge = { 1, 1, 1 },
        selected = { 0.04, 0.357, 0.847 },
        ornament = { 1, 0.9, 0 },
        glow = { 0.1, 0.4, 0.95 },
        chartLine = { 1, 0.9, 0 },
        chartBar = { 0.04, 0.5, 0.61 },
        raiseFactor = 2,
        panel = { 0.063, 0.063, 0.063, 1 }, panelEdge = { 0.5, 0.5, 0.5, 1 }, callButton = { 0.33, 0.33, 0.33 },
        track = { 0, 0, 0 },
        radii = { [8] = 5, [5] = 3, [3] = 3 },
    },
}

local function Mix(from, to, share)
    return { from[1] + (to[1] - from[1]) * share, from[2] + (to[2] - from[2]) * share,
        from[3] + (to[3] - from[3]) * share }
end

local function ToHex(color)
    return ("%02x%02x%02x"):format(color[1] * 255 + 0.5, color[2] * 255 + 0.5, color[3] * 255 + 0.5)
end

-- Quiet greys with the color of the own class.
local function GetClassStyle()
    local _, class = UnitClass("player")
    local found = class and C_ClassColor.GetClassColor(class)
    local color = found and { found.r, found.g, found.b } or { 0.78, 0.61, 0.43 }
    local dark = Mix(color, { 0.04, 0.04, 0.05 }, 0.5)
    local panel, line = Mix({ 0.13, 0.13, 0.153 }, color, 0.07), Mix({ 0.2, 0.2, 0.227 }, color, 0.2)
    panel[4], line[4] = 0.9, 1
    local window = Mix({ 0.082, 0.082, 0.1 }, color, 0.05)
    window[4] = 0.98
    return {
        text = Text(ToHex(Mix(color, WHITE, 0.15)), "d9d6d0", "8f8f97", "74747c", "f0a860"),
        background = Mix({ 0.06, 0.06, 0.07 }, color, 0.04), rank = dark, button = { 0.7, 0.7, 0.73 },
        window = window, windowEdge = Mix({ 0.2, 0.2, 0.227 }, color, 0.45), selected = dark, ornament = color,
        glow = color, chartLine = color, chartBar = Mix(color, { 0, 0, 0 }, 0.22),
        panel = panel, panelEdge = line, track = { 0.03, 0.03, 0.035 },
    }
end

ns.STYLE_CHOICES = {
    { key = "original", label = "Original" },
    { key = "classic", label = "Classic" },
    { key = "dark", label = "Dark" },
    { key = "light", label = "Light" },
    { key = "alliance", label = "Alliance" },
    { key = "horde", label = "Horde" },
    { key = "class", label = "Class color" },
    { key = "contrast", label = "High contrast" },
}
ns.Localize(ns.STYLE_CHOICES)

-- Bases, towers and flags in a battleground; none: nobody holds it.
ns.SIDE_COLORS = { Alliance = { 0.2, 0.41, 0.75 }, Horde = { 0.69, 0.2, 0.17 }, none = { 0.31, 0.3, 0.36 } }

-- Colors that are not part of a style, on light and dark surfaces ---------------------------------

local MAX_LUMINANCE = 0.36 -- of a text on a light surface
local darker, brighter = {}, {} -- by color code: for the light surface, and back

local function GetDarkerCode(code)
    if not darker[code] then
        local color = {}
        for index = 1, 3 do
            color[index] = tonumber(code:sub(index * 2 - 1, index * 2), 16) / 255
        end
        local luminance = 0.3 * color[1] + 0.59 * color[2] + 0.11 * color[3]
        darker[code] = luminance > MAX_LUMINANCE and ToHex(Mix({ 0, 0, 0 }, color, MAX_LUMINANCE / luminance)) or code
        brighter[darker[code]] = code
    end
    return darker[code]
end

-- A text with fixed colors, such as those of classes and items, for a window of the addon: darker if it is light.
function ns.ForWindow(text)
    if not ns.style.isLight then
        return text
    end
    return (text:gsub("|cff(%x%x%x%x%x%x)", function(code) return "|cff" .. GetDarkerCode(code:lower()) end))
end

-- The way back, for what is dark in every style: tooltips, menus and chat of the game, and selected surfaces.
function ns.ForDark(text)
    if not ns.style.isLight or type(text) ~= "string" or issecretvalue(text) then
        return text
    end
    return (text:gsub("|cff(%x%x%x%x%x%x)", function(code) return "|cff" .. (brighter[code:lower()] or code) end))
end

-- A fixed color for texts, used like those of ns.COLORS: shade:format(text). code: "|cff40d080%s|r"
function ns.CreateShade(code)
    return { format = function(_, ...) return ns.ForWindow(code):format(...) end }
end

-- The tooltip of the game, for everything that adds texts of the addon to it.
local DARK_TEXTS = { SetText = true, AddLine = true, AddDoubleLine = true }
ns.GameTooltip = setmetatable({}, { __index = function(proxy, method)
    local function Call(_, first, second, ...)
        local tooltip = GameTooltip
        if DARK_TEXTS[method] then
            first = ns.ForDark(first)
            second = method == "AddDoubleLine" and ns.ForDark(second) or second
        end
        return tooltip[method](tooltip, first, second, ...)
    end
    proxy[method] = Call
    return Call
end })

-- What changes with the style ----------------------------------------------------------------------

local painters = {}
local KEYS = { __mode = "k" }
local boxes = setmetatable({}, KEYS) -- textures of ns.CreateBox: { radius, isEdge, isBorder, file }
local tones = setmetatable({}, KEYS) -- surfaces: { role, opacity, isPlain }
local texts = setmetatable({}, KEYS) -- texts: { brightness, isOnColor, isGold }

-- paint(style) colors something that stays on screen: called now and whenever the style changes.
function ns.Paint(paint)
    painters[#painters + 1] = paint
    paint(ns.style)
end

local MARGINS = { Border2 = 5 }

local function PaintBox(texture, box)
    local style = ns.style
    local radius = style.radii[box.radius]
    local file
    if box.isBorder and style.border then
        file = style.border
    elseif box.isEdge then
        file = "Edge" .. radius
    else
        file = (style.isFlat and radius > 3 and "Flat" or "Round") .. radius
    end
    if file ~= box.file then
        box.file = file
        local margin = MARGINS[file] or radius + 1
        texture:SetTexture(MEDIA .. file)
        texture:SetTextureSliceMargins(margin, margin, margin, margin)
    end
end

-- A texture that is stretched over a rounded surface. radius: 8, 5 or 3; isBorder: the line around a window.
function ns.RegisterBox(texture, radius, isEdge, isBorder)
    boxes[texture] = { radius = radius, isEdge = isEdge, isBorder = isBorder }
    PaintBox(texture, boxes[texture])
end

local function PaintTone(texture, tone)
    local style, role, opacity = ns.style, tone.role, tone.opacity
    local color = style[role]
    if role == "raise" or role == "well" then
        opacity = math.min(1, opacity * style[role .. "Factor"])
    elseif role == "panel" or role == "panelEdge" then
        opacity = color[4]
    elseif role == "selectedEdge" then -- the line of raise in most styles
        opacity = color and 1 or math.min(1, opacity * style.raiseFactor)
        color = color or style.raise
    elseif role == "selected" and opacity < 0.9 then
        opacity = opacity * style.selectedFactor
    end
    texture[tone.isPlain and "SetColorTexture" or "SetVertexColor"](texture, color[1], color[2], color[3], opacity)
end

-- Colors a surface by its role and does it again when the style changes. role: "raise", "well", "panel", "panelEdge",
-- "selected", "selectedEdge" or any other color of a style. isPlain: the texture is nothing but a color.
function ns.SetTone(texture, role, opacity, isPlain)
    local tone = tones[texture] or {}
    tone.role, tone.opacity, tone.isPlain = role, opacity or 1, isPlain
    tones[texture] = tone
    PaintTone(texture, tone)
end

local function PaintText(text, info)
    local style, brightness = ns.style, info.brightness
    local isDark = style.isLight and not info.isOnColor
    if isDark then
        local color = Mix(style.valueColor, style.window, (1 - brightness) * 0.7)
        text:SetTextColor(color[1], color[2], color[3])
    elseif info.isGold then
        text:SetTextColor(brightness, 0.82 * brightness, 0)
    else
        text:SetTextColor(brightness, brightness, brightness)
    end
    text:SetShadowColor(0, 0, 0, isDark and 0 or 1)
end

-- The color of a text where it has no other one. brightness: 1, or less for what is not selected or not possible.
-- isOnColor: it lies on a selected surface or another strong color, which needs white texts in every style.
function ns.SetBrightness(text, brightness, isOnColor)
    local info = texts[text] or {}
    info.brightness, info.isOnColor = brightness, isOnColor
    texts[text] = info
    PaintText(text, info)
end

-- For every text and text field of the windows. After a change of its font it has to be called again.
-- isGold: the font is one of the golden ones; nil: as before.
function ns.RegisterText(text, isGold)
    texts[text] = texts[text] or { brightness = 1 }
    if isGold ~= nil then
        texts[text].isGold = isGold
    end
    PaintText(text, texts[text])
end

function ns.CreateFontString(parent, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    ns.RegisterText(text, font:find("Normal", 1, true) ~= nil)
    return text
end

function ns.SetStyle(key)
    local style = key == "class" and GetClassStyle() or STYLES[key] or STYLES.original
    for name, value in pairs(DEFAULTS) do
        if style[name] == nil then
            style[name] = value
        end
    end
    ns.style = style
    for role, code in pairs(style.text) do
        ns.COLORS[role] = "|cff" .. code .. "%s|r"
        if style.isLight then
            brighter[code] = STYLES.original.text[role]
        end
    end
    local value = style.text.value
    style.valueColor = { tonumber(value:sub(1, 2), 16) / 255, tonumber(value:sub(3, 4), 16) / 255,
        tonumber(value:sub(5, 6), 16) / 255 }
    -- The number of the speech bubble that is open: it has to differ from the others, which are selected surfaces.
    style.current = style.isLight and style.chartBar or style.ornament
    for texture, box in pairs(boxes) do
        PaintBox(texture, box)
    end
    for texture, tone in pairs(tones) do
        PaintTone(texture, tone)
    end
    for text, info in pairs(texts) do
        PaintText(text, info)
    end
    for _, paint in ipairs(painters) do
        paint(style)
    end
end

-- The name of the addon as it appears in every title.
function ns.GetTitle()
    return ns.COLORS.title:format("Forever PvP Companion")
end

-- The title of a box in the dashboard.
function ns.FormatBoxTitle(title)
    return ns.style.hasCapitals and ns.COLORS.heading:format(ns.ToUpper(title)) or ns.COLORS.label:format(title)
end

ns.SetStyle("original")
