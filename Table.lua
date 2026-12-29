-- Lays out rows of text inside a frame and sizes the frame to fit.
--
-- A row is one of
--   { text = "...", right = "..." }           a line across the full width; right is optional and
--                                             stands at the right edge
--   { text = "...", bar = bar, right = "..." }     label and a bar that fills the line, right is inside
--                                             Without a text the bar begins at the left edge.
--                                             canShrink: a long text does not widen the frame, it ends
--                                             with "..." if there is no room
--   { text = "...", value = "...", right = "..." }  the same with text instead of a bar
--                                             Both kinds line up within their section.
--   { ..., locked = { "%s / %s", a, b, widest = "00 / 00", usual = "0 / 0" } }
--                                             instead of right: text with values the game may keep
--                                             secret. They can be shown, but not measured, so the
--                                             samples are measured. A bar ends before it.
--   { text = "...", bar = bar, barLabel = "..." }  a short bar at the right edge, its label right before it
--   { spread = { "...", "...", ... } }        texts across the full width with equal gaps; locked is possible,
--                                             too. reserve = { "00:00" } keeps room per text
--   { group = "name", cell, cell, ... }       cells in columns
--   { holder = frame, height, minWidth, Arrange = function(width) }     a frame of its own across the full
--                                             width. It moves to the table that shows it, and is hidden when none does
--   { isDivider = true, key = "..." }         a thin line between sections; with a key it has a handle
-- Rows of the same group share their column widths; a column that is empty in the whole group
-- takes no space. isHeader marks column titles. A cell is a string, nil, or a bar with text:
--   { fraction = 0 to 1, color = { r, g, b }, text = "...", gain = 0 to 1 or nil, reserved = 0 to 1 or nil }
-- regions: optional, names; ns.ui.regions then has a frame around all rows of a name, for the bubbles of Help.lua.
-- target: optional, of a row across the full width: what a click on it opens; rows with the same
-- target that follow each other are one area. targets = { [column] = target }, of a header: the
-- same for whole columns of its group.
-- gain: the newest part of the filled bar, shown in a lighter shade.
-- reserved: how far the player could fill it with what goes to something else first, shown in grey.
local _, ns = ...

local PADDING = 8
local LINE_HEIGHT = 15
local DIVIDER_HEIGHT = 9
local COLUMN_GAP = 14
local MAX_COLUMNS = 5
local BAR_MIN_WIDTH = 50
local BAR_PADDING = 4
local BAR_HEIGHT = 13
local SHORT_BAR_WIDTH = 110
local AREA_MARGIN = 4 -- around what can be clicked
local NAME_WIDTH = 120 -- of a text that can shrink: up to here it may widen the frame
local BAR_GAP = 8 -- between a label and a bar that fills the line

local function CreateCell(frame)
    local cell = {
        text = ns.CreateFontString(frame, "GameFontHighlightSmall"),
        fill = frame:CreateTexture(nil, "ARTWORK", nil, 2),
        gain = frame:CreateTexture(nil, "ARTWORK", nil, 3),
    }
    -- The bars of the dashboard, but without a frame of their own: it would cover the text at the right edge.
    cell.track, cell.edge = ns.CreateBox(frame, 3, "ARTWORK", 0)
    cell.edge:ClearAllPoints()
    cell.edge:SetAllPoints(cell.track)
    cell.fill:SetPoint("LEFT", cell.track, "LEFT", 1, 0) -- one pixel inside the track
    cell.reserved = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    cell.reserved:SetPoint("LEFT", cell.fill, "LEFT")
    cell.gain:SetPoint("RIGHT", cell.fill, "RIGHT")
    return cell
end

-- Digits differ in width, so every text is measured with zeros: the frame only changes its size when a number
-- gets longer, not with every second of a clock.
local function GetStableWidth(text, content)
    local sample = content:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if sample:find("|", 1, true) then
        return text:GetStringWidth() -- with a picture
    end
    text:SetText((sample:gsub("%d", "0")))
    local width = text:GetStringWidth()
    text:SetText(content)
    return math.max(width, text:GetStringWidth())
end

