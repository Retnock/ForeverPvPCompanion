-- The state of the battleground in progress: who holds which base, tower and graveyard, what is under attack and for
-- how long, who carries a flag, the score, and who wins when.
--
-- Everything comes from points on the map, widgets and flags that Blizzard's documentation does not mark as secret; it
-- was read in all four battlegrounds of build 1.60.1.71619. IDs and icons: game tables AreaPOI, AreaPOIState and UiMap.
-- Saved in ForeverPvPCompanionDB.objectives, so that a /reload does not lose the timers: { start, points, carriers }
local _, ns = ...

local READ_SECONDS = 1
local WIN_SCORE = 2000
-- A flag comes back 21 to 24 seconds after a capture in Darkspear Islands, 10 to 14 in Warsong Gulch (measured).
local FLAG_SECONDS = { di = 22, wsg = 12 }
local FLAG_LIMIT = 40 -- longer than that, a message was missed
local ALLIANCE_FLAG, HORDE_FLAG = 137200, 137218 -- icons
local OTHER = { Alliance = "Horde", Horde = "Alliance" }
ns.OTHER_SIDE = OTHER

-- What an icon means: { owner } or { attacker = side }.
local function CreateIcons(neutral, alliance, horde, allianceAttack, hordeAttack)
    return {
        [neutral] = {}, [alliance] = { owner = "Alliance" }, [horde] = { owner = "Horde" },
        [allianceAttack] = { attacker = "Alliance" }, [hordeAttack] = { attacker = "Horde" },
    }
end

local GRAVEYARD = CreateIcons(8, 15, 13, 4, 14)
local TOWER = CreateIcons(6, 11, 10, 9, 12)
TOWER[55] = { isDestroyed = true }

