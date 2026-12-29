-- PvP items: builds one list from the data in Items.lua and knows prices, vendors, requirements and what is owned.
-- An item: id, name, group, slot, quality, itemLevel, level, source ("rank" or the key of a battleground), sources
-- (keys of all battlegrounds that sell it; source is then the best one), standing, rank, honor, marks, markOf, gold
-- (copper) for count pieces, vendor (key), side, classes; pieces of a set also have set and, if epic, base (the blue
-- piece) and seal.
local _, ns = ...
local L = ns.L

local SEEN_PRICE_VERSION = 1

ns.GEAR_GROUPS = {
    { key = "armor", label = "Armor" },
    { key = "weapons", label = "Weapons" },
    { key = "consumables", label = "Consumables" },
    { key = "collection", label = "Collection" },
}
ns.Localize(ns.GEAR_GROUPS)

-- In the order of the page.
ns.GEAR_SLOTS = {
    { key = "head", label = "Head" }, { key = "shoulders", label = "Shoulders" }, { key = "chest", label = "Chest" },
    { key = "wrist", label = "Wrist" }, { key = "hands", label = "Hands" }, { key = "waist", label = "Waist" },
    { key = "legs", label = "Legs" }, { key = "feet", label = "Feet" }, { key = "neck", label = "Neck" },
    { key = "cloak", label = "Cloak" }, { key = "finger", label = "Finger" }, { key = "trinket", label = "Trinket" },
    { key = "twohand", label = "Two-handed" }, { key = "onehand", label = "One-handed" },
    { key = "offhand", label = "Off-hand" }, { key = "ranged", label = "Ranged" },
    { key = "ammo", label = "Ammunition" },
    { key = "potion", label = "Potions", single = "Potion" },
    { key = "food", label = "Food and drink", single = "Food or drink" },
    { key = "bandage", label = "Bandages", single = "Bandage" },
    { key = "mount", label = "Mounts", single = "Mount" }, { key = "tabard", label = "Tabards", single = "Tabard" },
    { key = "standard", label = "Battle standards", single = "Standard" },
}
ns.Localize(ns.GEAR_SLOTS)

-- Prices, ranks and seals of the set pieces, the first eight slots. Sources:
-- https://rankedboost.com/world-of-warcraft/forever/honor-vendor/ and https://foreverbattlegrounds.com/gearing/
local SET_SLOTS = {
    { honor = 9000, marks = 15, markOf = "av", seal = 275241, sealHonor = 2650, rank = 13 },
    { honor = 6350, marks = 10, markOf = "ab", seal = 275229, sealHonor = 2250, rank = 12 },
    { honor = 9350, marks = 15, markOf = "ab", seal = 275238, sealHonor = 2650, rank = 13 },
    { honor = 4500, marks = 10, markOf = "wsg", seal = 275240, sealHonor = 1200, rank = 8 },
    { honor = 7500, marks = 10, markOf = "wsg", seal = 275239, sealHonor = 2250, rank = 10 },
    { honor = 6000, marks = 10, markOf = "ab", seal = 275244, sealHonor = 1500, rank = 8 },
    { honor = 9000, marks = 15, markOf = "wsg", seal = 275242, sealHonor = 2650, rank = 12 },
    { honor = 7500, marks = 10, markOf = "di", seal = 275243, sealHonor = 1500, rank = 9 },
}
ns.SET_SIZE = #SET_SLOTS