-- Shows the content and returns its width. opacity: of a bar. Bars get their final size once the column is known.
local function FillCell(cell, content, color, opacity)
    local isBar = type(content) == "table"
    cell.text:SetWidth(0) -- it may have been cut to a width
    cell.track:SetShown(isBar)
    cell.edge:SetShown(isBar)
    cell.fill:SetShown(isBar and content.fraction > 0)
    cell.reserved:SetShown(isBar and content.reserved ~= nil)
    cell.gain:SetShown(isBar and content.fraction > 0 and (content.gain or 0) > 0)
    if isBar then
        cell.text:SetText(content.text)
        ns.PaintTrack(cell.track, cell.edge, opacity)
        ns.PaintBar(cell.fill, content.color, 0, opacity)
        ns.PaintBar(cell.reserved, ns.style.reserved, 0, opacity)
        ns.PaintBar(cell.gain, content.color, ns.RANGE_SHADE, opacity)
        cell.width = GetStableWidth(cell.text, content.text)
        return math.max(BAR_MIN_WIDTH, cell.width + 2 * BAR_PADDING)
    end
    cell.text:SetText(content and color and color:format(content) or content or "")
    cell.width = content and GetStableWidth(cell.text, cell.text:GetText() or "") or 0
    return cell.width
end

local function PlaceBar(cell, bar, x, y, width)
    cell.text:ClearAllPoints()
    cell.text:SetPoint("TOPLEFT", x + BAR_PADDING, y)
    cell.track:ClearAllPoints()
    cell.track:SetPoint("TOPLEFT", x, y + 1)
    cell.track:SetSize(width, BAR_HEIGHT)
    width = width - 2
    local filled = math.max(1, width * math.min(1, bar.fraction))
    cell.fill:SetSize(filled, BAR_HEIGHT - 2)
    cell.reserved:SetSize(math.max(1, width * (bar.reserved or 0)), BAR_HEIGHT - 2)
    -- After a rank up more was gained than the new bar holds.
    cell.gain:SetSize(math.max(1, math.min(filled, width * (bar.gain or 0))), BAR_HEIGHT - 2)
end

local function GetShortBarWidth(cell)
    return math.max(SHORT_BAR_WIDTH, cell.width + 2 * BAR_PADDING)
end

-- Where the bars of a section begin. Without labels they fill the whole line.
local function GetBarOffset(labelWidth)
    return labelWidth > 0 and labelWidth + BAR_GAP or 0
end

-- The first text starts at the left edge, the last one ends at the right edge or before the locked text.
-- lockedWidth: its usual width, or nil.
local function SpreadTexts(line, count, y, width, lockedWidth)
    local free = width - (lockedWidth or 0)
    local gaps = count - (lockedWidth and 0 or 1)
    for column = 1, count do
        free = free - line[column].width
    end
    local x = PADDING
    for column = 1, count do
        local text = line[column].text
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", x, y)
        x = x + line[column].width + free / math.max(1, gaps)
    end
end

-- Progress towards a next step always looks the same: a bar with short numbers inside.
-- gained: optional, how much of the amount is new.
function ns.CreateBar(amount, needed, color, gained)
    return {
        gain = needed > 0 and (gained or 0) / needed or nil,
        fraction = needed > 0 and amount / needed or 1,
        text = ("%s / %s"):format(ns.FormatShort(amount), ns.FormatShort(needed)),
        color = color,
    }
end