-- points: ids = the point has another ID per state in the older battlegrounds; group: a row of its own; home: the side
-- that holds it at the start; x, y: on the map, to tell what a flag is near.
local MAPS = {
    ab = { map = 1461, seconds = 60, scoreWidget = 7467,
        rates = { [0] = 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 }, -- points per second with 1 to 5 bases
        ticks = { [0] = 0, 12, 9, 6, 3, 1 }, -- seconds between two changes of the score
        points = {
            { key = "stables", short = "ST", name = "Stables", ids = { 1609, 1610, 1611, 1612, 1613 },
              icons = CreateIcons(36, 38, 40, 37, 39) },
            { key = "mill", short = "LM", name = "Lumber Mill", ids = { 1619, 1620, 1621, 1622, 1623 },
              icons = CreateIcons(21, 23, 25, 22, 24) },
            { key = "smith", short = "BS", name = "Blacksmith", ids = { 1614, 1615, 1616, 1617, 1618 },
              icons = CreateIcons(26, 28, 30, 27, 29) },
            { key = "mine", short = "GM", name = "Gold Mine", ids = { 1624, 1625, 1626, 1627, 1628 },
              icons = CreateIcons(16, 18, 20, 17, 19) },
            { key = "farm", short = "Farm", name = "Farm", ids = { 1629, 1630, 1631, 1632, 1633 },
              icons = CreateIcons(31, 33, 35, 32, 34) },
        } },
    -- Measured in one game; four bases only roughly. Flags are not part of the forecast.
    di = { map = 2524, seconds = 60, scoreWidget = 7467, isRough = true,
        rates = { [0] = 0, 1, 1.5, 2, 20 },
        ticks = { [0] = 0, 2, 2, 2, 2 }, -- not measured exactly
        middle = { x = 0.511, y = 0.524, name = "Middle" },
        points = {
            { key = "camp", short = "Camp", name = "Camp", ids = { 8768 }, x = 0.421, y = 0.624,
              icons = CreateIcons(31, 33, 35, 32, 34) },
            { key = "cove", short = "Cove", name = "Shipwreck Cove", ids = { 8773 }, x = 0.415, y = 0.434,
              icons = CreateIcons(145, 146, 148, 147, 149) },
            { key = "tower", short = "Tower", name = "Abandoned Tower", ids = { 8772 }, x = 0.616, y = 0.452,
              icons = CreateIcons(150, 151, 153, 152, 154) },
            { key = "ruins", short = "Ruins", name = "Ruins", ids = { 8771 }, x = 0.612, y = 0.621,
              icons = CreateIcons(217, 215, 216, 218, 219) },
        } },
    av = { map = 1459, seconds = 300, points = {
        { key = "dbNorth", short = "DB N", name = "Dun Baldar North Bunker", ids = { 1250, 1352, 1353, 1354 },
          group = "Alliance", home = "Alliance", icons = TOWER },
        { key = "dbSouth", short = "DB S", name = "Dun Baldar South Bunker", ids = { 1249, 1355, 1356, 1357 },
          group = "Alliance", home = "Alliance", icons = TOWER },
        { key = "icewing", short = "Icewing", name = "Icewing Bunker", ids = { 1251, 1380, 1381, 1382 },
          group = "Alliance", home = "Alliance", icons = TOWER },
        { key = "stonehearth", short = "Stoneh.", name = "Stonehearth Bunker", ids = { 1347, 1389, 1390, 1391 },
          group = "Alliance", home = "Alliance", icons = TOWER },
        { key = "iceblood", short = "Icebl.", name = "Iceblood Tower", ids = { 1252, 1377, 1378, 1379 },
          group = "Horde", home = "Horde", icons = TOWER },
        { key = "towerPoint", short = "T. Point", name = "Tower Point", ids = { 1254, 1405, 1406, 1407 },
          group = "Horde", home = "Horde", icons = TOWER },
        { key = "fwEast", short = "E FW", name = "East Frostwolf Tower", ids = { 1255, 1362, 1363, 1364 },
          group = "Horde", home = "Horde", icons = TOWER },
        { key = "fwWest", short = "W FW", name = "West Frostwolf Tower", ids = { 1527, 1528, 1529, 1530 },
          group = "Horde", home = "Horde", icons = TOWER },
        { key = "aid", short = "Aid", name = "Stormpike Aid Station", ids = { 1348, 1395, 1396, 1397 },
          group = "Graveyards", home = "Alliance", icons = GRAVEYARD },
        { key = "stormpike", short = "SP", name = "Stormpike Graveyard", ids = { 1208, 1398, 1399, 1400 },
          group = "Graveyards", home = "Alliance", icons = GRAVEYARD },
        { key = "shYard", short = "SH", name = "Stonehearth Graveyard", ids = { 1350, 1392, 1393, 1394 },
          group = "Graveyards", home = "Alliance", icons = GRAVEYARD },
        { key = "snowfall", short = "SF", name = "Snowfall Graveyard", ids = { 1682, 1209, 1386, 1387, 1388 },
          group = "Graveyards", icons = GRAVEYARD },
        { key = "ibYard", short = "IB", name = "Iceblood Graveyard", ids = { 1349, 1374, 1375, 1376 },
          group = "Graveyards", home = "Horde", icons = GRAVEYARD },
        { key = "fwYard", short = "FW", name = "Frostwolf Graveyard", ids = { 1210, 1368, 1369, 1370 },
          group = "Graveyards", home = "Horde", icons = GRAVEYARD },
        { key = "hut", short = "Hut", name = "Frostwolf Relief Hut", ids = { 1351, 1371, 1372, 1373 },
          group = "Graveyards", home = "Horde", icons = GRAVEYARD },
    } },
    wsg = { map = 1460, points = {}, flagWidgets = { Alliance = 1891, Horde = 1892 } },
}

local pointsByID = {}
for _, info in pairs(MAPS) do
    for _, point in ipairs(info.points) do
        for _, id in ipairs(point.ids) do
            pointsByID[id] = point
        end
    end
end

local store -- see the top
local clientNames = {} -- of the points, by key: as the game calls them
local flags = {} -- by side of the carrier: { x, y } or true without a place, nil while it has none

