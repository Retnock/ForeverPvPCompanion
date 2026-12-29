-- The page "Gear" of the dashboard: all PvP items of a category, filtered by what
-- they cost and grouped by slot, vendor, rank or status; on the right the selected item.
-- Positions are measured from the top left corner of a frame or panel; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui

local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local GetCheck = ui.GetCheck
local MARGIN, GAP = 18, 8
local BAR_Y, TOP, HEIGHT = 103, 122, 440
local SEARCH_HEIGHT = 30 -- the search field stands above the details
local DETAILS_HEIGHT = HEIGHT - SEARCH_HEIGHT
local LIST_WIDTH = 548
local DETAILS_WIDTH = 784 - LIST_WIDTH - GAP

local QUALITIES, FormatName = ns.ITEM_QUALITIES, ns.FormatItemName
local CATEGORIES = { { key = "all", label = "All" } }
ns.Localize(CATEGORIES)
for _, group in ipairs(ns.GEAR_GROUPS) do
    CATEGORIES[#CATEGORIES + 1] = group
end
local GROUPINGS = {
    { key = "slot", label = "Slot" }, { key = "vendor", label = "Vendor" }, { key = "rank", label = "Rank" },
    { key = "status", label = "Status", note = "What you can buy now, what is missing, and what you own." },
}
ns.Localize(GROUPINGS)

local ALL_CLASSES = "ALL"
local CLASSES = { { key = ALL_CLASSES, label = "All classes" } }
ns.Localize(CLASSES)
for _, info in ipairs(ns.GEAR_CLASSES) do
    CLASSES[#CLASSES + 1] = info
end

local category, grouping = "armor", "slot"
local currency -- key of ns.CURRENCIES, only what costs it is shown; nil: everything
local class, set -- class: nil for all; set: one of ns.GEAR_SETS, nil for all classes
local selected -- an item
local offset = 0 -- rows scrolled past in the list
local query = "" -- what is searched for, only for the chosen class; not saved
local before = {} -- category and currency from before the search, which begins with all of them
local searchItems, searchTexts -- kept while searching, see GetSearchItems
local searchClosed = {} -- groups of the hits that the player has closed
local Update

local function Select(item)
    selected = item
    C_Item.RequestLoadItemDataByID(item.id) -- its link is needed for "Try on"
    Update()
end

-- Icons ----------------------------------------------------------------------------------------

-- Consumables are bought again and again, so they never count as owned.
local function HasItem(item)
    return item.group ~= "consumables" and ns.IsItemOwned(item)
end

-- The place of an item among the goals, or nil.
local function GetGoalNumber(item)
    return select(2, ns.HasGoal(ns.GetGoalKey(ns.CreateItemGoal(item))))
end

local function GetStatus(item)
    if HasItem(item) then
        return "owned"
    elseif not class and not select(2, ns.GetItemClasses(item)) then
        return "class"
    end
    local isAllowed, isAffordable = ns.CanBuy(item)
    return isAffordable and "ready" or isAllowed and "currency" or "requirement"
end

-- Whether the player can buy it right now, whatever class is chosen on the page.
local function IsReady(item)
    return GetStatus(item) == "ready" and select(2, ns.GetItemClasses(item))
end

local function ShowItemTooltip(owner, item)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(FormatName(item) .. (HasItem(item) and " " .. GetCheck(true) or ""))
    GameTooltip:AddLine(ns.FormatRequirement(item, true) or "", 0.6, 0.59, 0.65)
    GameTooltip:AddLine(ns.FormatPrice(item), 1, 1, 1)
    if IsReady(item) then
        GameTooltip:AddLine(ui.COINS .. " " .. ui.GREEN:format(L["Ready to buy"]))
    end
    local goal = GetGoalNumber(item)
    if goal then
        GameTooltip:AddLine(ns.COLORS.heading:format(L["Goal "] .. goal))
    end
    GameTooltip:Show()
end

-- Shift-click links the item in the chat, Ctrl-click tries it on, as everywhere in the game.
local function ClickItem(item)
    if IsModifiedClick() then
        HandleModifiedItemClick(ns.GetItemLink(item))
    else
        Select(item)
    end
end

local SAMPLE_SIZE = 11 -- of the sign that is explained below the list

-- A violet label with the number of the goal at the top left of an icon. Returns a function that takes it, or
-- nil, and the frame.
local function CreateGoalSign(button, size)
    local sign = CreateFrame("Frame", nil, button) -- a frame, to lie above the border of the icon
    sign:SetPoint("TOPLEFT", -3, 3)
    local fill, edge = ns.CreateBox(sign, 3, "ARTWORK", 0)
    ns.SetTone(fill, "selected")
    ns.SetTone(edge, "raise", 0.45)
    local text = ns.CreateFontString(sign, "GameFontHighlightSmall")
    ns.SetNumberFont(text, size * 0.8)
    ns.SetBrightness(text, 1, true)
    text:SetPoint("CENTER", 0.5, 0)
    return function(number)
        sign:SetShown(number ~= nil)
        sign:SetSize(number and number > 9 and size * 1.4 or size, size)
        text:SetText(number and tostring(number) or "")
    end, sign
end

-- y: middle. Returns a function that shows an item, or nothing without one. Missing items are grey.
local function CreateItemIcon(parent, x, y, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local fill, edge = ns.CreateBox(button, 3, "OVERLAY", 0)
    ns.SetTone(fill, "raise", 0)
    local function CreateSign(file)
        local sign = button:CreateTexture(nil, "OVERLAY", nil, 2)
        sign:SetTexture(MEDIA .. file)
        sign:SetSize(math.max(12, size * 0.5), math.max(12, size * 0.5))
        sign:SetPoint("BOTTOMRIGHT", 3, -3)
        return sign
    end
    local coins, tick = CreateSign("Coins"), CreateSign("Tick") -- can be bought now, or is owned
    local ShowGoal = CreateGoalSign(button, math.max(11, math.floor(size * 0.4)))
    ns.AddHover(button, 3)
    local item
    button:SetScript("OnClick", function() ClickItem(item) end)
    button:SetScript("OnEnter", function() ShowItemTooltip(button, item) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return function(shown)
        item = shown
        button:SetShown(item ~= nil)
        if item then
            local isOwned = ns.IsItemOwned(item)
            local brightness, color = isOwned and 1 or 0.6, QUALITIES[item.quality].border
            icon:SetTexture(C_Item.GetItemIconByID(item.id))
            icon:SetDesaturated(not isOwned)
            icon:SetVertexColor(brightness, brightness, brightness)
            edge:SetVertexColor(color[1], color[2], color[3], isOwned and 1 or 0.6)
            coins:SetShown(IsReady(item))
            tick:SetShown(HasItem(item))
            ShowGoal(GetGoalNumber(item))
        end
    end, button
end

-- An icon and the text next to it are one button. It covers the icon, which leaves the mouse to it.
-- y: middle. Returns a function that sets the item.
local function CreateItemArea(parent, icon, x, y, width, height)
    icon:EnableMouse(false)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    ns.AddHover(button, 3)
    local item
    button:SetScript("OnClick", function() ClickItem(item) end)
    button:SetScript("OnEnter", function() ShowItemTooltip(button, item) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return function(shown)
        item = shown
    end
end

-- Icons side by side. Returns a function that shows a list of items and returns how many it shows.
local function CreateIconRow(parent, x, y, size, count)
    local icons = {}
    for index = 1, count do
        icons[index] = CreateItemIcon(parent, x + (index - 1) * (size + 3), y, size)
    end
    return function(items)
        for index, Show in ipairs(icons) do
            Show(items[index])
        end
        return math.min(#items, count)
    end
end

local function CreateView(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    return view
end

-- Armor by slot: the set in a frame, other items next to it ------------------------------------

local HEADER_Y = 45 -- of the column titles, below the currencies
local ARMOR_TOP, ARMOR_ROW = 71, 30
local SET_LEFT, SET_WIDTH = 84, 322
local OTHER_LEFT = SET_LEFT + SET_WIDTH + 10
local ARMOR_ICON = 24
local LOWER_GAP = 8 -- between the set and the slots without one
local LOWER_SLOTS = 4

-- The set chosen last, remembered for each character and class; before that the one with the most pieces owned.
local function ChooseSet()
    local most
    set = nil
    if not class then
        return
    end
    for _, candidate in ipairs(ns.GetGearSets(class)) do
        local owned = candidate.name == (ns.char.gearSets or {})[class] and math.huge or 0
        for _, piece in ipairs(ns.GetSetPieces(candidate)) do
            owned = owned + (ns.IsItemOwned(piece.blue) and 1 or 0)
        end
        if not most or owned > most then
            set, most = candidate, owned
        end
    end
end

local function GetItemsBySlot()
    local bySlot = {}
    for _, item in ipairs(ns.GetGearItems(class, "armor")) do
        bySlot[item.slot] = bySlot[item.slot] or {}
        table.insert(bySlot[item.slot], item)
    end
    return bySlot
end

-- What the pieces the player does not own yet cost together: by currency, and how many there are.
-- quality: "blue" for the pieces themselves, "epic" for the upgrades.
local function GetMissingCosts(pieces, quality, sums)
    local count = 0
    for _, piece in ipairs(pieces) do
        if not ns.IsItemOwned(piece[quality]) then
            count = count + 1
            for _, cost in ipairs(ns.GetCosts(piece[quality])) do
                sums[cost.key] = (sums[cost.key] or 0) + cost.amount
            end
        end
    end
    return count
end

local function AddSetTooltip()
    ui.SetTooltipTitle(L["%s   Still missing"]:format(L[set.name]))
    local pieces, all = ns.GetSetPieces(set), {}
    local function AddCosts(label, sums, showsOwned)
        for _, info in ipairs(ns.CURRENCIES) do
            local amount = sums[info.key]
            if amount then
                local bg = ns.GetBattlegroundByKey(info.key)
                local text = ns.Format(amount) .. (bg and L[" %s marks"]:format(bg.key:upper()) or L[" Honor"])
                if showsOwned then
                    text = text .. ns.COLORS.muted:format(L["  (you: %s)"]:format(
                        ns.Format(ns.GetCurrency(info.key))))
                end
                ui.AddTooltipValue(label, text)
                label = " "
            end
        end
    end
    local missing = 0
    for _, part in ipairs({ { "blue", L["%d blue piece"], L["%d blue pieces"] },
        { "epic", L["%d upgrade"], L["%d upgrades"] } }) do
        local sums = {}
        local count = GetMissingCosts(pieces, part[1], sums)
        GetMissingCosts(pieces, part[1], all)
        missing = missing + count
        AddCosts(L[part[count == 1 and 2 or 3]]:format(count), sums)
    end
    if missing == 0 then
        GameTooltip:AddLine(L["Nothing, the set is complete."], 1, 1, 1)
        return
    end
    GameTooltip:AddLine(" ")
    AddCosts(L["Together"], all, true)
end

local function CreateArmorView(page, parent)
    local view = CreateView(parent)
    ui.CreateCaption(view, "GameFontHighlightSmall", "LEFT", 14, HEADER_Y, "heading", L["Slot"])
    ui.CreateCaption(view, "GameFontHighlightSmall", "LEFT", OTHER_LEFT, HEADER_Y, "heading", L["Other PvP items"])

    local box = CreateFrame("Frame", nil, view)
    box:SetFrameLevel(view:GetFrameLevel()) -- its surface stays behind the texts
    box:SetPoint("TOPLEFT", SET_LEFT, 14 - HEADER_Y)
    ui.regions["gear.set"] = box
    box:SetSize(SET_WIDTH, ARMOR_TOP + 14 - HEADER_Y + (ns.SET_SIZE - 0.5) * ARMOR_ROW + 3)
    local fill, edge = ns.CreateBox(box, 5, "BACKGROUND", 0)
    ns.SetTone(fill, "well", 0.18)
    ns.Paint(function(style)
        edge:SetVertexColor(style.ornament[1], style.ornament[2], style.ornament[3], 0.75)
    end)
    ui.CreateCaption(view, "GameFontHighlightSmall", "LEFT", SET_LEFT + 12, HEADER_Y, "label", L["PvP set"])
    local ShowSet = ui.CreateDropdown(page, view, SET_LEFT + 176, HEADER_Y, 114,
        function()
            local choices = {}
            for index, candidate in ipairs(ns.GetGearSets(class)) do
                choices[index] = { key = candidate.name, label = L[candidate.name] }
            end
            return choices
        end,
        function() return set and set.name end,
        function(name)
            ns.char.gearSets = ns.char.gearSets or {}
            ns.char.gearSets[class] = name
            ChooseSet()
            selected = nil
            Update()
        end)
    local counts = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", SET_LEFT + SET_WIDTH - 12, HEADER_Y)
    local countsArea = CreateFrame("Frame", nil, view)
    countsArea:SetPoint("RIGHT", view, "TOPLEFT", SET_LEFT + SET_WIDTH - 6, -HEADER_Y)
    countsArea:SetSize(84, 20)
    ui.SetTooltip(countsArea, AddSetTooltip)

    local rows = {}
    for index = 1, ns.SET_SIZE + LOWER_SLOTS do
        local slot = ns.GEAR_SLOTS[index]
        local isSet = index <= ns.SET_SIZE
        local y = ARMOR_TOP + (index - 1) * ARMOR_ROW + (isSet and 0 or LOWER_GAP)
        local row = { slot = slot.key, ShowSelection = ui.CreateSelection(view, y, LIST_WIDTH - 12, ARMOR_ROW - 2) }
        ui.CreateCaption(view, "GameFontHighlightSmall", "LEFT", 14, y, "label", slot.label)
        if isSet then
            local blueIcon, epicIcon
            row.ShowBlue, blueIcon = CreateItemIcon(view, SET_LEFT + 10, y, ARMOR_ICON)
            row.name = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", SET_LEFT + 42, y)
            row.SetBlueItem = CreateItemArea(view, blueIcon, SET_LEFT + 7, y, 201, ARMOR_ROW - 2)
            local arrow = view:CreateTexture(nil, "ARTWORK")
            arrow:SetTexture(MEDIA .. "Arrow")
            arrow:SetSize(9, 9)
            arrow:SetRotation(math.pi / 2) -- to the right
            arrow:SetPoint("CENTER", view, "TOPLEFT", SET_LEFT + 219, -y)
            arrow:SetVertexColor(0.6, 0.59, 0.65)
            row.ShowEpic, epicIcon = CreateItemIcon(view, SET_LEFT + 234, y, ARMOR_ICON)
            row.SetEpicItem = CreateItemArea(view, epicIcon, SET_LEFT + 231, y, 87, ARMOR_ROW - 2)
            row.rank = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", SET_LEFT + 266, y)
        end
        row.ShowOthers = CreateIconRow(view, isSet and OTHER_LEFT or SET_LEFT + 10, y, ARMOR_ICON, isSet and 4 or 14)
        rows[index] = row
    end

    return view, function()
        ShowSet()
        local pieces = ns.GetSetPieces(set)
        local bySlot = GetItemsBySlot()
        local blue, epic = 0, 0
        for index, row in ipairs(rows) do
            local piece = pieces[index]
            row.ShowSelection(selected.slot == row.slot, index % 2 == 0)
            if piece then
                local isOwned = ns.IsItemOwned(piece.blue)
                blue = blue + (isOwned and 1 or 0)
                epic = epic + (ns.IsItemOwned(piece.epic) and 1 or 0)
                row.ShowBlue(piece.blue)
                row.ShowEpic(piece.epic)
                row.SetBlueItem(piece.blue)
                row.SetEpicItem(piece.epic)
                row.name:SetText(FormatName(piece.blue))
                row.rank:SetText(ns.COLORS.muted:format(L["Rank "] .. piece.epic.rank))
            end
            row.ShowOthers(bySlot[row.slot] or {})
        end
        counts:SetText(QUALITIES[3].text:format(("%d / %d"):format(blue, ns.SET_SIZE)) .. "   "
            .. QUALITIES[4].text:format(("%d / %d"):format(epic, ns.SET_SIZE)))
    end
end

-- Lists by slot, vendor, rank or status --------------------------------------------------------

local LIST_TOP, LIST_ROW, LIST_ROWS = 49, 28, 14

local function HasCurrency(item, key)
    for _, cost in ipairs(ns.GetCosts(item)) do
        if cost.key == key then
            return true
        end
    end
    return false
end

-- All items of the category, pieces of the chosen set (or of all sets, for all classes) first.
-- isSearch: everything for the chosen class, with all of its sets, whatever the category is.
local function GetCategoryItems(isSearch)
    local items = {}
    if isSearch or category == "all" or category == "armor" then
        for _, shown in ipairs(set and not isSearch and { set } or ns.GetGearSets(class)) do
            for _, quality in ipairs({ "blue", "epic" }) do
                for _, piece in ipairs(ns.GetSetPieces(shown)) do
                    items[#items + 1] = piece[quality]
                end
            end
        end
    end
    for _, item in ipairs(ns.GetGearItems(class, not isSearch and category ~= "all" and category or nil)) do
        items[#items + 1] = item
    end
    return items
end

-- How well an item fits a text, as ns.FindMatch: name, kind, slot, set, rank, battleground, faction and vendor.
-- The same items are looked through many times with every letter, so the texts are put together only once.
local function GetItemTexts(item)
    local texts = searchTexts[item]
    if texts then
        return texts
    end
    local vendor = ns.GetVendor(item)
    local values = { ns.GetItemName(item), ns.GetSlotLabel(item.slot), ns.GetSlotLabel(item.slot, true), vendor.name,
        vendor.place, L[item.type], item.set and L[item.set.name], item.rank and L["Rank "] .. item.rank }
    for key in (item.sources or item.source):gmatch("%a+") do
        local bg = ns.GetBattlegroundByKey(key)
        if bg then
            table.insert(values, 1, L[bg.name])
            table.insert(values, 1, ns.GetFactionName(bg))
        end
    end
    texts = {}
    for _, value in pairs(values) do -- some may be nil
        texts[#texts + 1] = value
    end
    texts.all = ns.ToLower(table.concat(texts, "\n"))
    searchTexts[item] = texts
    return texts
end

local function GetItemMatch(item, text)
    local texts, best = GetItemTexts(item), nil
    if not texts.all:find(ns.ToLower(text), 1, true) then
        return nil
    end
    for _, value in ipairs(texts) do
        local match = ns.FindMatch(value, text)
        best = match and math.min(match, best or match) or best
    end
    return best
end

-- Everything that is searched. Forgotten with a new search or class (BeginSearch).
local function GetSearchItems()
    searchItems = searchItems or GetCategoryItems(true)
    return searchItems
end

local function BeginSearch()
    searchItems, searchTexts = nil, {}
end

local function IsInCategory(item, key)
    return key == "all" or item.group == key
end

-- The hits, the best ones first, in two lists: those where a word begins with it, and those where it is inside a word.
-- isAny: whatever they cost, isAll: in every category.
local function GetHits(isAny, isAll)
    local good, loose, ranks = {}, {}, {}
    for index, item in ipairs(GetSearchItems()) do
        local match = (isAll or IsInCategory(item, category))
            and (isAny or not currency or HasCurrency(item, currency)) and GetItemMatch(item, query)
        if match then
            table.insert(match < 3 and good or loose, item)
            ranks[item] = match * 10000 + index
        end
    end
    local function IsBetter(a, b) return ranks[a] < ranks[b] end
    table.sort(good, IsBetter)
    table.sort(loose, IsBetter)
    return good, loose
end

-- What the search suggests: sets, slots, vendors, places, factions and all items.
local function GetTerms()
    local items = {}
    for _, item in ipairs(GetSearchItems()) do
        if IsInCategory(item, category) and (not currency or HasCurrency(item, currency)) then
            items[#items + 1] = item
        end
    end
    local terms, known = {}, {}
    local function Add(label, kind)
        if known[label] then
            return
        end
        known[label] = true
        terms[#terms + 1] = { label = label, kind = kind, GetCount = function()
            local count = 0
            for _, item in ipairs(items) do
                count = count + (GetItemMatch(item, label) and 1 or 0)
            end
            return count
        end }
    end
    for _, shown in ipairs(ns.GetGearSets(class)) do Add(L[shown.name], L["Set"]) end
    for _, slot in ipairs(ns.GEAR_SLOTS) do Add(slot.label, L["Slot"]) end
    for _, bg in ipairs(ns.BATTLEGROUNDS) do Add(L[bg.name], L["Battleground"]) end
    for _, bg in ipairs(ns.BATTLEGROUNDS) do Add(ns.GetFactionName(bg), L["Faction"]) end
    for _, item in ipairs(items) do Add(ns.GetVendor(item).name, L["Vendor"]) end
    for _, item in ipairs(items) do
        for place in ns.GetVendor(item).place:gmatch("[^,]+") do
            Add((place:gsub("^%s*", ""):gsub("^" .. L["near "], "")), L["Place"])
        end
    end
    for _, item in ipairs(items) do
        local label = ns.GetItemName(item)
        if not known[label] then
            known[label] = true
            terms[#terms + 1] = { label = label, item = item, isDone = HasItem(item),
                shade = QUALITIES[item.quality].text }
        end
    end
    return terms
end

-- The items among which a currency can be chosen: those of the category or, during a search, all hits.
local function GetPricedItems()
    if query == "" then
        return GetCategoryItems()
    end
    local items, loose = GetHits(true)
    for _, item in ipairs(loose) do
        items[#items + 1] = item
    end
    return items
end

-- Those that cost the chosen currency.
local function GetItems()
    local items = {}
    for _, item in ipairs(GetCategoryItems()) do
        if not currency or HasCurrency(item, currency) then
            items[#items + 1] = item
        end
    end
    return items
end

-- Quests that take the marks of the chosen currency, except those for reputation at exalted.
local function GetQuests()
    local quests = {}
    for _, quest in ipairs(category == "all" and select(2, ns.GetBattlegroundQuests()) or {}) do
        local isUseful = quest.state ~= "locked" and (not quest.bg or ns.GetTimesToExalted(quest) ~= nil)
        for _, mark in ipairs((ns.GetQuestMarks(quest))) do
            if isUseful and mark.bg.key == currency then
                quests[#quests + 1] = quest
            end
        end
    end
    return quests
end

-- The groups of each grouping in their order, as { key, label, vendor }, and to which one an item belongs. The key also
-- remembers whether the group is closed.
local function GetGroups()
    local groups = {}
    if grouping == "slot" then
        for index, slot in ipairs(ns.GEAR_SLOTS) do
            groups[index] = { key = slot.key, label = slot.label }
        end
        return groups, function(item) return item.slot end
    elseif grouping == "vendor" then
        for index, vendor in ipairs(ns.GEAR_VENDORS) do
            local info = ns.GetVendor({ vendor = vendor.key })
            groups[index] = { key = category .. ":" .. vendor.key, label = info.name, vendor = info }
        end
        return groups, function(item) return category .. ":" .. item.vendor end
    elseif grouping == "rank" then
        for rank = 0, 14 do
            groups[rank + 1] = { key = "rank:" .. rank, label = rank == 0 and L["Rank 0"] or ns.GetRankName(rank) }
        end
        return groups, function(item) return "rank:" .. (item.rank or 0) end
    end
    return {
        { key = "status:ready", label = L["Ready to buy"] },
        { key = "quests", label = L["Turn in for reputation"] },
        { key = "status:currency", label = L["Missing currency"] },
        { key = "status:requirement", label = L["Missing rank or reputation"] },
        { key = "status:class", label = L["For other classes"] },
        { key = "status:owned", label = L["Owned"] },
    }, function(item) return "status:" .. GetStatus(item) end
end

-- What the player owns is closed at first, everything else open.
local function IsClosed(key)
    if query ~= "" then
        return searchClosed[key]
    end
    local isClosed = (ns.db.gearClosed or {})[key]
    if isClosed == nil then
        return key == "status:owned"
    end
    return isClosed
end

local function ToggleGroup(key)
    if query ~= "" then
        searchClosed[key] = not searchClosed[key]
        Update()
        return
    end
    ns.db.gearClosed = ns.db.gearClosed or {}
    ns.db.gearClosed[key] = not IsClosed(key)
    Update()
end

-- Returns rows: { heading, key, vendor, count, isClosed }, { item } or { quest }.
local function GetGroupRows(items, quests, isAll)
    local groups, GetKey = GetGroups()
    local members = { quests = {} }
    for _, item in ipairs(items) do
        local key = GetKey(item)
        members[key] = members[key] or {}
        table.insert(members[key], { item = item })
    end
    for _, quest in ipairs(quests) do
        table.insert(members.quests, { quest = quest })
    end
    if grouping ~= "status" then
        groups[#groups + 1] = { key = "quests", label = L["Turn in for reputation"] }
    end
    local rows = {}
    for _, group in ipairs(groups) do
        local list = members[group.key] or {}
        if list[1] then
            local isClosed = not isAll and IsClosed(group.key)
            rows[#rows + 1] = { heading = group.label, key = group.key, vendor = group.vendor, count = #list,
                isClosed = isClosed }
            for _, row in ipairs(isClosed and {} or list) do
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

-- The rows of the list and, during a search, the number of hits. isAll: closed groups, too.
local function GetListRows(isAll)
    if query == "" then
        return GetGroupRows(GetItems(), GetQuests(), isAll)
    end
    local good, loose = GetHits()
    local rows = GetGroupRows(good, {}, isAll)
    if loose[1] then
        rows[#rows + 1] = { note = L["Inside a word: \"%s\""]:format(query) }
        for _, row in ipairs(GetGroupRows(loose, {}, isAll)) do
            rows[#rows + 1] = row
        end
    elseif not rows[1] then
        rows[1] = { note = L["Nothing found."] }
    end
    return rows, #good + #loose
end

-- As short as its column: next to other slots, and below the heading of its slot.
local SHORT_TYPES = {
    ["Two-handed axe"] = { "2H axe", "Axe" }, ["Two-handed mace"] = { "2H mace", "Mace" },
    ["Two-handed sword"] = { "2H sword", "Sword" }, ["Held in off-hand"] = { "Off-hand", "Off-hand" },
}

-- "2H mace", "Shield", "Head"
local function GetKind(item)
    local short = SHORT_TYPES[item.type]
    if grouping == "slot" then -- the heading says the slot already
        return short and L[short[2]] or L[item.type] or ""
    end
    return short and L[short[1]] or L[item.type] or ns.GetSlotLabel(item.slot, true)
end

local function CreateListRow(view, index)
    local y = LIST_TOP + (index - 1) * LIST_ROW
    local ShowSelection = ui.CreateSelection(view, y, LIST_WIDTH - 12, LIST_ROW - 1)
    local button = CreateFrame("Button", nil, view)
    button:SetPoint("TOPLEFT", 6, -(y - LIST_ROW / 2))
    button:SetSize(LIST_WIDTH - 24, LIST_ROW)
    local ShowIcon = CreateItemIcon(view, 14, y, 20)
    local arrow = view:CreateTexture(nil, "ARTWORK") -- down: open, to the right: closed
    arrow:SetTexture(MEDIA .. "Arrow")
    arrow:SetSize(9, 9)
    arrow:SetPoint("CENTER", view, "TOPLEFT", 20, -y)
    local heading = ui.CreateText(view, "GameFontNormal", "LEFT", 31, y)
    local note = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", LIST_WIDTH - 20, y)
    local name = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", 42, y)
    local kind = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", 246, y)
    local requirement = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", 334, y)
    ns.AddHover(button, 3)
    -- The place of a vendor opens the map.
    local place = CreateFrame("Button", nil, button)
    place:SetPoint("RIGHT", view, "TOPLEFT", LIST_WIDTH - 20, -y)
    ns.AddHover(place, 3, 5)
    local item, header, quest
    ui.SetTooltip(place, function()
        ui.SetTooltipTitle(header.vendor.name)
        GameTooltip:AddLine(ns.COLORS.muted:format(L["Click to show the vendor on the map."]))
    end)
    place:SetScript("OnClick", function() ns.ShowVendorOnMap(header.vendor) end)
    button:SetScript("OnClick", function()
        if item then
            ClickItem(item)
        elseif quest then
            ns.OpenQuest(quest)
        else
            ToggleGroup(header.key)
        end
    end)
    return function(row)
        item = row and row.item
        header = row and row.heading and row
        quest = row and row.quest
        button:SetShown(row ~= nil and not row.note)
        arrow:SetShown(header and true or false)
        place:SetShown(header and header.vendor ~= nil or false)
        if header then
            local color = ns.style.ornament
            arrow:SetVertexColor(color[1], color[2], color[3], 1)
            arrow:SetRotation(header.isClosed and math.pi / 2 or 0)
        end
        ShowIcon(item)
        ShowSelection(item ~= nil and item == selected, (item or quest) ~= nil and index % 2 == 0)
        heading:SetText(header and ns.COLORS.heading:format(header.heading)
            .. (header.isClosed and ns.COLORS.muted:format("  " .. header.count) or "") or "")
        if item then
            name:SetText(ns.MarkMatch(ns.GetItemName(item), query, QUALITIES[item.quality].text))
            kind:SetText(ns.COLORS.muted:format(GetKind(item)))
            requirement:SetText(ns.FormatRequirement(item) or "")
            note:SetText(ns.FormatPrice(item))
        elseif quest then
            local marks, times = ns.GetQuestMarks(quest)
            local owned = 0
            for _, mark in ipairs(marks) do
                owned = owned + math.min(mark.owned, mark.needed)
            end
            name:SetText(quest.name)
            kind:SetText(ns.COLORS.muted:format(L["Quest"]))
            requirement:SetText(times > 0 and times .. L["x ready"]
                or ns.COLORS.muted:format(("%d / %d"):format(owned, #marks * ns.QUEST_MARKS)))
            note:SetText(quest.bg and L["%d %s marks for %d Rep"]:format(ns.QUEST_MARKS, quest.bg.key:upper(),
                ns.GetQuestReputation(quest, quest.bg)) or L["%d of each for %d Honor"]:format(ns.QUEST_MARKS,
                quest.honor))
        else
            name:SetText("")
            if row and row.note then
                heading:SetText(ns.COLORS.muted:format(row.note))
            end
            kind:SetText("")
            requirement:SetText("")
            note:SetText(header and header.vendor and ns.COLORS.muted:format(header.vendor.place) or "")
            place:SetSize(note:GetStringWidth(), LIST_ROW - 7)
        end
    end
end

local function CreateListView(_, parent)
    local view = CreateView(parent)
    local rows, content = {}, {}
    for index = 1, LIST_ROWS do
        rows[index] = CreateListRow(view, index)
    end
    local function Scroll(wanted)
        offset = wanted
        Update()
    end
    local hits = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", LIST_WIDTH - 14, 16)
    local ShowScrollBar = ui.CreateScrollBar(view, LIST_WIDTH - 13, LIST_TOP - LIST_ROW / 2, LIST_ROWS * LIST_ROW,
        LIST_ROWS,
        function() return #content end, function() return offset end, Scroll)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta) Scroll(offset - 3 * delta) end)
    return view, function()
        local count
        content, count = GetListRows()
        hits:SetText(count and count .. (count == 1 and L[" hit"] or L[" hits"]) or "")
        offset = math.max(0, math.min(offset, #content - LIST_ROWS))
        for index, Show in ipairs(rows) do
            Show(content[index + offset])
        end
        ShowScrollBar()
    end
end

-- The currencies above every view: a button for each one with what the player has, golden when its cap is near. Those
-- without items in the category cannot be clicked.
local function CreateCurrencyBar(parent)
    local last = ui.CreateCaption(parent, "GameFontHighlightSmall", "LEFT", 14, 16, "muted", L["Currency"])
    local buttons = {}
    local function AddButton(info)
        local button = CreateFrame("Button", nil, parent)
        button:SetPoint("LEFT", last, "RIGHT", #buttons == 0 and 8 or 4, 0)
        last = button
        local fill, edge = ns.CreateBox(button, 5, "BORDER", 0)
        ns.SetTone(edge, "raise", 0.12)
        local text = ns.CreateFontString(button, "GameFontHighlightSmall")
        text:SetPoint("CENTER")
        local hover = ns.AddHover(button, 5)
        local hasItems
        button:SetScript("OnClick", function()
            if hasItems then
                currency, selected, offset = info.key, nil, 0
                Update()
            end
        end)
        ui.SetTooltip(button, function()
            if not info.key then
                ui.SetTooltipTitle(L["Any currency"])
                return
            end
            local owned, cap, isNear = ns.GetCurrency(info.key)
            ui.SetTooltipTitle(info.bg and L[info.bg.name] .. L[" marks"] or info.label)
            if cap and cap > 0 then
                ui.AddTooltipValue(L["You have"], ("%s / %s"):format(ns.Format(owned), ns.Format(cap)))
            end
            if isNear then
                GameTooltip:AddLine(ns.COLORS.label:format(owned >= cap and L["cap reached"]
                    or ns.Format(cap - owned) .. L[" more until the cap"]))
            end
            GameTooltip:AddLine(ns.COLORS.muted:format(hasItems and L["Click to see what costs this."]
                or query ~= "" and L["Nothing that was found costs this."]
                    or L["Nothing in this category costs this."]))
        end)
        buttons[#buttons + 1] = function(items)
            hasItems = not info.key
            for _, item in ipairs(info.key and items or {}) do
                hasItems = hasItems or HasCurrency(item, info.key)
            end
            local isSelected = info.key == currency
            local content = (isSelected and "%s" or ns.COLORS.muted):format(info.label)
            if info.key then
                local owned, _, isNear = ns.GetCurrency(info.key)
                local amount = ns.Format(info.key == "gold" and math.floor(owned / 10000) or owned)
                content = content .. "  " .. (isNear and not isSelected and ns.COLORS.label or "%s"):format(amount)
            end
            text:SetText(content)
            text:SetAlpha(hasItems and 1 or 0.4)
            hover:SetShown(hasItems)
            button:SetSize(text:GetStringWidth() + 14, 20)
            ns.SetTone(fill, isSelected and "selected" or "well", isSelected and 1 or 0.35)
            ns.SetBrightness(text, 1, isSelected)
        end
    end
    AddButton({ label = L["Any"] })
    for _, info in ipairs(ns.CURRENCIES) do
        AddButton(info)
    end
    return function()
        local items = GetPricedItems()
        for _, Show in ipairs(buttons) do
            Show(items)
        end
    end
end

-- All items by rank: what each of the 14 ranks unlocks ---------------------------------------------------

local RANKS = 14
local RANK_TOP, RANK_ROW = 68, 26
local RANK_ICONS = 6
local RANK_LABELS = { [3] = "Cloaks", [5] = "Combat potions", [11] = "Black War mounts", [14] = "Weapons" }
ns.Localize(RANK_LABELS)

-- Returns the items of each rank and a short text for them.
local function GetRankRewards()
    local rewards, labels = {}, {}
    for rank = 1, RANKS do
        rewards[rank] = {}
    end
    for _, piece in ipairs(set and ns.GetSetPieces(set) or {}) do
        local rank = piece.epic.rank
        table.insert(rewards[rank], piece.epic)
        labels[rank] = (labels[rank] and labels[rank] .. ", " or L["Set upgrade: "])
            .. ns.ToSentence(ns.GetSlotLabel(piece.epic.slot))
    end
    for _, item in ipairs(ns.GetGearItems(class)) do
        if item.rank then
            table.insert(rewards[item.rank], item)
        end
    end
    for rank, items in ipairs(rewards) do
        labels[rank] = labels[rank] or #items > 1 and RANK_LABELS[rank] or items[1] and ns.GetItemName(items[1]) or ""
    end
    return rewards, labels
end

local function CreateRankView(_, parent)
    local view = CreateView(parent)
    ui.CreateCaption(view, "GameFontHighlightSmall", "LEFT", 14, HEADER_Y, "heading", L["Rank"])
    ui.CreateCaption(view, "GameFontHighlightSmall", "RIGHT", 240, HEADER_Y, "heading", L["Points"])
    ui.CreateCaption(view, "GameFontHighlightSmall", "LEFT", 258, HEADER_Y, "heading", L["Unlocks"])
    local cap = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", LIST_WIDTH - 14, HEADER_Y)
    local rows = {}
    for rank = 1, RANKS do
        local y = RANK_TOP + (rank - 1) * RANK_ROW
        local ShowSelection = ui.CreateSelection(view, y, LIST_WIDTH - 12, RANK_ROW - 1)
        local button = CreateFrame("Button", nil, view)
        button:SetPoint("TOPLEFT", 6, -(y - RANK_ROW / 2))
        button:SetSize(LIST_WIDTH - 12, RANK_ROW)
        local title = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", 14, y)
        local points = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", 240, y)
        local ShowBar = ns.CreateGainBar(view, 158, -y, 84, 15, "GameFontHighlightSmall")
        local ShowIcons = CreateIconRow(view, 258, y, 20, RANK_ICONS)
        local label = ui.CreateText(view, "GameFontHighlightSmall", "LEFT", 258, y)
        local check = ui.CreateText(view, "GameFontHighlightSmall", "RIGHT", LIST_WIDTH - 14, y)
        local hover = ns.AddHover(button, 3)
        local items
        button:SetScript("OnClick", function()
            if items[1] then
                Select(items[1])
            end
        end)
        rows[rank] = function(rewards, text, current, earned)
            items = rewards
            hover:SetShown(items[1] ~= nil)
            local isReached = current >= rank
            local total = C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, rank)
            local isSelected = false
            for _, item in ipairs(items) do
                isSelected = isSelected or item == selected
            end
            ShowSelection(isSelected, rank % 2 == 0)
            title:SetText((isReached and "%s" or ns.COLORS.muted):format(ns.GetRankName(rank)))
            local isNext = rank == current + 1 and earned and total
            points:SetText(isNext and "" or total and (isReached and "%s" or ns.COLORS.muted):format(ns.Format(total))
                or "")
            ShowBar(isNext and ns.CreateBar(earned, total, ns.style.rank) or nil)
            local shown = ShowIcons(items)
            label:SetPoint("LEFT", view, "TOPLEFT", 258 + shown * 23 + 4, -y)
            label:SetText(items[1] and QUALITIES[items[1].quality].text:format(text) or "")
            check:SetText(isReached and GetCheck() or "")
        end
    end
    return view, function()
        local info = ns.GetRankInfo()
        local current = info and info.renownLevel or 0
        local earned = info and ns.GetRankPoints(info)
        local rewards, labels = GetRankRewards()
        for rank, Show in ipairs(rows) do
            Show(rewards[rank], labels[rank], current, earned)
        end
        cap:SetText(info and info.currentWeekProgressiveMaxLevel
            and ns.COLORS.muted:format(L["This week up to rank "] .. info.currentWeekProgressiveMaxLevel) or "")
    end
end

-- Details --------------------------------------------------------------------------------------

local OTHER_LINES = 4
local INNER = DETAILS_WIDTH - 28
local BUTTON_Y = DETAILS_HEIGHT - 22

-- Other items for the same slot: from the set and outside of it.
local function GetAlternatives(item)
    local others = {}
    if item.group ~= "armor" then
        return others
    end
    for _, piece in ipairs(set and ns.GetSetPieces(set) or {}) do
        if piece.blue.slot == item.slot and piece.blue ~= item and piece.epic ~= item then
            others[1] = piece.blue
        end
    end
    for _, other in ipairs(ns.GetGearItems(class, "armor")) do
        if other.slot == item.slot and other ~= item then
            others[#others + 1] = other
        end
    end
    return others
end

local function CreateDetails(page)
    local panel = ui.CreatePanel(page, MARGIN + LIST_WIDTH + GAP, TOP + SEARCH_HEIGHT, DETAILS_WIDTH,
        DETAILS_HEIGHT)
    ui.regions["gear.details"] = panel
    local ShowIcon, icon = CreateItemIcon(panel, 14, 36, 42)
    icon:SetScript("OnEnter", function() -- all values of the item, in the tooltip of the game
        GameTooltip:SetOwner(icon, "ANCHOR_LEFT")
        GameTooltip:SetItemByID(selected.id)
        GameTooltip:Show()
    end)
    local name = ui.CreateText(panel, "GameFontHighlight", "TOPLEFT", 64, 13)
    name:SetWidth(DETAILS_WIDTH - 74)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(true)
    local kind = ui.CreateText(panel, "GameFontHighlightSmall", "LEFT", 14, 68)

    local status = ui.CreateText(panel, "GameFontHighlightSmall", "LEFT", 14, 85)

    local column, others = ui.CreateTextColumn(panel, 14, INNER), {}
    local LINE_HEIGHT, AddLine, AddSection = column.LINE_HEIGHT, column.AddLine, column.AddSection
    for index = 1, OTHER_LINES do
        local button = CreateFrame("Button", nil, panel)
        button:SetSize(INNER, LINE_HEIGHT)
        ns.AddHover(button, 3, 4)
        local text = ui.CreateText(button, "GameFontHighlightSmall", "LEFT", 0, LINE_HEIGHT / 2)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        others[index] = { button = button, text = text }
    end
    local map = ui.CreateTextButton(panel, 14, BUTTON_Y, L["Show on map"], function()
        ns.ShowVendorOnMap(ns.GetVendor(selected))
    end)
    local try = ui.CreateTextButton(panel, 14, BUTTON_Y, L["Try on"], function()
        DressUpLink(ns.GetItemLink(selected))
    end)
    try:ClearAllPoints()
    try:SetPoint("LEFT", map, "RIGHT", 8, 0)
    local UpdateGoalButton = ui.CreateGoalButton(panel, 14, BUTTON_Y - 28)

    return function()
        local item = selected
        ShowIcon(item)
        name:SetText(FormatName(item))
        local slot = L[item.type] or ns.GetSlotLabel(item.slot, true)
        kind:SetText(ns.COLORS.muted:format(item.itemLevel and L["%s, item level %d"]:format(slot, item.itemLevel)
            or slot))
        local isOwned = HasItem(item)
        local state = ns.IsItemUpgraded(item) and L["Upgraded"] or L["Owned"]
        local isReady = IsReady(item)
        status:SetText(isOwned and GetCheck() .. " " .. ui.GREEN:format(state)
            or isReady and ui.COINS .. " " .. ui.GREEN:format(L["Ready to buy"]) or "")

        column.Begin((isOwned or isReady) and 97 or 80)
        column.AddRequirements(ns.GetRequirements(item))
        local classes, isOwnClass = ns.GetItemClasses(item)
        if not class and classes then
            AddLine(classes .. (isOwnClass and "  " .. GetCheck() or ""))
        end
        AddSection(L["Price"])
        local costs, isSeen = ns.GetCosts(item)
        for _, cost in ipairs(costs) do
            local amount = ns.GetCurrency(cost.key)
            AddLine(cost.text .. (amount >= cost.amount and "  " .. GetCheck()
                or ns.COLORS.muted:format((L["  (you: %s)"])
                :format(cost.key == "gold" and ns.FormatMoney(amount) or ns.Format(amount)))))
        end
        if item.gold and not isSeen then
            AddLine(ns.COLORS.muted:format(L["gold before discounts"]))
        end
        AddSection(L["Vendor"])
        local vendor = ns.GetVendor(item)
        AddLine(vendor.name)
        AddLine(ns.COLORS.muted:format(vendor.place))
        local alternatives = GetAlternatives(item)
        if alternatives[1] then
            AddSection(L["Other items for this slot"])
        end
        for index, other in ipairs(others) do
            local alternative = alternatives[index]
            local isShown = alternative ~= nil and column.y + LINE_HEIGHT < BUTTON_Y - 42
            other.button:SetShown(isShown)
            if isShown then
                other.button:SetPoint("TOPLEFT", 14, -column.y)
                other.text:SetText(FormatName(alternative) .. (HasItem(alternative) and " " .. GetCheck() or ""))
                other.button:SetScript("OnClick", function() ClickItem(alternative) end)
                other.button:SetScript("OnEnter", function() ShowItemTooltip(other.button, alternative) end)
                column.y = column.y + LINE_HEIGHT
            end
        end
        column.End()
        try:SetShown(ns.CanTryOn(item))
        UpdateGoalButton(not isOwned and ns.CreateItemGoal(item) or nil)
    end
end

-- Opens the page with everything that costs a currency. key: of ns.CURRENCIES.
function ns.OpenGearCurrency(key)
    category, grouping, currency, selected, offset, query = "all", "status", key, nil, 0, ""
    ns.OpenDashboard("gear")
end

-- newCategory and newGrouping: keys of CATEGORIES and GROUPINGS.
function ns.OpenGear(newCategory, newGrouping)
    category, grouping, currency, selected, offset, query = newCategory, newGrouping, nil, nil, 0, ""
    ns.OpenDashboard("gear")
end

-- The page -------------------------------------------------------------------------------------

-- For one class, two views show everything at a glance: armor by slot with the set, and all items by rank. The rest
-- are lists.
local function GetViewKey()
    if not class or query ~= "" then
        return "list"
    elseif not currency and category == "armor" and grouping == "slot" then
        return "armor"
    end
    return not currency and category == "all" and grouping == "rank" and "rank" or "list"
end

-- What is selected when a view opens: the first item the player does not have, for ranks the next reward.
local function GetFirstItem()
    local view = GetViewKey()
    if view == "rank" then
        local info = ns.GetRankInfo()
        local rewards = GetRankRewards()
        for rank = math.min(RANKS, (info and info.renownLevel or 0) + 1), RANKS do
            if rewards[rank][1] then
                return rewards[rank][1]
            end
        end
    end
    if view == "armor" and set then
        local pieces = ns.GetSetPieces(set)
        for _, quality in ipairs({ "blue", "epic" }) do
            for _, piece in ipairs(pieces) do
                if not ns.IsItemOwned(piece[quality]) then
                    return piece[quality]
                end
            end
        end
        return pieces[1].epic
    end
    for _, row in ipairs(GetListRows(true)) do
        if row.item then
            return row.item
        end
    end
    return ns.GetGearItems(class)[1]
end

local function HasHits(key)
    for _, item in ipairs(GetSearchItems()) do
        if IsInCategory(item, key) and GetItemMatch(item, query) then
            return true
        end
    end
    return key == "all"
end

function ns.pages.gear(page)
    class = select(2, UnitClass("player"))
    ChooseSet()
    local function Change(change)
        return function(key)
            change(key)
            selected, offset = nil, 0
            Update()
        end
    end
    local ShowGrouping, groupingBox = ui.CreateChoice(page, 802 - 96 - GAP, BAR_Y, 24, GROUPINGS,
        function() return grouping end, Change(function(key) grouping = key end), true)
    local ShowCategories, categoryBox = ui.CreateChoice(page, MARGIN, BAR_Y, 24, CATEGORIES,
        function() return category end, Change(function(key) category = key end), false,
        function(key) return query == "" or HasHits(key) end)
    local ShowSearch, searchBox = ui.CreateSearchBox(page, 802, TOP + 11, DETAILS_WIDTH, L["Search all items"],
        function() return query end, function(text)
            if query == "" and text ~= "" then -- a forgotten filter must not hide anything
                BeginSearch()
                before.category, before.currency = category, currency
                category, currency = "all", nil
            elseif query ~= "" and text == "" then
                category, currency = before.category, before.currency
            end
            query, selected, offset, searchClosed = text, nil, 0, {}
            Update()
        end, GetTerms, function(term)
            query, selected, offset, searchClosed = term.label, term.item, 0, {}
            Update()
        end)
    ui.regions["gear.category"], ui.regions["gear.grouping"] = categoryBox, groupingBox
    ui.regions["gear.search"] = searchBox
    local updaters = {
        ShowGrouping, ShowCategories, ShowSearch,
        ui.CreateDropdown(page, page, 802, BAR_Y, 96, function() return CLASSES end,
            function() return class or ALL_CLASSES end,
            Change(function(key)
                class = key ~= ALL_CLASSES and key or nil
                BeginSearch()
                ChooseSet()
            end)),
    }
    local caption = ui.CreateCaption(page, "GameFontHighlightSmall", "RIGHT", 0, 0, "muted", L["Group by"])
    caption:SetPoint("RIGHT", groupingBox, "LEFT", -8, 0)

    local panel = ui.CreatePanel(page, MARGIN, TOP, LIST_WIDTH, HEIGHT)
    ui.regions["gear.list"] = panel
    local views = {}
    for key, create in pairs({ armor = CreateArmorView, list = CreateListView, rank = CreateRankView }) do
        local view, UpdateView = create(page, panel)
        views[key] = { frame = view, Update = UpdateView }
    end
    updaters[#updaters + 1] = CreateCurrencyBar(panel)
    local UpdateDetails = CreateDetails(page)
    -- The same sign as on the icons, in front of the line below the list.
    local ShowSample, sample = CreateGoalSign(page, SAMPLE_SIZE)
    ShowSample(1)
    sample:ClearAllPoints()
    sample:SetPoint("LEFT", page, "TOPLEFT", ns.FOOTNOTE_X, -ns.FOOTNOTE_Y)
    ui.regions["gear.page"] = page

    -- A currency that nothing in the category (or none of the hits) costs is dropped,
    -- and so is a category without hits.
    local function CheckFilters()
        if query ~= "" and not HasHits(category) then
            category = "all"
        end
        for _, item in ipairs(currency and GetPricedItems() or {}) do
            if HasCurrency(item, currency) then
                return
            end
        end
        currency = nil
    end

    Update = function()
        CheckFilters()
        selected = selected or GetFirstItem()
        local open = GetViewKey()
        for key, view in pairs(views) do
            view.frame:SetShown(key == open)
        end
        for _, update in ipairs(updaters) do
            update()
        end
        views[open].Update()
        UpdateDetails()
    end
    return {
        Update = Update,
        hasNoRanges = true,
        GetFootnote = function()
            return L["= goal   "] .. ui.COINS .. L[" = ready to buy   "]
                .. GetCheck() .. L[" = owned     Click for details, Shift-click to link, Ctrl-click to try on"],
                SAMPLE_SIZE + 4
        end,
    }
end
