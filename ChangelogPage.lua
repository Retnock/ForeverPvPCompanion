-- The page "Changelog" of the dashboard, behind a right-click on the gear: versions on the left, what the chosen one
-- brought on the right. The texts are in Changelog.lua.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local ui = ns.ui

local MARGIN, GAP, TOP, HEIGHT = 18, 10, 92, 474
local LIST_WIDTH, LIST_TOP, ROW_HEIGHT = 150, 34, 28
local CONTENT_WIDTH = 784 - LIST_WIDTH - GAP
local LEFT, WIDTH = 16, CONTENT_WIDTH - 46
local HEAD_HEIGHT, FOOT_HEIGHT = 44, 42
local INDENT = 14 -- of the points

local open = 1 -- index in ns.CHANGELOG
local Update

-- "28 Dec 2026" in the language of the addon.
local function FormatDay(text)
    local number, month, year = text:match("^(%d+) (%a+) (%d+)$")
    return (L["%d %b %Y"]:gsub("%%d", number):gsub("%%b", L[month .. "@month"]):gsub("%%Y", year))
end

local function CreateRow(content, index, release)
    local button = CreateFrame("Button", nil, content)
    button:SetSize(LIST_WIDTH - 12, ROW_HEIGHT - 2)
    button:SetPoint("TOPLEFT", 6, -(index - 1) * ROW_HEIGHT)
    local selection, edge = ns.CreateBox(button, 5, "BORDER", 0)
    ns.SetTone(selection, "selected", 0.55)
    ns.SetTone(edge, "raise", 0)
    ns.AddHover(button, 5)
    local version = ns.CreateFontString(button, "GameFontHighlightSmall")
    version:SetPoint("LEFT", 10, 0)
    version:SetText(release.version)
    local day = ns.CreateFontString(button, "GameFontHighlightSmall")
    day:SetPoint("RIGHT", -6, 0)
    button:SetScript("OnClick", function()
        open = index
        Update()
    end)
    return function()
        selection:SetShown(index == open)
        day:SetText(ns.COLORS.muted:format((FormatDay(release.date):gsub(" %d+$", "")))) -- without the year
    end
end

ns.pages[ns.CHANGELOG_PAGE] = function(page)
    local list = ui.CreatePanel(page, MARGIN, TOP, LIST_WIDTH, HEIGHT)
    ui.CreateCaption(list, "GameFontNormal", "LEFT", 14, 18, "heading", L["Changelog"])
    local _, rowArea, listScroll = ui.CreateScrollArea(list, LIST_TOP, LIST_WIDTH, HEIGHT - LIST_TOP - 6)
    local rows = {}
    for index, release in ipairs(ns.CHANGELOG) do
        rows[index] = CreateRow(rowArea, index, release)
    end
    listScroll.SetHeight(#rows * ROW_HEIGHT)

    local panel = ui.CreatePanel(page, MARGIN + LIST_WIDTH + GAP, TOP, CONTENT_WIDTH, HEIGHT)
    local title = ui.CreateText(panel, "GameFontNormal", "LEFT", LEFT, 24, 18)
    local day = ui.CreateText(panel, "GameFontHighlightSmall", "RIGHT", CONTENT_WIDTH - LEFT, 24)
    local _, content, scroll = ui.CreateScrollArea(panel, HEAD_HEIGHT, CONTENT_WIDTH,
        HEIGHT - HEAD_HEIGHT - FOOT_HEIGHT)
    local texts = ui.CreateTextList(content)

    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", LEFT, -(HEIGHT - FOOT_HEIGHT + 1))
    line:SetSize(CONTENT_WIDTH - 2 * LEFT, 1)
    ns.SetTone(line, "raise", 0.12, true)
    ui.CreateCaption(panel, "GameFontHighlightSmall", "LEFT", LEFT, HEIGHT - 20, "muted", L["Show after an update"])
    local ShowChoice = ui.CreateChoice(panel, CONTENT_WIDTH - LEFT, HEIGHT - 20, 22, ns.CHANGELOG_CHOICES,
        ns.GetChangelogChoice, function(key)
            ns.SetChangelogChoice(key)
            Update()
        end, true)

    local shown -- the release whose texts are scrolled
    Update = function()
        local release = ns.CHANGELOG[open]
        for _, ShowRow in ipairs(rows) do
            ShowRow()
        end
        title:SetText(ns.COLORS.heading:format(L["Version "] .. release.version))
        day:SetText(ns.COLORS.muted:format(FormatDay(release.date)))
        texts.Begin()
        local y = 4
        for _, kind in ipairs(ns.CHANGE_KINDS) do
            local changes = release[kind.key]
            if changes then
                y = y + texts.Add(GameFontNormal, ns.COLORS.label:format(kind.label), LEFT, y, WIDTH) + 6
                for _, change in ipairs(changes) do
                    texts.AddDot(LEFT + 6, y + 7)
                    y = y + texts.Add(GameFontHighlight, change, LEFT + INDENT + 2, y, WIDTH - INDENT) + 5
                end
                y = y + 8
            end
        end
        if release.note then
            y = y + texts.Add(GameFontHighlight, release.note, LEFT, y, WIDTH) + 8
        end
        texts.End()
        scroll.SetHeight(y)
        if shown ~= release then
            shown = release
            scroll.ScrollTo(0)
        end
        ShowChoice()
    end
    return { Update = function()
        ns.SetChangelogSeen()
        Update()
    end, hasNoRanges = true }
end