-- The battleground in progress as an entry of MAPS, and its key.
local function GetCurrent()
    local pending = ns.char and ns.char.pending
    local bg = pending and ns.GetBattlegroundByName(pending.name)
    if not bg then
        return nil
    end
    if not store or store.start ~= pending.start then
        store = ns.db.objectives
        if not store or store.start ~= pending.start then
            store = { start = pending.start, points = {}, carriers = {} }
            ns.db.objectives = store
        end
    end
    return MAPS[bg.key], bg.key
end

-- Reading -------------------------------------------------------------------------------------

local function ReadPoints(info)
    for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(info.map) or {}) do
        local point = pointsByID[id]
        local data = point and C_AreaPoiInfo.GetAreaPOIInfo(info.map, id)
        local icon = data and data.textureIndex
        if data and data.name and not ns.IsSecret(data.name) then
            clientNames[point.key] = data.name
        end
        local state = icon and not ns.IsSecret(icon) and point.icons[icon]
        if state then
            local last = store.points[point.key]
            if not state.attacker then
                store.points[point.key] = { owner = state.owner, isDestroyed = state.isDestroyed }
            elseif not last or last.attacker ~= state.attacker then
                -- Already under attack when the player joined: nobody knows for how long.
                store.points[point.key] = { attacker = state.attacker, since = last and time() or nil,
                    owner = last and last.owner or not last and point.home or nil }
            end
        end
    end
end

local function ReadFlags(info, key)
    local found = {}
    for index = 1, GetNumBattlefieldFlagPositions() do
        local x, y, icon = C_PvP.GetBattlefieldFlagPosition(index, info.map)
        local side
        if not ns.IsSecret(icon) then
            side = icon == ALLIANCE_FLAG and "Alliance" or icon == HORDE_FLAG and "Horde" or nil
        end
        if side then
            -- In Warsong Gulch the icon names the flag, in Darkspear Islands its carrier.
            side = key == "wsg" and OTHER[side] or side
            local hasPlace = x and y and not ns.IsSecret(x) and not ns.IsSecret(y) and (x > 0 or y > 0)
            found[side] = hasPlace and { x = x, y = y } or true
        end
    end
    flags = found
    for side in pairs(OTHER) do
        local carrier = store.carriers[side]
        -- After a capture or a drop the icon may stay a moment.
        local isOver = store.backAt and store.backAt - time() > FLAG_SECONDS[key] - 3
            or carrier and carrier.isDropped and time() - carrier.since < 3
        if found[side] and not isOver then
            store.carriers[side] = carrier or {} -- the message was missed
            store.carriers[side].isDropped, store.backAt = nil, nil
        elseif carrier and not carrier.isDropped and time() - (carrier.since or 0) > 3 then -- the icon may come later
            store.carriers[side] = nil
        end
    end
end

-- A message that names a flag carrier: { text, side, at }. The game tells who the carriers are a moment later.
local unread

-- Only the English texts of the messages are known. In another language the name of a carrier in the message tells who
-- has the flag.
local function ReadUnknownMessage()
    local name = unread and ns.FindCarrier(unread.text)
    if name then
        local carrier = store.carriers[unread.side]
        if not carrier or carrier.isDropped or not carrier.name then
            store.carriers[unread.side], store.backAt = { name = name, since = unread.at }, nil
        end
    end
    if name or unread and time() - unread.at > 3 then
        unread = nil
    end
end

local function Read()
    local info, key = GetCurrent()
    if not info then
        return
    end
    if info.points[1] then
        ReadPoints(info)
    end
    if FLAG_SECONDS[key] then
        ReadFlags(info, key)
        ReadUnknownMessage()
    end
end