-- map: uiMapID of the table UiMap; coordinates from https://wowforevertalent.com/pvp/vendors/ (2026-12-05).
ns.GEAR_VENDORS = {
    { key = "armor",
      Alliance = { name = "Captain Dirgehammer", place = "Champions' Hall, Stormwind", map = 1453, x = 75.8, y = 67.0 },
      Horde = { name = "Lady Palanseer", place = "Hall of Legends, Orgrimmar", map = 1454, x = 37.2, y = 64.4 } },
    { key = "weapons",
      Alliance = { name = "Captain O'Neal", place = "Champions' Hall, Stormwind", map = 1453, x = 74.4, y = 67.4 },
      Horde = { name = "Sergeant Thunderhorn", place = "Hall of Legends, Orgrimmar", map = 1454, x = 36.6, y = 66.2 } },
    { key = "accessories",
      Alliance = { name = "Master Sergeant Biggins", place = "Champions' Hall, Stormwind",
          map = 1453, x = 75.0, y = 67.6 },
      Horde = { name = "Brave Stonehide", place = "Hall of Legends, Orgrimmar", map = 1454, x = 36.6, y = 66.0 } },
    { key = "mounts",
      Alliance = { name = "Lieutenant Karter", place = "Champions' Hall, Stormwind", map = 1453, x = 74.4, y = 67.4 },
      Horde = { name = "Raider Bork", place = "Hall of Legends, Orgrimmar", map = 1454, x = 37.4, y = 64.6 } },
    { key = "wsg",
      Alliance = { name = "Illiyana Moonblaze", place = "Silverwing Grove, Ashenvale", map = 1440, x = 61.4, y = 83.8 },
      Horde = { name = "Kelm Hargunth", place = "Mor'shan Rampart, The Barrens", map = 1413, x = 46.6, y = 8.4 } },
    { key = "ab",
      Alliance = { name = "Samuel Hawke", place = "Refuge Pointe, Arathi Highlands", map = 1417, x = 46.0, y = 45.2 },
      Horde = { name = "Rutherford Twing", place = "Hammerfall, Arathi Highlands", map = 1417, x = 73.4, y = 29.8 } },
    { key = "av",
      Alliance = { name = "Thanthaldis Snowgleam", place = "Alterac Mountains", map = 1416, x = 39.4, y = 81.4 },
      Horde = { name = "Jekyll Flandring", place = "Alterac Mountains", map = 1416, x = 62.8, y = 59.4 } },
    { key = "di",
      Alliance = { name = "Bryanna Embreeze", place = "near Northwatch Hold, The Barrens",
          map = 1413, x = 63.4, y = 58.8 },
      Horde = { name = "Creeg Bothunk", place = "north of Ratchet, The Barrens", map = 1413, x = 65.0, y = 34.6 } },
}
ns.Localize(ns.GEAR_VENDORS)

-- Reaction numbers of the game.
local REACTIONS = { friendly = 5, honored = 6, revered = 7, exalted = 8 }

ns.GEAR_CLASSES = {
    { key = "WARRIOR", label = "Warrior" }, { key = "PALADIN", label = "Paladin" },
    { key = "HUNTER", label = "Hunter" },
    { key = "ROGUE", label = "Rogue" }, { key = "PRIEST", label = "Priest" }, { key = "SHAMAN", label = "Shaman" },
    { key = "MAGE", label = "Mage" }, { key = "WARLOCK", label = "Warlock" }, { key = "DRUID", label = "Druid" },
}
ns.Localize(ns.GEAR_CLASSES)

-- By the number of the game: the name, and the border of the icon in the color of the game.
ns.ITEM_QUALITIES = {
    [1] = { text = "%s", border = { 0.62, 0.62, 0.62 } },
    [2] = { text = ns.CreateShade("|cff40d060%s|r"), border = { 0.12, 0.8, 0 } },
    [3] = { text = ns.CreateShade("|cff4fa0ff%s|r"), border = { 0, 0.44, 0.87 } },
    [4] = { text = ns.CreateShade("|cffc07af8%s|r"), border = { 0.64, 0.21, 0.93 } },
}

local slotIndex = {}
for index, slot in ipairs(ns.GEAR_SLOTS) do
    slotIndex[slot.key] = index
end

-- isSingle: for one item instead of a heading.
function ns.GetSlotLabel(key, isSingle)
    local slot = ns.GEAR_SLOTS[slotIndex[key]]
    return isSingle and slot.single or slot.label
end

local function GetSide()
    return UnitFactionGroup("player")
end

-- Items ----------------------------------------------------------------------------------------

local function GetRankVendor(item)
    if item.slot == "mount" then
        return "mounts"
    end
    return item.group == "weapons" and "weapons" or "accessories"
end