-- Returns a function that shows a list of rows in the frame, at least minWidth wide.
-- top: space above the rows, for a title bar. getOpacity: optional, returns 0 to 1 for the bars; texts always stay.
-- createArea(getTarget): optional, returns a button to lay over what has a target; getTarget() is the current one.
-- createHandle(getKey): optional, returns a button for a dividing line and decides when it is visible.
-- getKey() is the key of its row, nil while the line has none.
function ns.CreateTable(frame, top, getOpacity, createArea, createHandle)
    top = top or 0
    local lines, dividers, lockedTexts, handles = {}, {}, {}, {}
    local holders = {} -- frames of the rows shown last
    local lastWidth
    local areas = {} -- { button, target }
    local ruler = ns.CreateFontString(frame, "GameFontHighlightSmall")
    ruler:SetShown(false)

    local function Measure(sample)
        ruler:SetText(sample)
        return ruler:GetStringWidth()
    end

    -- Space for the locked text of a row, 0 without one.
    local function GetLockedWidth(row, sample)
        return row.locked and Measure(row.locked[sample]) + BAR_PADDING or 0
    end

    local function GetLine(index)
        local line = lines[index]
        if not line then
            line = {}
            for column = 1, MAX_COLUMNS do
                line[column] = CreateCell(frame)
            end
            lines[index] = line
        end
        return line
    end

    local function ShowDivider(index, y, key)
        local divider = dividers[index]
        if not divider then
            divider = frame:CreateTexture(nil, "ARTWORK")
            ns.SetTone(divider, "raise", 0.1, true)
            divider:SetHeight(1)
            dividers[index] = divider
        end
        divider:ClearAllPoints()
        divider:SetPoint("TOPLEFT", PADDING, y)
        divider:SetPoint("TOPRIGHT", -PADDING, y)
        divider:SetShown(true)
        if createHandle and not handles[index] then
            handles[index] = { button = createHandle(function() return handles[index].key end) }
            handles[index].button:SetPoint("CENTER", divider, "CENTER")
        end
        if handles[index] then
            handles[index].key = key
        end
    end

    -- These texts are never used for anything else: the game may treat a text that once held a secret
    -- value as secret from then on, and measuring it would fail.
    local function ShowLocked(index, content, y)
        local text = lockedTexts[index]
        if not text then
            text = ns.CreateFontString(frame, "GameFontHighlightSmall")
            lockedTexts[index] = text
        end
        text:ClearAllPoints()
        text:SetPoint("TOPRIGHT", -PADDING - BAR_PADDING, y)
        text:SetFormattedText(unpack(content))
        text:SetShown(true)
    end

    -- list: { target, x, y, width or nil for the full width, height }
    local function ShowAreas(list, fullWidth)
        for index, info in ipairs(list) do
            local area = areas[index]
            if not area then
                area = {}
                areas[index] = area
                area.button = createArea(function() return area.target end)
            end
            area.target = info.target
            area.button:ClearAllPoints()
            area.button:SetPoint("TOPLEFT", info.x - AREA_MARGIN, info.y + 2)
            area.button:SetSize((info.width or fullWidth) + 2 * AREA_MARGIN, info.height)
            area.button:SetShown(true)
        end
        for index = #list + 1, #areas do
            areas[index].button:SetShown(false)
        end
    end

    local regions = {} -- by name
    local function ShowRegions(rows, tops, width)
        local places = {}
        for index, row in ipairs(rows) do
            for _, name in ipairs(row.regions or {}) do
                local bottom = tops[index] - (row.height or LINE_HEIGHT)
                places[name] = { places[name] and places[name][1] or tops[index], bottom }
            end
        end
        for name, place in pairs(places) do
            regions[name] = regions[name] or CreateFrame("Frame", nil, frame)
            regions[name]:ClearAllPoints()
            regions[name]:SetPoint("TOPLEFT", PADDING, place[1])
            regions[name]:SetSize(width, place[1] - place[2])
            ns.ui.regions[name] = regions[name]
        end
        for name, region in pairs(regions) do
            region:SetShown(places[name] ~= nil)
        end
    end

    return function(rows, minWidth)
        local groups = {}
        local section, labelWidths = 1, { 0 } -- per section: of rows with a bar or value across the line
        local sections = {} -- section of each row
        local width = (minWidth or 0) - 2 * PADDING
        for index, row in ipairs(rows) do
            local line = GetLine(index)
            if row.isDivider then
                section = section + 1
                labelWidths[section] = 0
            end
            sections[index] = section
            width = math.max(width, row.minWidth or 0)
            local widths = row.group and groups[row.group]
            if row.group and not widths then
                widths = {}
                groups[row.group] = widths
            end
            local fullWidth = 0
            for column = 1, MAX_COLUMNS do
                local content = row[column]
                if not row.group then
                    content = nil
                    if row.spread then
                        content = row.spread[column]
                    elseif column == 1 then
                        content = row.text
                    elseif column == 2 then
                        content = row.bar or row.value or row.right
                    elseif column == 3 and (row.bar or row.value) then
                        content = row.barLabel or row.right
                    end
                end
                local color
                if row.isHeader then
                    color = ns.COLORS.heading
                elseif row.group and column == 1 then
                    color = ns.COLORS.label
                end
                local cellWidth = FillCell(line[column], content, color, getOpacity and getOpacity())
                if row.reserve and row.reserve[column] and content then
                    cellWidth = math.max(cellWidth, Measure(row.reserve[column]))
                    line[column].width = cellWidth
                end
                if column == 1 and row.canShrink then
                    cellWidth = math.min(cellWidth, NAME_WIDTH)
                end
                if column == 1 and (row.bar or row.value) and not row.barLabel then
                    labelWidths[section] = math.max(labelWidths[section], cellWidth)
                end
                if not row.group then
                    fullWidth = fullWidth + cellWidth + (cellWidth > 0 and column > 1 and COLUMN_GAP or 0)
                    local lockedWidth = row.spread and GetLockedWidth(row, "widest") or 0
                    width = math.max(width, fullWidth + lockedWidth + (lockedWidth > 0 and COLUMN_GAP or 0))
                else
                    widths[column] = math.max(widths[column] or 0, cellWidth)
                end
            end
        end
        for index, row in ipairs(rows) do
            local line = lines[index]
            if row.barLabel then
                width = math.max(width, line[1].width + COLUMN_GAP + line[3].width
                    + BAR_GAP + GetShortBarWidth(line[2]))
            elseif row.bar or row.value then
                width = math.max(width, GetBarOffset(labelWidths[sections[index]]) + line[2].width
                    + COLUMN_GAP + line[3].width + GetLockedWidth(row, "widest")
                    + 2 * BAR_PADDING)
            end
        end
        for index = #rows + 1, #lines do
            for column = 1, MAX_COLUMNS do
                FillCell(lines[index][column], nil)
            end
        end

        local y = -top - PADDING
        local dividerCount, lockedCount = 0, 0
        local fullRows = {} -- need the final width
        local tops = {} -- of each row
        local targets, groupSizes = {}, {}
        for _, row in ipairs(rows) do
            if row.group then
                groupSizes[row.group] = (groupSizes[row.group] or 0) + 1
            end
        end
        for index, row in ipairs(rows) do
            local x = PADDING
            tops[index] = y
            if row.isDivider then
                dividerCount = dividerCount + 1
                ShowDivider(dividerCount, y - math.floor(DIVIDER_HEIGHT / 2) + 1, row.key)
            elseif row.bar or row.value or row.right or row.spread then
                fullRows[index] = y
            end
            if row.locked then
                lockedCount = lockedCount + 1
                ShowLocked(lockedCount, row.locked, y)
            end
            local last = targets[#targets]
            if row.target and last and last.target == row.target and last.lastRow == index - 1 then
                last.lastRow, last.height = index, last.height + LINE_HEIGHT
            elseif row.target then
                targets[#targets + 1] = {
                    target = row.target, x = PADDING, y = y, height = LINE_HEIGHT, lastRow = index,
                }
            end
            for column = 1, MAX_COLUMNS do
                local cell = lines[index][column]
                local content = row[column]
                local columnWidth = row.group and groups[row.group][column] or 0
                if type(content) == "table" then
                    PlaceBar(cell, content, x, y, columnWidth)
                else
                    cell.text:ClearAllPoints()
                    cell.text:SetPoint("TOPLEFT", x, y)
                end
                if row.targets and row.targets[column] then
                    targets[#targets + 1] = {
                        target = row.targets[column], x = x, y = y, width = columnWidth,
                        height = groupSizes[row.group] * LINE_HEIGHT,
                    }
                end
                if columnWidth > 0 then
                    x = x + columnWidth + COLUMN_GAP
                end
            end
            width = math.max(width, x - PADDING - COLUMN_GAP)
            if row.holder then
                row.holder:SetParent(frame)
                row.holder:ClearAllPoints()
                row.holder:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, y)
            end
            y = y - (row.isDivider and DIVIDER_HEIGHT or row.height or LINE_HEIGHT)
        end
        if createArea and lastWidth and ns.IsLayoutFrozen() then
            width = lastWidth
        end
        lastWidth = width
        -- Texts that can shrink get what the rest of their section leaves.
        local room, longest = {}, {}
        for index, row in ipairs(rows) do
            if row.canShrink then
                local key, line = sections[index], lines[index]
                local free = width - BAR_GAP - line[2].width - COLUMN_GAP - line[3].width - 2 * BAR_PADDING
                room[key] = math.min(room[key] or free, free)
                longest[key] = math.max(longest[key] or 0, line[1].width)
            end
        end
        for key, free in pairs(room) do
            labelWidths[key] = math.max(labelWidths[key], math.min(longest[key], free))
        end
        for index, row in ipairs(rows) do
            local cell = lines[index][1]
            if row.canShrink and cell.width > labelWidths[sections[index]] then
                cell.text:SetWordWrap(false)
                cell.text:SetJustifyH("LEFT")
                cell.text:SetWidth(labelWidths[sections[index]])
            end
        end
        for index, rowY in pairs(fullRows) do
            local bar, value = rows[index].bar, rows[index].value
            if rows[index].spread then
                SpreadTexts(lines[index], #rows[index].spread, rowY, width,
                    rows[index].locked and GetLockedWidth(rows[index], "usual"))
            else
                local right = lines[index][(bar or value) and 3 or 2]
                local offset = GetBarOffset(labelWidths[sections[index]])
                local rightEdge = PADDING + width - ((bar or value) and BAR_PADDING or 0)
                if rows[index].barLabel then
                    local barWidth = GetShortBarWidth(lines[index][2])
                    PlaceBar(lines[index][2], bar, PADDING + width - barWidth, rowY, barWidth)
                    rightEdge = PADDING + width - barWidth - BAR_GAP
                elseif bar then
                    PlaceBar(lines[index][2], bar, PADDING + offset, rowY,
                        width - offset - GetLockedWidth(rows[index], "widest"))
                elseif value then
                    lines[index][2].text:SetPoint("TOPLEFT", PADDING + offset + BAR_PADDING, rowY)
                end
                right.text:ClearAllPoints()
                right.text:SetPoint("TOPLEFT", rightEdge - right.text:GetStringWidth(), rowY)
            end
        end
        local old = holders
        holders = {}
        for _, row in ipairs(rows) do
            if row.holder then
                holders[row.holder] = true
                row.holder:SetSize(width, row.height)
                row.Arrange(width)
                row.holder:SetShown(true)
            end
        end
        for holder in pairs(old) do
            if not holders[holder] and holder:GetParent() == frame then -- another table may have it now
                holder:SetShown(false)
            end
        end
        for index = lockedCount + 1, #lockedTexts do
            lockedTexts[index]:SetShown(false)
        end
        for index = dividerCount + 1, #dividers do
            dividers[index]:SetShown(false)
            if handles[index] then
                handles[index].key = nil
                handles[index].button:SetShown(false)
            end
        end
        if createArea then
            ShowAreas(targets, width)
        end
        ShowRegions(rows, tops, width)
        frame:SetSize(width + 2 * PADDING, #rows > 0 and PADDING - y or top + 1)
    end
end

-- Adds one column per battleground to the rows: a header, then what add() receives.
-- title: optional heading above the row labels.
-- add(label, getCell) calls getCell(bg) for each battleground.
function ns.CreateBattlegroundRows(rows, title)
    local hasHeader = false
    return function(label, getCell)
        local row = { label, group = "battlegrounds" }
        for index, bg in ipairs(ns.BATTLEGROUNDS) do
            row[index + 1] = getCell(bg)
        end
        if not hasHeader then
            hasHeader = true
            local header = { title or "", group = "battlegrounds", isHeader = true, targets = {} }
            for index, bg in ipairs(ns.BATTLEGROUNDS) do
                header[index + 1] = bg.key:upper()
                header.targets[index + 1] = bg
            end
            rows[#rows + 1] = header
        end
        rows[#rows + 1] = row
    end
end
