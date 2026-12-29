-- Whose games the pages Battlegrounds, Duels, Open world and History show: those of the character that is played, of
-- another one, or of all together, but only those of the same faction. Everything else in the addon belongs to the
-- character that is played (ns.char).
local _, ns = ...
local L = ns.L

local OWN, ALL = "own", "all"

local showsOwnForNow = false -- a game of the own character was opened from another page
local shown, shownKey, shownAt
local owners = setmetatable({}, { __mode = "k" }) -- names by record, only while all characters are shown

-- "First Surname", or "First Surname-Realm" if there is another one of that name.
local function GetName(id)
    local name = id:match("^[^-]+")
    for other in pairs(ns.db.characters) do
        if other ~= id and other:match("^[^-]+") == name then
            return id
        end
    end
    return name
end

-- Before the addon saved the faction, it recorded reputation only for the Alliance. Without any the faction is unknown
-- until the character logs in again.
local function GetSide(char)
    if char.side then
        return char.side
    end
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        if char.last["rep:" .. bg.key] then
            return "Alliance"
        end
    end
end

local function IsSameSide(char)
    return char == ns.char or GetSide(char) == UnitFactionGroup("player")
end

local function CreateCharacter() return { last = {}, hours = {}, matches = {}, seasons = {} } end

-- The key of the only character that fits, or nil.
local function FindOnly(Fits)
    local found
    for id, char in pairs(ns.db.characters) do
        local name, realm = id:match("^([^-]*)%-?(.*)$")
        if Fits(name, realm, char) then
            if found then
                return nil
            end
            found = id
        end
    end
    return found
end

-- The saved data of the character that is played, under "First Surname-Realm". GetRealmName may return "" on one login
-- and the realm on another, so an empty realm fits every other one. Until 0.7.0 the surname was missing in the key:
-- such an entry goes to the first character with this first name and faction that logs in.
function ns.OpenCharacter()
    ns.db.characters = ns.db.characters or {}
    local characters = ns.db.characters
    local first, surname = UnitName("player")
    local fullName, ownRealm, side = ns.GetFullName(first, surname), GetRealmName() or "", UnitFactionGroup("player")
    local id = fullName .. "-" .. ownRealm
    if characters[id] and fullName ~= first then
        return characters[id]
    end

    local function IsRealm(realm) return realm == ownRealm or realm == "" or ownRealm == "" end
    local function IsSide(char) return not (char.side and side) or char.side == side end
    if fullName == first then -- the game did not tell the surname (yet): never begin anew because of that
        local known = FindOnly(function(name, realm, char)
            return name:sub(1, #first + 1) == first .. " " and IsRealm(realm) and IsSide(char)
        end)
        if known then
            return characters[known]
        end
        characters[id] = characters[id] or CreateCharacter()
        return characters[id]
    end

    local before = FindOnly(function(name, realm) return name == fullName and IsRealm(realm) end)
    if not before then
        local short = first .. "-" .. ownRealm
        before = characters[short] and IsSide(characters[short]) and short
            or FindOnly(function(name, realm, char) return name == first and IsRealm(realm) and IsSide(char) end)
    end
    if before then
        characters[id], characters[before] = characters[before], nil
        if ns.db.shownCharacter == before then
            ns.db.shownCharacter = id
        end
    else
        characters[id] = CreateCharacter()
    end
    return characters[id]
end

-- "own", "all" or the key of another character in ns.db.characters.
function ns.GetShownCharacter()
    local key = ns.db.shownCharacter
    local char = ns.db.characters[key or OWN]
    if showsOwnForNow or not key or key ~= ALL and (not char or char == ns.char or not IsSameSide(char)) then
        return OWN
    end
    return key
end

function ns.SetShownCharacter(key)
    ns.db.shownCharacter = key ~= OWN and key or nil
end

-- Until the next page is opened. The choice itself stays.
function ns.ShowOwnCharacterForNow(isOn) showsOwnForNow = isOn end

function ns.GetCharacterChoices()
    local others = {}
    for id, char in pairs(ns.db.characters) do
        if char ~= ns.char and IsSameSide(char) then
            others[#others + 1] = { key = id, label = GetName(id) }
        end
    end
    table.sort(others, function(a, b) return a.label < b.label end)
    table.insert(others, 1, { key = OWN, label = L["Own character"] })
    others[#others + 1] = { key = ALL, label = L["All characters"] }
    return others
end

-- "All characters", the name of another one, or nil while it is the character that is played.
function ns.GetShownCharacterLabel()
    local key = ns.GetShownCharacter()
    if key == OWN then
        return nil
    end
    return key == ALL and L["All characters"] or GetName(key)
end

-- The name of the character a record (battleground, duel, fight) belongs to, only while all are shown.
function ns.GetOwnerName(record)
    return ns.GetShownCharacter() == ALL and owners[record] or nil
end

local function AddRecords(list, records, name)
    for _, record in ipairs(records or {}) do
        list[#list + 1] = record
        owners[record] = name
    end
end

local function AddHours(hours, added)
    for hour, changes in pairs(added) do
        hours[hour] = hours[hour] or {}
        for key, change in pairs(changes) do
            local sum = hours[hour][key] or { 0, 0 }
            hours[hour][key] = sum
            sum[1], sum[2] = sum[1] + change[1], sum[2] + change[2]
        end
    end
end

-- What the statistics of the game have counted since the season began for this character.
local function AddStatistics(data, char)
    local current = GetCurrentArenaSeason()
    for number, season in pairs(char.seasons) do
        local sum = data.seasons[number] or { firstSeen = season.firstSeen, start = season.start, baseline = {} }
        data.seasons[number] = sum
        sum.firstSeen = math.min(sum.firstSeen, season.firstSeen)
        sum.start = sum.start and season.start and math.min(sum.start, season.start) or sum.start or season.start
        if number == current then
            for id, value in pairs(char.stats or {}) do
                data.stats[id] = (data.stats[id] or 0) + value - (season.baseline[id] or 0)
            end
        end
    end
end

local function Collect(key)
    local data = { matches = {}, duels = {}, fights = {}, hours = {}, seasons = {}, stats = {}, firstSeen = time() }
    for id, char in pairs(ns.db.characters) do
        if id == key or key == ALL and IsSameSide(char) then
            local name = GetName(id)
            AddRecords(data.matches, char.matches, name)
            AddRecords(data.duels, char.duels, name)
            AddRecords(data.fights, char.fights, name)
            AddHours(data.hours, char.hours)
            AddStatistics(data, char)
            data.firstSeen = math.min(data.firstSeen, char.firstSeen or time())
            data.pending = data.pending or char == ns.char and char.pending or nil -- others play nothing right now
        end
    end
    table.sort(data.matches, function(a, b) return a.start < b.start end)
    table.sort(data.duels, function(a, b) return a.finish < b.finish end)
    table.sort(data.fights, function(a, b) return a.time < b.time end)
    return data
end

-- The records to show, with the same fields as ns.char. Put together once per second at most.
function ns.GetShownData()
    if ns.helpExample then -- while an empty page is explained, see Help.lua
        return ns.helpExample
    end
    local key = ns.GetShownCharacter()
    if key == OWN then
        return ns.char
    elseif shownKey ~= key or shownAt ~= GetTime() then
        shown, shownKey, shownAt = Collect(key), key, GetTime()
    end
    return shown
end

function ns.IsMatchShown(match)
    for _, other in ipairs(ns.GetShownData().matches) do
        if other == match then
            return true
        end
    end
    return false
end