-- The version for the character's level: the highest one that can be used, or else the lowest one.
local function GetVersion(versions)
    local level = UnitLevel("player")
    for _, version in ipairs(versions) do
        if version.level and version.level <= level or not version.level then
            return version
        end
    end
    return versions[#versions]
end

-- The sets of a class, or of all classes, on the player's side.
function ns.GetGearSets(class)
    local sets = {}
    for _, set in ipairs(ns.GEAR_SETS) do
        if (not class or set.class == class) and set.side == GetSide() then
            sets[#sets + 1] = set
        end
    end
    return sets
end

-- Returns the eight pieces of a set as { blue, epic } in the order of the slots.
function ns.GetSetPieces(set)
    if set.pieces then
        return set.pieces
    end
    set.pieces = {}
    for index, info in ipairs(SET_SLOTS) do
        local slot = ns.GEAR_SLOTS[index].key
        local blue = { group = "armor", slot = slot, quality = 3, level = 55, source = "rank", vendor = "armor",
            set = set, honor = info.honor, marks = info.marks, markOf = info.markOf }
        local epic = { group = "armor", slot = slot, quality = 4, level = 60, source = "rank", vendor = "armor",
            set = set, honor = info.sealHonor, rank = info.rank, seal = info.seal, base = blue }
        for item, data in pairs({ [blue] = set.blue[index], [epic] = set.epic[index] }) do
            item.id, item.itemLevel, item.name = data.id, data.itemLevel, data.name
        end
        blue.upgrade = epic
        set.pieces[index] = { blue = blue, epic = epic }
    end
    return set.pieces
end

-- Some items are sold by the vendors of several battlegrounds: the one where the player's standing is highest.
local function GetBestSource(sources)
    local best, highest
    for key in sources:gmatch("%a+") do
        local reaction = ns.GetReaction(ns.GetBattlegroundByKey(key)) or 0
        if not best or reaction > highest then
            best, highest = key, reaction
        end
    end
    return best
end

-- The names of the classes an item is for, or nil if all can use it, and whether the player's class is one of them.
function ns.GetItemClasses(item)
    local classes = item.set and item.set.class or item.classes
    if not classes then
        return nil, true
    end
    local names = {}
    for _, class in ipairs(ns.GEAR_CLASSES) do
        if classes:find(class.key, 1, true) then
            names[#names + 1] = class.label
        end
    end
    return table.concat(names, ", "), classes:find(select(2, UnitClass("player")), 1, true) ~= nil
end

-- All items outside the sets which the class can use, on the player's side. class: nil for all classes, group: nil for
-- all groups.
function ns.GetGearItems(class, group)
    local items = {}
    for index, entry in ipairs(ns.GEAR_ITEMS) do
        if (not group or entry.group == group) and (not entry.side or entry.side == GetSide())
            and (not class or not entry.classes or entry.classes:find(class, 1, true)) then
            local version = GetVersion(entry.versions)
            if entry.shown ~= version then -- the values of the version move into the entry
                entry.shown = version
                entry.id, entry.level, entry.itemLevel = version.id, version.level, version.itemLevel
                entry.gold, entry.count = version.gold, version.count
                entry.vendor = entry.source == "rank" and GetRankVendor(entry) or entry.source
                entry.index = index
            end
            if entry.sources then
                entry.source = GetBestSource(entry.sources)
                entry.vendor = entry.source
            end
            items[#items + 1] = entry
        end
    end
    table.sort(items, function(a, b)
        if a.slot ~= b.slot then
            return slotIndex[a.slot] < slotIndex[b.slot]
        elseif a.quality ~= b.quality then
            return a.quality > b.quality
        elseif (a.type or "") ~= (b.type or "") then
            return (a.type or "") < (b.type or "")
        end
        return a.index < b.index
    end)
    return items
end

function ns.GetItemName(item)
    return item.name or C_Item.GetItemInfo(item.id) or ns.GetSlotLabel(item.slot)
end

function ns.FormatItemName(item)
    return ns.ITEM_QUALITIES[item.quality].text:format(ns.GetItemName(item))
end

-- The number of a standing by its key in Items.lua, or nil if it is unknown.
function ns.GetStandingNumber(key)
    return REACTIONS[key]
end

-- The item with an ID, on the player's side. An item with versions for several levels is found by each of their IDs.
local itemsByID, itemsLevel
function ns.GetItemByID(id)
    if itemsLevel ~= UnitLevel("player") then
        itemsByID, itemsLevel = {}, UnitLevel("player")
        for _, set in ipairs(ns.GetGearSets()) do
            for _, piece in ipairs(ns.GetSetPieces(set)) do
                itemsByID[piece.blue.id], itemsByID[piece.epic.id] = piece.blue, piece.epic
            end
        end
        for _, item in ipairs(ns.GetGearItems()) do
            for _, version in ipairs(item.versions) do
                itemsByID[version.id] = item
            end
        end
    end
    return itemsByID[id]
end

function ns.GetVendor(item)
    for _, vendor in ipairs(ns.GEAR_VENDORS) do
        if vendor.key == item.vendor then
            return vendor[GetSide()]
        end
    end
end

-- Owned ----------------------------------------------------------------------------------------

-- The upgrade uses up the blue piece.
function ns.IsItemUpgraded(item)
    return item.upgrade ~= nil and C_Item.GetItemCount(item.id, true) == 0 and ns.IsItemOwned(item.upgrade)
end

-- In the bags, worn or in the bank; learned for mounts. A blue piece counts after its upgrade, too.
function ns.IsItemOwned(item)
    if C_Item.GetItemCount(item.id, true) > 0 then
        return true
    end
    if item.slot == "mount" then
        local mount = C_MountJournal.GetMountFromItem(item.id)
        return mount ~= nil and select(11, C_MountJournal.GetMountInfoByID(mount)) == true
    end
    return ns.IsItemUpgraded(item)
end

-- Requirements ---------------------------------------------------------------------------------

local function GetBattleground(key)
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        if bg.key == key then
            return bg
        end
    end
end
ns.GetBattlegroundByKey = GetBattleground

-- Everything needed besides the price, as a list of { text, isMet, current }. isMet is nil if unknown,
-- current is what the player has.
function ns.GetRequirements(item)
    local list = {}
    if item.base then
        list[1] = { text = ns.GetItemName(item.base), isMet = ns.IsItemOwned(item.base) }
    end
    if item.rank then
        local info = ns.GetRankInfo()
        local rank = info and info.renownLevel
        list[#list + 1] = { text = L["Rank "] .. item.rank, isMet = rank and rank >= item.rank, current = rank }
    end
    if item.source ~= "rank" then
        local bg = GetBattleground(item.source)
        local reaction = ns.GetReaction(bg)
        local needed = REACTIONS[item.standing]
        list[#list + 1] = {
            text = needed and ns.GetStandingName(needed) or L["standing unknown"], detail = L[bg.name],
            isMet = needed and reaction and reaction >= needed or false,
            current = needed and reaction and ns.GetStandingName(reaction),
        }
    end
    if item.level then
        local level = UnitLevel("player")
        list[#list + 1] = { text = L["Level "] .. item.level, isMet = level >= item.level, current = level }
    end
    return list
end

-- "Rank 10", "Exalted (AV)" or "Rank 0": the main requirement in a few words, nil if it is unknown.
-- isLong: with the full name of the battleground.
function ns.FormatRequirement(item, isLong)
    if item.rank then
        return L["Rank "] .. item.rank
    elseif item.source == "rank" then
        return L["Rank 0"]
    end
    local reaction = REACTIONS[item.standing]
    local place = isLong and L[GetBattleground(item.source).name] or item.source:upper()
    return reaction and ("%s (%s)"):format(ns.GetStandingName(reaction), place) or nil
end

-- Prices ---------------------------------------------------------------------------------------

-- Returns { honor, marks, markOf, gold, count, isSeen }: the last price seen at a vendor, or the shipped one.
function ns.GetPrice(item)
    local seen = ns.db.prices and ns.db.prices[item.seal or item.id]
    if seen then
        return { honor = seen.honor, marks = seen.marks, markOf = seen.markOf, gold = seen.gold, count = seen.count,
            isSeen = true }
    end
    return { honor = item.honor, marks = item.marks, markOf = item.markOf, gold = item.gold, count = item.count }
end

-- The price as a list of { key, amount, text }, key as in ns.CURRENCIES; the text is "7.500 Honor" or "10 WSG marks".
-- Then whether it was seen at a vendor.
function ns.GetCosts(item)
    local price, costs = ns.GetPrice(item), {}
    if price.honor and price.honor > 0 then
        costs[#costs + 1] = { key = "honor", amount = price.honor, text = ns.Format(price.honor) .. L[" Honor"] }
    end
    if price.marks and price.marks > 0 then
        costs[#costs + 1] = { key = price.markOf, amount = price.marks,
            text = L["%d %s marks"]:format(price.marks, price.markOf:upper()) }
    end
    if price.gold and price.gold > 0 then
        local text = ns.FormatMoney(price.gold)
        costs[#costs + 1] = { key = "gold", amount = price.gold,
            text = (price.count or 1) > 1 and L["%s for %d"]:format(text, price.count) or text }
    end
    return costs, price.isSeen
end

-- "7.500 Honor, 10 WSG marks"
function ns.FormatPrice(item)
    local parts = {}
    for index, cost in ipairs(ns.GetCosts(item)) do
        parts[index] = cost.text
    end
    return table.concat(parts, ", ")
end

-- Returns whether the player meets all requirements, and whether they can pay the price, too.
function ns.CanBuy(item)
    for _, requirement in ipairs(ns.GetRequirements(item)) do
        if not requirement.isMet then
            return false, false
        end
    end
    for _, cost in ipairs(ns.GetCosts(item)) do
        if ns.GetCurrency(cost.key) < cost.amount then
            return true, false
        end
    end
    return true, true
end

-- Every item the prices are kept for.
local function GetKnownItems()
    local known = {}
    for _, set in ipairs(ns.GEAR_SETS) do
        for index = 1, #SET_SLOTS do
            known[set.blue[index].id] = true
        end
    end
    for _, slot in ipairs(SET_SLOTS) do
        known[slot.seal] = true
    end
    for _, entry in ipairs(ns.GEAR_ITEMS) do
        for _, version in ipairs(entry.versions) do
            known[version.id] = true
        end
    end
    return known
end

-- Reads the open vendor the way Blizzard's MerchantFrame.lua does.
local function ReadMerchant(known)
    for index = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(index)
        local info = id and known[id] and C_MerchantFrame.GetItemInfo(index)
        if info and not ns.IsSecret(info.price) then
            local price = { gold = info.price > 0 and info.price or nil,
                count = (info.stackCount or 1) > 1 and info.stackCount or nil }
            local isComplete = true
            for cost = 1, GetMerchantItemCostInfo(index) do
                local _, amount, link = GetMerchantItemCostItem(index, cost)
                local currency = link and tonumber(link:match("currency:(%d+)"))
                local item = link and tonumber(link:match("item:(%d+)"))
                local bg
                for _, candidate in ipairs(ns.BATTLEGROUNDS) do
                    bg = candidate.mark == item and candidate or bg
                end
                if currency == ns.HONOR_CURRENCY_ID then
                    price.honor = amount
                elseif bg then
                    price.marks, price.markOf = amount, bg.key
                else
                    isComplete = false -- still loading, or a cost the addon does not know
                end
            end
            if isComplete and (price.gold or price.honor or price.marks) then
                ns.db.prices[id] = price
            end
        end
    end
end

-- Called by Core.lua once the saved data is available. Prices are corrected at every vendor the player opens.
function ns.StartGear()
    if ns.db.priceVersion ~= SEEN_PRICE_VERSION then
        ns.db.prices, ns.db.priceVersion = {}, SEEN_PRICE_VERSION
    end
    local known
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("MERCHANT_SHOW")
    frame:RegisterEvent("MERCHANT_UPDATE")
    frame:SetScript("OnEvent", function()
        known = known or GetKnownItems()
        ReadMerchant(known)
        C_Timer.After(1, function() -- the costs may still be loading
            ReadMerchant(known)
            ns.UpdateDashboard()
        end)
    end)
end

-- Actions --------------------------------------------------------------------------------------

-- Opens the map with a pin at the vendor.
function ns.ShowVendorOnMap(vendor)
    if InCombatLockdown() then
        ns.Print(L["the map cannot be opened during combat."])
        return
    end
    if C_Map.CanSetUserWaypointOnMap(vendor.map) then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(vendor.map, vendor.x / 100, vendor.y / 100))
    end
    C_Map.OpenWorldMap(vendor.map)
end

function ns.GetItemLink(item)
    return select(2, C_Item.GetItemInfo(item.id)) or "item:" .. item.id
end

function ns.CanTryOn(item)
    return item.group == "armor" and slotIndex[item.slot] <= #SET_SLOTS or item.slot == "cloak" or item.slot == "tabard"
        or item.group == "weapons" and item.slot ~= "ammo"
end

-- names: by item ID, in the language of the addon; the tables have the English ones.
function ns.LocalizeItems(names)
    for _, set in ipairs(ns.GEAR_SETS) do
        for _, pieces in ipairs({ set.blue, set.epic }) do
            for _, piece in ipairs(pieces) do
                piece.name = names[piece.id] or piece.name
            end
        end
    end
    for _, item in ipairs(ns.GEAR_ITEMS) do
        item.name = names[item.versions[1].id] or item.name
    end
end
