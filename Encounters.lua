-- Records duels and fights in the open world, outside of battlegrounds.
--
-- Saved per character (see Recorder.lua):
--   duels    finished duels, oldest first: { finish, season, opponent, class, result = "win" or "loss",
--            hasFled (the loser fled), seconds (nil if the countdown was not seen), level, and the place as in fights }
--   fights   kills and deaths in the open world, oldest first: { time, season, result = "kill" or "death",
--            name, class, level (each nil if unknown), honor (of kills), isBlow (an own killing blow),
--            map (uiMapID), area (ID of a place that counts as a zone of its own), place (its name in the game) }
--   hours    more keys: "world:hk", "world:kb", "world:death", "world:honor", and by zone (uiMapID)
--            "zone:<map>:hk" and "zone:<map>:death"
--   world    newest known statistics, by key
--
-- Events and the texts of the messages (table GlobalStrings) are from build 1.60.1.71619.
local _, ns = ...

local POLL_SECONDS = 10
local ARRIVE_SECONDS = 20 -- deaths from a battleground may reach the statistics after leaving it
local LONGEST_DUEL = 15 * 60 -- an older countdown belongs to another duel
local SAME_FIGHT_SECONDS = 5 -- several events within this time tell about the same kill or death
local FORGET_SECONDS = 60 -- how long a fight may wait for the statistics, which do not count every one
-- The Gurubashi Arena lies in Stranglethorn Vale, but counts as a zone of its own. Area IDs: game table AreaTable.
local GURUBASHI_ARENA, BATTLE_RING = 1741, 2177

local STATISTICS = {
    { key = "world:hk", id = ns.STAT_WORLD_KILLS, zone = "hk", result = "kill" },
    { key = "world:kb", id = ns.STAT_WORLD_BLOWS },
    { key = "world:death", id = ns.STAT_DEATHS_BY_PLAYERS, zone = "death", result = "death", isEverywhere = true },
}

local char
local arrived = 0 -- when the last loading screen ended
local duelStart -- when the countdown of the current duel ends
local players = {} -- { class, level } of players the character has seen, by full name
-- Fights the statistics have counted, but no event has told: { kill, death }. Below 0 the event came first.
local open = { kill = 0, death = 0 }
local changedAt = { kill = 0, death = 0 }