-- The texts of the messages are known in English only; without them the carrier has no name. eventSide: whose color
-- the message has.
local function ReadMessage(eventSide, text, guid)
    local _, key = GetCurrent()
    if not FLAG_SECONDS[key] or ns.IsSecret(text) or type(text) ~= "string" then
        return
    end
    local carriers = store.carriers
    local name = text:match("picked up by (.-)!") or text:match("^(.-) has taken the flag!")
    local flag = text:match("The (%a+) [Ff]lag was")
    if name then
        ns.RememberTeam()
        if key == "di" then -- only one flag
            store.carriers = {}
            carriers = store.carriers
        end
        carriers[eventSide] = { name = name, guid = not ns.IsSecret(guid) and guid or nil, since = time() }
        store.backAt = nil
    elseif text:find("dropped", 1, true) then
        local side = OTHER[flag] or eventSide
        carriers[side] = { isDropped = true, since = time() }
    elseif text:find("returned", 1, true) and OTHER[flag] then
        carriers[OTHER[flag]] = nil
    elseif text:find("captured", 1, true) then
        store.carriers, store.backAt = {}, time() + FLAG_SECONDS[key]
    elseif text:find("placed at their bases", 1, true) or text:find("flag has been reset", 1, true) then
        store.carriers, store.backAt = {}, nil
    elseif key == "wsg" and GetLocale():sub(1, 2) ~= "en" and OTHER[eventSide] then
        unread = { text = text, side = eventSide, at = time() }
    end
    Read()
end

-- The state -----------------------------------------------------------------------------------

local function GetWidget(kind, id)
    local Get = C_UIWidgetManager and C_UIWidgetManager["Get" .. kind .. "WidgetVisualizationInfo"]
    return Get and Get(id)
end

local function ReadScore(info)
    if info.flagWidgets then
        local score = {}
        for side, id in pairs(info.flagWidgets) do
            local widget = GetWidget("IconAndText", id)
            local text = widget and widget.text
            score[side] = text and not ns.IsSecret(text) and tonumber(text:match("%d+")) or 0
        end
        return score
    end
    local widget = info.scoreWidget and GetWidget("DoubleStatusBar", info.scoreWidget)
    if widget and not ns.IsSecret(widget.leftBarValue) and not ns.IsSecret(widget.rightBarValue) then
        return { Alliance = widget.leftBarValue, Horde = widget.rightBarValue }
    end
end

-- How many bases each side has. A base under attack counts for nobody, as it brings no points until it falls or is
-- defended.
local function CountBases(points)
    local count = { Alliance = 0, Horde = 0 }
    for _, point in ipairs(points) do
        if point.owner and not point.attacker then
            count[point.owner] = count[point.owner] + 1
        end
    end
    return count
end

-- The score rises in steps, up to 12 seconds apart. Adds what each side has earned since its last step, as the forecast
-- would otherwise stand still and then jump.
local steps = {} -- by side: { score, count, at }
local function AddProgress(state, info)
    local count = CountBases(state.points)
    for side in pairs(OTHER) do
        local step = steps[side]
        if not step or step.score ~= state.score[side] or step.count ~= count[side] then
            step = { score = state.score[side], count = count[side], at = time() }
            steps[side] = step
        end
        state.score[side] = step.score
            + info.rates[step.count] * math.min(time() - step.at, info.ticks[step.count])
    end
    state.isLive = true
end

local function GetNearest(info, place)
    local nearest, best
    local function Check(point)
        local distance = (point.x - place.x) ^ 2 + (point.y - place.y) ^ 2
        if not best or distance < best then
            nearest, best = point, distance
        end
    end
    Check(info.middle)
    for _, point in ipairs(info.points) do
        Check(point)
    end
    return nearest.name
end

-- The symbol of the game for the state of a point, a number in its file POIIcons; nil once it is destroyed.
local function GetIcon(point, current)
    for icon, state in pairs(point.icons) do
        if not current.isDestroyed and not state.isDestroyed and state.attacker == current.attacker
            and (current.attacker or state.owner == current.owner) then
            return icon
        end
    end
end

-- The points of a battleground at its start, for the guide: { key, short, name, icon }.
function ns.GetStartPoints(key)
    local list = {}
    for index, point in ipairs(MAPS[key].points) do
        list[index] = { key = point.key, short = point.short, name = point.name,
            icon = GetIcon(point, { owner = point.home }) }
    end
    return list
end

