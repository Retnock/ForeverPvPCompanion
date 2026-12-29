-- Records what changes (honor, rank points, marks, reputation) and every battleground.
--
-- Saved per character in ForeverPvPCompanionDB.characters["First Surname-Realm"] (see ns.OpenCharacter):
--   side       "Alliance" or "Horde"
--   firstSeen  when recording began
--   last     newest known value per key
--   hours    [hour start] = { [key] = { gained, spent, value at the end, if there is one } }
--   session  same totals since login; survives /reload
--   matches  finished battlegrounds, oldest first; callToArms: it was the battleground of the week
--   pending  the battleground in progress
--   stats    newest in-game statistics, by statistic ID
--   marksRepaired  wrong spending of marks from before 0.5.0 is removed
--   duels, fights, world  see Encounters.lua
--   seasons  [season] = { firstSeen, start, baseline }: statistics when the season was first seen
--
-- Keys: "honor", "rank" (total rank points), "mark:<bg>", "rep:<bg>", and seconds as
-- "time:total", "time:bg" and "time:queue" (in a battleground queue, but not in a battleground).
local _, ns = ...

local ARRIVE_SECONDS = 1 -- after a loading screen, less than REWARD_SECONDS
local SETTLE_SECONDS = 3 -- bags and factions are not reliable right after login
local REWARD_SECONDS = 2 -- rewards may arrive shortly after leaving; then the summary opens
local LATE_REWARD_SECONDS = 5 -- after leaving: the gains are counted once more
local JOIN_SECONDS = 5 -- until the clock of a battleground can be read
local DEBOUNCE_SECONDS = 0.5
local CLOCK_SECONDS = 10
local SCORE_SECONDS = 5
local WAIT_LIMIT = 5 * 60 -- an older queue time belongs to a queue the player has left
local RESUME_LIMIT = 2 * 60 * 60
local HOUR = 60 * 60

local char
local recordQueued = false
local isTravelling = false -- behind a loading screen the bags may look empty
local lastClock
local waits = {} -- by battleground name: { seconds = waited so far, seen = when that was read }

-- Returns the value only if it is a number the addon may calculate with.
local function Number(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return type(value) == "number" and value or nil
end

local function ReadRank()
    local info = C_MajorFactions.GetMajorFactionProgressionInfo(ns.PVP_RANK_FACTION_ID)
    local rank = info and Number(info.renownLevel)
    local earned = info and Number(info.renownReputationEarned)
    if not rank or not earned then
        return nil
    end
    local base = 0
    if rank > 0 then
        base = Number(C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, rank))
    end
    return base and base + earned
end

local function ReadValues()
    local values = {}
    local honor = C_CurrencyInfo.GetCurrencyInfo(ns.HONOR_CURRENCY_ID)
    values.honor = honor and Number(honor.quantity)
    values.rank = ReadRank()

    local side = UnitFactionGroup("player")
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        -- Include the bank, so storing marks there does not count as spending them.
        values["mark:" .. bg.key] = Number(C_Item.GetItemCount(bg.mark, true))
        local factionID = bg.repFaction[side]
        local faction = factionID and C_Reputation.GetFactionDataByID(factionID)
        values["rep:" .. bg.key] = faction and Number(faction.currentStanding)
    end
    return values
end

local function AddChange(target, key, delta, value)
    local entry = target[key]
    if not entry then
        entry = { 0, 0 }
        target[key] = entry
    end
    if delta > 0 then
        entry[1] = entry[1] + delta
    else
        entry[2] = entry[2] - delta
    end
    entry[3] = value
end

local function CountChange(key, delta, value)
    local now = time()
    local hour = now - now % HOUR
    char.hours[hour] = char.hours[hour] or {}
    AddChange(char.hours[hour], key, delta, value)
    AddChange(char.session.totals, key, delta, value)
end
ns.CountChange = CountChange

-- Compares with the last known values. With silent, differences are accepted but not counted.
local function Record(silent)
    for key, value in pairs(ReadValues()) do
        if isTravelling and key:find("^mark:") then
            value = math.max(value, char.last[key] or 0) -- nobody spends marks behind a loading screen
        end
        local delta = value - (char.last[key] or value)
        -- Rank points only fall when a new season resets them; that is not spending.
        local isReset = key == "rank" and delta < 0
        if delta ~= 0 and not silent and not isReset then
            CountChange(key, delta, value)
        end
        char.last[key] = value
    end
end

local function QueueRecord()
    if not ns.ready or recordQueued then
        return
    end
    recordQueued = true
    C_Timer.After(DEBOUNCE_SECONDS, function()
        recordQueued = false
        Record()
    end)
end