-- Turns a text of the game such as "%1$s has defeated %2$s in a duel" into a function that returns its values in
-- the order of their numbers, or nil if a message is something else.
local function CreateReader(format)
    if not format then
        return function() end
    end
    local order = {}
    local pattern = format:gsub("%%(%d?)%$?([sd])", function(number, kind)
        order[#order + 1] = tonumber(number) or #order + 1
        return kind == "d" and "\2" or "\1"
    end)
    pattern = pattern:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("\1", "(.-)"):gsub("\2", "(%%d+)")
    pattern = "^" .. pattern .. "$"
    return function(message)
        local found = { message:match(pattern) }
        if #found == 0 then
            return nil
        end
        local values = {}
        for index, position in ipairs(order) do
            values[position] = found[index]
        end
        return unpack(values)
    end
end

local ReadCountdown = CreateReader(DUEL_COUNTDOWN)
local ReadKnockout = CreateReader(DUEL_WINNER_KNOCKOUT)
local ReadRetreat = CreateReader(DUEL_WINNER_RETREAT)
-- With and without a rank and a bonus: where the honor stands among the values.
local HONOR_READERS = {
    { Read = CreateReader(COMBATLOG_HONORGAIN_EXHAUSTION1), position = 3 },
    { Read = CreateReader(COMBATLOG_HONORGAIN), position = 3 },
    { Read = CreateReader(COMBATLOG_HONORGAIN_NO_RANK_EXHAUSTION1), position = 2 },
    { Read = CreateReader(COMBATLOG_HONORGAIN_NO_RANK), position = 2 },
}

local function IsInBattleground()
    return select(2, GetInstanceInfo()) == "pvp" or char.pending ~= nil
end

-- Duels ----------------------------------------------------------------------------------------

-- Players in Forever have a surname. UnitName returns it as its second value, messages write "First Surname", and
-- other addons have also seen "First-Surname".
local function GetFullName(name, surname)
    if surname and not ns.IsSecret(surname) and surname ~= "" and not name:find("[ %-]") then
        name = name .. " " .. surname
    end
    return (name:gsub("%-", " ", 1))
end
ns.GetFullName = GetFullName

-- Whether a name from a message is that of the character itself.
local function IsOwnName(name)
    local first, surname = UnitName("player")
    local own = GetFullName(first, surname)
    name = GetFullName(name)
    return name == own or name == first or own == first and name:sub(1, #first + 1) == first .. " "
end

local function RememberPlayer(name, class, level)
    if not name or ns.IsSecret(name) or ns.IsSecret(class) then
        return
    end
    local isKnown = level and not ns.IsSecret(level) and level > 0 -- -1: far above the own level
    local player = players[GetFullName(name)] or {}
    player.class, player.level = class or player.class, isKnown and level or player.level
    players[GetFullName(name)] = player
end

local function RememberUnit(unit)
    local isPlayer = UnitIsPlayer(unit)
    if not ns.IsSecret(isPlayer) and isPlayer then
        local name, surname = UnitName(unit)
        if name and not ns.IsSecret(name) then
            RememberPlayer(GetFullName(name, surname), select(2, UnitClass(unit)), UnitLevel(unit))
        end
    end
end

local function GetPlayer(name) return name and players[GetFullName(name)] or {} end

-- The class of a player the character has seen in some way, or nil. guid: optional.
function ns.GetKnownClass(name, guid)
    local class = GetPlayer(name).class
    if not class and guid and guid ~= "" then
        class = select(2, GetPlayerInfoByGUID(guid))
        if ns.IsSecret(class) then
            return nil
        end
        RememberPlayer(name, class)
    end
    return class
end

-- The class of an enemy flag carrier in the words of the game: a secret value, which can be shown, but not read. Seen
-- in Warsong Gulch: the units arena1 and arena2 are the carriers, their names can be read.
function ns.GetSecretClass(name)
    for index = 1, 2 do
        local unit = "arena" .. index
        local first, surname = UnitName(unit)
        if first and not ns.IsSecret(first) and not ns.IsSecret(surname)
            and GetFullName(first, surname) == GetFullName(name) then
            return (UnitClass(unit))
        end
    end
end

-- The flag carrier of Warsong Gulch a message names, see above.
function ns.FindCarrier(text)
    for index = 1, 2 do
        local first, surname = UnitName("arena" .. index)
        if first and not ns.IsSecret(first) and not ns.IsSecret(surname) and text:find(first, 1, true) then
            return GetFullName(first, surname)
        end
    end
end

function ns.RememberTeam()
    for index = 1, GetNumGroupMembers() do
        RememberUnit("raid" .. index)
    end
end

-- The commands of the chat take "First-Surname", too (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua).
function ns.GetOwnName(separator)
    local name, surname = UnitName("player")
    if not surname or surname == "" then
        return name
    end
    return name .. separator .. surname
end

-- Adds to a record where the character is.
local function AddPlace(record)
    local place = GetSubZoneText()
    record.map = C_Map.GetBestMapForUnit("player")
    if place and not ns.IsSecret(place) and place ~= "" then
        record.place = place
        if place == C_Map.GetAreaInfo(GURUBASHI_ARENA) or place == C_Map.GetAreaInfo(BATTLE_RING) then
            record.area = GURUBASHI_ARENA
        end
    end
    return record
end

local function AddDuel(winner, loser, hasFled)
    local isWin = IsOwnName(winner)
    if not isWin and not IsOwnName(loser) then
        return -- the game also tells about duels nearby
    end
    local opponent = GetFullName(isWin and loser or winner)
    local now = GetTime()
    local seconds = duelStart and now > duelStart and now - duelStart or nil
    local player = GetPlayer(opponent)
    char.duels[#char.duels + 1] = AddPlace({
        finish = time(),
        season = GetCurrentArenaSeason(),
        opponent = opponent,
        class = player.class,
        level = player.level,
        result = isWin and "win" or "loss",
        hasFled = hasFled,
        seconds = seconds and seconds < LONGEST_DUEL and math.floor(seconds + 0.5) or nil,
    })
    duelStart = nil
end

local function ReadSystemMessage(message)
    if ns.IsSecret(message) or type(message) ~= "string" then
        return
    end
    local countdown = tonumber((ReadCountdown(message)))
    if countdown then
        duelStart = GetTime() + countdown
        RememberUnit("target")
        return
    end
    local winner, loser = ReadKnockout(message)
    if winner then
        AddDuel(winner, loser, false)
        return
    end
    winner, loser = ReadRetreat(message)
    if winner then
        AddDuel(winner, loser, true)
    end
end

-- Open world -----------------------------------------------------------------------------------

-- The own killing blow, the message about honor and the statistics tell about the same kill, in any order. key: what
-- this event adds; a fight that has it already is another one.
local function AddFight(result, name, key, value)
    local now = time()
    for index = #char.fights, 1, -1 do
        local fight = char.fights[index]
        if now - fight.time > SAME_FIGHT_SECONDS then
            break
        elseif fight.result == result and fight.name and GetFullName(fight.name) == GetFullName(name)
            and (not key or fight[key] == nil) then
            if key then
                fight[key] = value
            end
            return
        end
    end
    local player = GetPlayer(name)
    local fight = AddPlace({ time = now, season = GetCurrentArenaSeason(), result = result, name = name,
        class = player.class, level = player.level })
    if key then
        fight[key] = value
    end
    char.fights[#char.fights + 1] = fight
    open[result], changedAt[result] = open[result] - 1, GetTime()
end

-- Fights only the statistics know, such as help with a kill, have no name.
local function AddUnnamedFights()
    for result, count in pairs(open) do
        local age = GetTime() - changedAt[result]
        if count > 0 and age >= SAME_FIGHT_SECONDS then
            for _ = 1, count do
                char.fights[#char.fights + 1] = AddPlace({ time = time(), season = GetCurrentArenaSeason(),
                    result = result })
            end
            open[result] = 0
        elseif count < 0 and age >= FORGET_SECONDS then
            open[result] = 0
        end
    end
end

local function ReadKill(attacker, victim)
    if not ns.ready or ns.IsSecret(attacker) or ns.IsSecret(victim) or IsInBattleground()
        or not victim:find("^Player%-") or (attacker ~= UnitGUID("player") and attacker ~= UnitGUID("pet")) then
        return
    end
    local _, class, _, _, _, name, surname, level = GetPlayerInfoByGUID(victim)
    if name and not ns.IsSecret(name) then
        name = GetFullName(name, surname)
        RememberPlayer(name, class, level)
        AddFight("kill", name, "isBlow", true)
    end
end

-- The last player who did damage, as the death recap of the game lists it.
local function ReadDeath()
    if not ns.ready or IsInBattleground() then
        return
    end
    local killer, last
    for _, event in ipairs(C_DeathRecap.GetRecapEvents() or {}) do
        local name, moment = event.sourceName, event.timestamp
        if name and not ns.IsSecret(name) and moment and not ns.IsSecret(moment) and players[GetFullName(name)]
            and not IsOwnName(name) and (not last or moment > last) then
            killer, last = name, moment
        end
    end
    if killer then
        AddFight("death", killer)
    end
end

-- Compares the statistics of the game with the last known ones. With silent, differences are accepted but not
-- counted.
local function UpdateWorld(silent)
    local map = C_Map.GetBestMapForUnit("player")
    for _, statistic in ipairs(STATISTICS) do
        local value = ns.ReadStatistic(statistic.id) or 0
        local last = char.world[statistic.key]
        -- A statistic that is not loaded yet reads as 0, so the known value only rises.
        local delta = last and value - last or 0
        if delta > 0 and not silent and not (statistic.isEverywhere
            and (IsInBattleground() or GetTime() - arrived < ARRIVE_SECONDS)) then
            ns.CountChange(statistic.key, delta, value)
            if statistic.result then
                open[statistic.result] = open[statistic.result] + delta
                changedAt[statistic.result] = GetTime()
            end
            if statistic.zone and map then
                ns.CountChange(("zone:%d:%s"):format(map, statistic.zone), delta)
            end
        end
        char.world[statistic.key] = math.max(value, last or 0)
    end
end

local function UpdateIfReady()
    if ns.ready then
        UpdateWorld()
        AddUnnamedFights()
    end
end

local function ReadHonorMessage(message)
    if not ns.ready or ns.IsSecret(message) or type(message) ~= "string" then
        return
    end
    char.lastHonorMessage = message -- for /fpc diag
    if IsInBattleground() then
        return
    end
    for _, reader in ipairs(HONOR_READERS) do
        local values = { reader.Read(message) }
        local honor = tonumber(values[reader.position])
        if honor then
            AddFight("kill", values[1], "honor", honor)
            if honor > 0 then
                ns.CountChange("world:honor", honor)
            end
            return
        end
    end
end

local handlers = {
    CHAT_MSG_SYSTEM = ReadSystemMessage,
    CHAT_MSG_COMBAT_HONOR_GAIN = ReadHonorMessage,
    PLAYER_TARGET_CHANGED = function() RememberUnit("target") end,
    UPDATE_MOUSEOVER_UNIT = function() RememberUnit("mouseover") end,
    NAME_PLATE_UNIT_ADDED = RememberUnit,
    PARTY_KILL = ReadKill,
    PLAYER_DEAD = function() C_Timer.After(1, ReadDeath) end, -- the recap needs a moment
    PLAYER_PVP_KILLS_CHANGED = UpdateIfReady,
    PLAYER_ENTERING_WORLD = function() arrived = GetTime() end,
}

-- Called by the recorder once values can be read.
function ns.BeginEncounters()
    UpdateWorld(true)
    C_Timer.NewTicker(POLL_SECONDS, UpdateIfReady)
end

-- Called by Core.lua once the saved data is available.
function ns.StartEncounters()
    char = ns.char
    char.duels = char.duels or {}
    char.fights = char.fights or {}
    char.world = char.world or {}
    local frame = CreateFrame("Frame")
    for event in pairs(handlers) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
end
