-- Minimap button. It follows the edge of round, square and mixed minimap shapes.
local _, ns = ...

local BUTTON_SIZE = 31
local EDGE_OFFSET = 5
local DEFAULT_ANGLE = 200 -- degrees, counterclockwise from the right

-- Addons that reshape the minimap report it through the global GetMinimapShape(); the game itself
-- has no such function and its minimap is round. Shapes and the convention:
-- https://wowpedia.fandom.com/wiki/GetMinimapShape
-- Values: is the corner round? Order: top right, top left, bottom left, bottom right.
local SHAPES = {
    ["ROUND"] = { true, true, true, true },
    ["SQUARE"] = { false, false, false, false },
    ["CORNER-TOPRIGHT"] = { true, false, false, false },
    ["CORNER-TOPLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMLEFT"] = { false, false, true, false },
    ["CORNER-BOTTOMRIGHT"] = { false, false, false, true },
    ["SIDE-RIGHT"] = { true, false, false, true },
    ["SIDE-LEFT"] = { false, true, true, false },
    ["SIDE-TOP"] = { true, true, false, false },
    ["SIDE-BOTTOM"] = { false, false, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, true, false, true },
    ["TRICORNER-TOPLEFT"] = { true, true, true, false },
    ["TRICORNER-BOTTOMLEFT"] = { false, true, true, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, false, true, true },
}

local ICON = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\MinimapIcon"

local button
local settings

local function GetShape()
    local shape = GetMinimapShape and GetMinimapShape()
    return SHAPES[shape] and shape or "ROUND"
end

local function UpdatePosition()
    local angle = math.rad(settings.angle)
    local x, y = math.cos(angle), math.sin(angle)
    local halfWidth = Minimap:GetWidth() / 2 + EDGE_OFFSET
    local halfHeight = Minimap:GetHeight() / 2 + EDGE_OFFSET

    local corner
    if y >= 0 then
        corner = x >= 0 and 1 or 2
    else
        corner = x < 0 and 3 or 4
    end
    if not SHAPES[GetShape()][corner] then
        -- Stretch the direction until it meets the edge of the square.
        local stretch = 1 / math.max(math.abs(x), math.abs(y))
        x, y = x * stretch, y * stretch
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x * halfWidth, y * halfHeight)
end

local function FollowCursor()
    local centerX, centerY = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    settings.angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
    UpdatePosition()
end

-- Also used by the entry in the list of addons at the minimap.
function ns.ClickMinimapButton(mouseButton)
    if mouseButton == "RightButton" then
        ns.ToggleMini()
    elseif IsControlKeyDown() then
        ns.OpenDashboard(ns.OPTIONS_PAGE)
    else
        ns.ToggleDashboard()
    end
end

-- Shows or hides the button as chosen in the options.
function ns.UpdateMinimapButton()
    button:SetShown(not settings.isHidden)
end

-- Called by Core.lua once the saved data is available.
function ns.StartMinimapButton()
    ns.db.minimap = ns.db.minimap or { angle = DEFAULT_ANGLE }
    settings = ns.db.minimap
    settings.icon, settings.iconVariant = nil, nil -- left over from choosing the icon

    button = CreateFrame("Button", "ForeverPvPCompanionMinimapButton", Minimap)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    -- The usual look of minimap buttons: a dark disc, the icon and a round border on top.
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    button:SetScript("OnClick", function(_, mouseButton) ns.ClickMinimapButton(mouseButton) end)
    button:SetScript("OnEnter", ns.ShowTooltip)
    button:SetScript("OnLeave", ns.HideTooltip)
    button:SetScript("OnDragStart", function()
        ns.HideTooltip()
        button:SetScript("OnUpdate", FollowCursor)
    end)
    button:SetScript("OnDragStop", function() button:SetScript("OnUpdate", nil) end)

    UpdatePosition()
    ns.UpdateMinimapButton()
    -- Other addons may set the shape late or change it, and the minimap can be resized.
    local lastState
    C_Timer.NewTicker(1, function()
        local state = ("%s %d %d"):format(GetShape(), Minimap:GetWidth(), Minimap:GetHeight())
        if state ~= lastState then
            lastState = state
            UpdatePosition()
        end
    end)
end