-- The game keeps a clock per queue. It may also run while the player is in another battleground.
-- Entries stay when a queue disappears, because it may be gone before the battleground begins.
local function UpdateWaits()
    for index = 1, GetMaxBattlefieldID() do
        local status, name = GetBattlefieldStatus(index)
        if name and (status == "queued" or status == "confirm") then
            local waited = Number(GetBattlefieldTimeWaited(index))
            local seconds = waited and waited / 1000
            local previous = waits[name]
            if status == "confirm" and previous and previous.seconds then
                -- Blizzard reads this clock only while queued, so do not trust a smaller value here.
                seconds = math.max(seconds or 0, previous.seconds)
            end
            waits[name] = { seconds = seconds, seen = GetTime() }
        end
    end
end

-- Returns the seconds waited for a battleground. If unknown, also what was seen instead.
local function TakeWait(name)
    local wait = waits[name]
    waits[name] = nil
    if wait and wait.seconds and GetTime() - wait.seen < WAIT_LIMIT then
        return wait.seconds
    end
    local seen = { wait and "too old or unreadable" or nil }
    for other in pairs(waits) do
        seen[#seen + 1] = other
    end
    return nil, #seen > 0 and table.concat(seen, ", ") or "no queue"
end

local function IsQueued()
    for index = 1, GetMaxBattlefieldID() do
        local status = GetBattlefieldStatus(index)
        if status == "queued" or status == "confirm" then
            return true
        end
    end
    return false
end

-- Adds the time since the last call to whatever the player is doing now.
local function UpdateClock()
    UpdateWaits()
    local now = GetTime()
    local elapsed = now - lastClock
    lastClock = now
    if elapsed <= 0 then
        return
    end
    CountChange("time:total", elapsed)
    if char.pending then
        CountChange("time:bg", elapsed)
    elseif IsQueued() then
        CountChange("time:queue", elapsed)
    end
end

-- Statistics come as text and may be "--".
local function ReadStatistic(id)
    local text = GetStatistic(id)
    if issecretvalue and issecretvalue(text) then
        return nil
    end
    return tonumber((tostring(text or ""):gsub("%D", ""))) or 0
end
ns.ReadStatistic = ReadStatistic

local function UpdateStatistics()
    local stats = {
        [ns.STAT_PLAYED] = ReadStatistic(ns.STAT_PLAYED),
        [ns.STAT_WON] = ReadStatistic(ns.STAT_WON),
    }
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        for _, field in ipairs({ "played", "won", "killingBlows", "honorableKills", "deaths" }) do
            stats[bg[field]] = ReadStatistic(bg[field])
        end
    end
    char.stats = stats

    local season = Number(GetCurrentArenaSeason())
    if season and season > 0 and not char.seasons[season] then
        -- Season 1 began with the game, so everything in the statistics belongs to it.
        char.seasons[season] = { firstSeen = time(), baseline = season == 1 and {} or CopyTable(stats) }
    end
    if season and char.seasons[season] then
        char.seasons[season].start = ns.GetRangeStart("season") -- unknown to the game once it is over
    end
end

-- before: the values when the battleground began. Returns whether the gains are different from the known ones.
local function CountGains(match, before)
    Record()
    local known, isChanged = match.gains or {}, false
    match.gains = {}
    for key, value in pairs(char.last) do
        local old = before[key]
        if old and value ~= old then
            match.gains[key] = value - old
        end
        isChanged = isChanged or match.gains[key] ~= known[key]
    end
    return isChanged
end

local function FinishMatch(match)
    if char.pending ~= match then
        return -- already finished
    end
    CountGains(match, match.before)
    match.before = nil
    match.finish = match.finish or time()
    match.result = match.result or "left"
    char.matches[#char.matches + 1] = match
    char.pending = nil
    UpdateStatistics()
end

local function BeginMatch(instanceID, name)
    local match = {
        start = time(),
        map = instanceID,
        name = name,
        season = Number(GetCurrentArenaSeason()),
        before = CopyTable(char.last),
        ownDeaths = 0,
    }
    local callToArms = ns.GetCallToArms()
    -- Always the English name, the game says it in its own language.
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        match.name = bg.map == instanceID and bg.name or match.name
    end
    match.callToArms = callToArms ~= nil and callToArms.name == match.name
    match.queued, match.queueSeen = TakeWait(name)
    char.pending = match
    ns.example = nil
    -- Shows whether the battleground was already running when the player joined.
    C_Timer.After(JOIN_SECONDS, function()
        if char.pending == match and not match.result then
            match.elapsedAtJoin = Number(C_PvP.GetActiveMatchDuration())
        end
    end)
end

local function CheckZone(mayResume)
    UpdateClock()
    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local pending = char.pending
    if instanceType == "pvp" then
        if pending then
            if mayResume and pending.map == instanceID and time() - pending.start < RESUME_LIMIT then
                return
            end
            FinishMatch(pending)
        end
        Record()
        BeginMatch(instanceID, name)
        ns.HideSummary()
        ns.UpdateMessages() -- they wait for the end
    elseif pending then
        pending.finish = pending.finish or time()
        C_Timer.After(REWARD_SECONDS, function()
            if char.pending ~= pending then
                return
            end
            local before = pending.before
            FinishMatch(pending)
            ns.OnMatchFinished(pending)
            ns.UpdateMessages()
            C_Timer.After(LATE_REWARD_SECONDS - REWARD_SECONDS, function()
                -- In the next battleground the gains would belong to that one.
                if not char.pending and CountGains(pending, before) then
                    ns.OnMatchChanged(pending)
                end
            end)
        end)
    end
end

-- The scoreboard is locked for addons until the battleground is over.
local function ReadScore()
    local match = char.pending
    if not match or not match.result then
        return
    end
    local info = C_PvP.GetScoreInfoByPlayerGuid(UnitGUID("player"))
    if not info then
        return
    end
    local score = match.score or {}
    for _, field in ipairs({ "killingBlows", "honorableKills", "deaths", "damageDone", "healingDone" }) do
        score[field] = Number(info[field]) or score[field]
    end
    match.score = score
end

local function CompleteMatch(winner, duration)
    local match = char.pending
    if not match then
        return
    end
    winner = Number(winner)
    local own = Number(GetBattlefieldArenaFaction())
    if not winner or not own then
        match.result = "unknown"
    elseif winner == own then
        match.result = "win"
    elseif winner == (own + 1) % 2 then
        match.result = "loss"
    else
        match.result = "draw"
    end
    match.duration = Number(duration)
    match.finish = time()
    ReadScore()
end

-- Before 0.5.0 every logout counted all marks as spent. Which spending was real cannot be told any
-- more, so it is dropped, and the values are worked out again from the newest one and the gains.
local function RepairMarks()
    if char.marksRepaired then
        return
    end
    char.marksRepaired = true
    local hours = {}
    for hour in pairs(char.hours) do
        hours[#hours + 1] = hour
    end
    table.sort(hours, function(a, b) return a > b end)
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        local key = "mark:" .. bg.key
        local value = char.last[key] or 0
        for _, hour in ipairs(hours) do
            local entry = char.hours[hour][key]
            if entry then
                entry[2], entry[3] = 0, value
                value = value - entry[1]
            end
        end
        local total = char.session and char.session.totals[key]
        if total then
            total[2] = 0
        end
    end
end

local function Start(isInitialLogin)
    if isInitialLogin or not char.session then
        -- Changes made while the addon was not running have no known time, so do not count them.
        char.session = { start = time(), totals = {} }
        Record(true)
    else
        Record()
    end
    RepairMarks()
    ns.ready = true
    lastClock = GetTime()
    C_Timer.NewTicker(CLOCK_SECONDS, UpdateClock)
    C_Timer.NewTicker(SCORE_SECONDS, function()
        if char.pending and not char.pending.result then
            RequestBattlefieldScoreData()
        end
    end)
    UpdateStatistics()
    ns.BeginEncounters()
    CheckZone(true)
end

local handlers = {
    CURRENCY_DISPLAY_UPDATE = QueueRecord,
    BAG_UPDATE_DELAYED = QueueRecord,
    UPDATE_FACTION = QueueRecord,
    MAJOR_FACTION_RENOWN_LEVEL_CHANGED = QueueRecord,
    PVP_MATCH_COMPLETE = CompleteMatch,
    UPDATE_BATTLEFIELD_SCORE = ReadScore,
    UPDATE_BATTLEFIELD_STATUS = UpdateWaits,
}

function handlers.PLAYER_DEAD()
    local match = char.pending
    if match and not match.result then
        match.ownDeaths = (match.ownDeaths or 0) + 1
    end
end

-- Whether a loading screen is on or has just ended. The game then reports wrong values for a moment: after a
-- battleground on 2026-12-25 an item the player owns was missing.
function ns.IsTravelling() return isTravelling end

function handlers.PLAYER_LEAVING_WORLD() isTravelling = true end

function handlers.PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
    C_Timer.After(ARRIVE_SECONDS, function() isTravelling = false end)
    if isInitialLogin or isReloadingUi then
        C_Timer.After(SETTLE_SECONDS, function() Start(isInitialLogin) end)
    elseif ns.ready then
        CheckZone(false)
    end
end

function handlers.PLAYER_LOGOUT()
    -- Do not read values here: the bags are already gone, so all marks would count as spent.
    if ns.ready then
        UpdateClock()
    end
end

-- Called by Core.lua once the saved data is available.
function ns.StartRecorder()
    char = ns.OpenCharacter()
    char.side = UnitFactionGroup("player")
    if not char.firstSeen then
        -- Data from before 0.3.0 has no such field, but its seasons tell when it began.
        char.firstSeen = time()
        for _, season in pairs(char.seasons) do
            char.firstSeen = math.min(char.firstSeen, season.firstSeen)
        end
    end
    ns.char = char

    local frame = CreateFrame("Frame")
    for event in pairs(handlers) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
end

-- Change since the start of the battleground in progress, or nil without one.
function ns.GetMatchGain(key)
    local before = char.pending and char.pending.before[key]
    return before and char.last[key] and char.last[key] - before
end

-- Killing blows, honorable kills and deaths in the battleground in progress. The kills may be secret
-- values: show them with SetFormattedText, but do not compare, calculate or measure.
function ns.GetMatchKills()
    local info = C_PvP.GetScoreInfoByPlayerGuid(UnitGUID("player"))
    local killingBlows, kills = "?", "?"
    if not ns.IsSecret(info) and info then
        killingBlows, kills = info.killingBlows, info.honorableKills
    end
    return killingBlows, kills, char.pending and char.pending.ownDeaths or "?"
end

local function Signed(value)
    return (value > 0 and "+" or "") .. value
end

local function SortedKeys(data)
    local keys = {}
    for key in pairs(data) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    return keys
end

-- /fpc log: a plain view of the recorded data until the dashboard exists.
function ns.commands.log()
    if not ns.ready then
        ns.Print("still starting, try again in a few seconds.")
        return
    end
    ns.Print("this session, since " .. date("%H:%M", char.session.start))
    for _, key in ipairs(SortedKeys(char.session.totals)) do
        local entry = char.session.totals[key]
        if key:find("^time:") then
            print(("  %s: %d min"):format(key, math.floor(entry[1] / 60 + 0.5)))
        else
            print(("  %s: +%d -%d%s"):format(key, entry[1], entry[2], entry[3] and ", now " .. entry[3] or ""))
        end
    end

    ns.Print("battlegrounds recorded: " .. #char.matches .. (char.pending and ", one in progress" or ""))
    for index = math.max(1, #char.matches - 4), #char.matches do
        local match = char.matches[index]
        local gains = {}
        for _, key in ipairs(SortedKeys(match.gains)) do
            gains[#gains + 1] = key .. " " .. Signed(match.gains[key])
        end
        -- After a late join the match lasted longer than the player was in it.
        local own = math.floor((match.finish - match.start) / 60 + 0.5)
        local total = match.duration and math.floor(match.duration / 60 + 0.5)
        local minutes = own .. " min"
        if total and total - own >= 2 then
            minutes = ("played %d min of a %d min match"):format(own, total)
        end
        if match.queued then
            minutes = minutes .. (", queued %d min"):format(math.floor(match.queued / 60 + 0.5))
            local free = math.floor(ns.GetFreeQueue(match) / 60 + 0.5)
            if free < math.floor(match.queued / 60 + 0.5) then
                minutes = minutes .. (" (%d outside battlegrounds)"):format(free)
            end
        elseif match.queueSeen then
            minutes = minutes .. (", queue unknown (seen: %s)"):format(match.queueSeen)
        end
        print(("  %s %s (map %s): %s, %s, %s"):format(date("%d.%m. %H:%M", match.start), match.name,
            tostring(match.map), match.result, minutes, table.concat(gains, ", ")))
        if match.score then
            print(("    killing blows %s, honorable kills %s, deaths %s"):format(tostring(match.score.killingBlows),
                tostring(match.score.honorableKills), tostring(match.score.deaths)))
        end
        if match.ownDeaths then
            print(("    counted live: deaths %d"):format(match.ownDeaths))
        end
    end

    ns.Print("duels recorded: " .. #char.duels)
    for index = math.max(1, #char.duels - 4), #char.duels do
        local duel = char.duels[index]
        print(("  %s %s against %s (%s)%s, %s"):format(date("%d.%m. %H:%M", duel.finish), duel.result, duel.opponent,
            duel.class or "class unknown", duel.hasFled and ", fled" or "",
            duel.seconds and duel.seconds .. " s" or "duration unknown"))
    end

    ns.Print("fights in the open world recorded: " .. #char.fights)
    for index = math.max(1, #char.fights - 4), #char.fights do
        local fight = char.fights[index]
        print(("  %s %s %s (%s), %s%s%s"):format(date("%d.%m. %H:%M", fight.time), fight.result,
            fight.name or "unknown", fight.class or "class unknown", fight.place or "map " .. tostring(fight.map),
            fight.honor and ", honor " .. fight.honor or "", fight.isBlow and ", killing blow" or ""))
    end
end