-- points and carriers: as in the store. places: of the carriers.
local function CreateState(key, points, carriers, places, score, backAt)
    local info = MAPS[key]
    local state = { key = key, side = UnitFactionGroup("player"), score = score, points = {}, carriers = {},
        isRough = info.isRough }
    for index, point in ipairs(info.points) do
        local current = points[point.key] or {}
        local left = current.since and math.max(0, current.since + info.seconds - time()) or nil
        state.points[index] = {
            key = point.key, short = point.short, name = point.name, group = point.group, owner = current.owner,
            attacker = current.attacker, isDestroyed = current.isDestroyed, left = left,
            clientName = clientNames[point.key],
            share = left and 1 - left / info.seconds or nil, icon = GetIcon(point, current),
        }
    end
    for side, carrier in pairs(carriers) do
        local place = places[side]
        local class = carrier.class or carrier.name and ns.GetKnownClass(carrier.name, carrier.guid) or nil
        state.carriers[side] = {
            name = carrier.name, isDropped = carrier.isDropped, class = class,
            secretClass = not class and carrier.name and ns.GetSecretClass(carrier.name) or nil,
            x = type(place) == "table" and place.x or nil, y = type(place) == "table" and place.y or nil,
            near = info.middle and type(place) == "table" and GetNearest(info, place) or nil,
        }
    end
    local wait = backAt and backAt - time()
    state.backIn = wait and wait > FLAG_SECONDS[key] - FLAG_LIMIT and math.max(0, wait) or nil
    return state
end

-- Nil outside of the known battlegrounds. See CreateState.
function ns.GetBattleState()
    if ns.example then
        return ns.example.GetState(CreateState)
    end
    local info, key = GetCurrent()
    if info then
        local state = CreateState(key, store.points, store.carriers, flags, ReadScore(info), store.backAt)
        if info.rates and state.score then
            AddProgress(state, info)
        end
        return state
    end
end

-- Forecast ------------------------------------------------------------------------------------

local function GetSeconds(score, rate)
    return rate > 0 and math.max(0, WIN_SCORE - score) / rate or math.huge
end

-- Keeps the end that is shown as long as a new one differs by rounding only, so that the clock runs evenly.
local shown = {} -- winner, endsAt
local function Smooth(winner, seconds)
    local endsAt = time() + seconds
    if shown.winner ~= winner or math.abs(shown.endsAt - endsAt) > 2 then
        shown.winner, shown.endsAt = winner, endsAt
    end
    return math.max(0, shown.endsAt - time())
end

-- Who wins in how many seconds, if everything stays as it is; a base under attack is neutral. Third value: with
-- how many bases the player's side wins from now on, nil if it cannot. Nil if there is no score or nobody holds
-- anything.
function ns.GetWinForecast(state)
    local rates = MAPS[state.key].rates
    if not rates or not state.score then
        return nil
    end
    local count = CountBases(state.points)
    local alliance = GetSeconds(state.score.Alliance, rates[count.Alliance])
    local horde = GetSeconds(state.score.Horde, rates[count.Horde])
    local winner, seconds
    if math.min(alliance, horde) < math.huge then
        winner, seconds = alliance <= horde and "Alliance" or "Horde", math.min(alliance, horde)
    end
    local hold
    for own = #state.points, 1, -1 do
        if GetSeconds(state.score[state.side], rates[own])
            < GetSeconds(state.score[OTHER[state.side]], rates[#state.points - own]) then
            hold = own
        end
    end
    if winner and state.isLive then
        seconds = Smooth(winner, seconds)
    end
    return winner, seconds, hold
end

local MESSAGES = { CHAT_MSG_BG_SYSTEM_ALLIANCE = "Alliance", CHAT_MSG_BG_SYSTEM_HORDE = "Horde",
    CHAT_MSG_BG_SYSTEM_NEUTRAL = "Neutral" }

-- Called by Core.lua once the saved data is available.
function ns.StartObjectives()
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("AREA_POIS_UPDATED")
    for event in pairs(MESSAGES) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", function(_, event, text, ...)
        if MESSAGES[event] then
            ReadMessage(MESSAGES[event], text, (select(11, ...)))
        else
            Read()
        end
    end)
    C_Timer.NewTicker(READ_SECONDS, Read)
end
