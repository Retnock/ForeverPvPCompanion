-- Goals of the player, in the order of their priority: what is saved, the steps on the way, forecasts and the
-- battleground that helps most. The page is in GoalsPage.lua.
-- Saved per character in ns.char.goals; a goal is one of
--   { kind = "item", id = item, had = number of pieces at first, only for consumables }
--   { kind = "rank", rank = 5 }
--   { kind = "rep", bg = key of a battleground, standing = 8 }
--   { kind = "honor", amount = 10000 }      { kind = "marks", bg = key, amount = 10 }
--   { kind = "quest", quest = ID, isFirst = whether a repeatable one was still new }
--   { kind = "week", week = 4 }             { kind = "legacy", key = of an entry in ns.GetLegacy() }
-- Reached goals move to ns.char.reachedGoals as { name, note, icon, letter, border, at }.
local _, ns = ...
local L = ns.L

local DAY = 24 * 60 * 60
local USUAL_DAYS = 14 -- the last days that tell how much the player usually plays
local MAX_REACHED = 100
local CHECK_SECONDS = 5
local READY_COLOR = { 0.18, 0.5, 0.24 }
-- Points from Neutral on, by the number of the standing. 21.000 and 42.000 are seen in game, the others are those of
-- Classic.
local STANDING_POINTS = { [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }

function ns.GetGoalKey(goal)
    if goal.kind == "item" then
        return "item" .. goal.id
    elseif goal.kind == "rep" then
        return "rep" .. goal.bg .. goal.standing
    elseif goal.kind == "marks" then
        return "marks" .. goal.bg .. goal.amount
    end
    return goal.kind .. (goal.rank or goal.amount or goal.quest or goal.week or goal.key)
end

local function GetSaved()
    ns.char.goals = ns.char.goals or {}
    return ns.char.goals
end

-- The player's own games -----------------------------------------------------------------------

-- The averages of a battleground, or of all without bg: { games, wins (a share), honor, seconds with the usual share
-- of queueing, realSeconds with the queues of its own games }, or nil before the first game.
-- data: ns.char, or the example of the help.
local function GetStats(bg, data)
    local games, wins, honor, seconds, realSeconds = 0, 0, 0, 0, 0
    local queueShare = ns.GetQueueShare()
    for _, match in ipairs(data.matches) do
        if match.result ~= "left" and (not bg or match.name == bg.name) then
            local played = match.finish - match.start
            games = games + 1
            wins = wins + (match.result == "win" and 1 or 0)
            honor = honor + math.max(0, match.gains.honor or 0)
            seconds = seconds + played * (1 + queueShare)
            realSeconds = realSeconds + played + (ns.GetFreeQueue(match) or played * queueShare)
        end
    end
    return games > 0 and { games = games, wins = wins / games, honor = honor / games, seconds = seconds / games,
        realSeconds = realSeconds / games } or nil
end

-- Seconds the player usually spends per day in battlegrounds and their queues, or nil.
local function GetUsualTime(data)
    local start = math.max(data.firstSeen, time() - USUAL_DAYS * DAY)
    local seconds = 0
    for hour, changes in pairs(data.hours) do
        if hour >= start - 3600 then
            seconds = seconds + (changes["time:bg"] and changes["time:bg"][1] or 0)
                + (changes["time:queue"] and changes["time:queue"][1] or 0)
        end
    end
    return seconds > 0 and seconds / math.max(1, (time() - start) / DAY) or nil
end

-- What a game of a battleground gives on average.
local function GetMarksPerGame(stats)
    local rewards = ns.RESULT_REWARDS
    return stats.wins * rewards.win.mark + (1 - stats.wins) * rewards.loss.mark
end

local function GetRankPerGame(bg, stats)
    return stats.wins * ns.GetResultReward("rank", bg, "win")
        + (1 - stats.wins) * ns.GetResultReward("rank", bg, "loss")
end

-- Steps ----------------------------------------------------------------------------------------

-- A step: { label, isDone, bar, text, hint, games, seconds, need = { kind, bg } }. need tells which battlegrounds
-- help; kind is "rank", "honor", "marks", "rep" or "games". context: what the goals share, see Evaluate.
-- urgency: seconds the step would take if its goal was the first one, -1 if everything for it is there.

-- Honor, marks and gold are used up: each goal takes what the goals before it have left.
local function CreateCostStep(context, key, amount)
    local owned = math.min(math.max(0, context.left[key]), amount)
    local missing, before = amount - owned, context.missing[key] or 0
    context.left[key] = context.left[key] - owned
    context.missing[key] = before + missing
    local step = { isDone = missing <= 0, bar = ns.CreateBar(owned, amount, ns.style.rank) }
    local total = math.min(ns.GetCurrency(key), amount)
    step.bar.reserved = total > owned and total / amount or nil
    step.urgency = total >= amount and -1 or 0
    local bg = ns.GetBattlegroundByKey(key)
    local users, earlier = context.users[key] or {}, {}
    context.users[key] = users
    for _, index in ipairs(users) do
        if index ~= context.index and index ~= earlier[#earlier] then
            earlier[#earlier + 1] = index
        end
    end
    users[#users + 1] = context.index
    if earlier[1] and not step.isDone then
        local isOne, goals = #earlier == 1, ns.FormatList(earlier)
        if bg then
            step.note = (isOne and L["Your %s marks go to goal %s first."] or L["Your %s marks go to goals %s first."])
                :format(bg.key:upper(), goals)
        elseif key == "gold" then
            step.note = (isOne and L["Your gold goes to goal %s first."]
                or L["Your gold goes to goals %s first."]):format(goals)
        else
            step.note = (isOne and L["Your honor goes to goal %s first."] or L["Your honor goes to goals %s first."])
                :format(goals)
        end
    end
    if key == "gold" then
        step.label, step.missingText = L["Gold"], L["Gold missing"]
        step.bar.text = ("%dg / %s"):format(math.floor(owned / 10000), ns.FormatMoney(amount))
        return step
    end
    local own = context.GetStats(bg)
    local stats = own or context.GetStats()
    local perGame = stats and (bg and GetMarksPerGame(stats) or stats.honor) or 0
    step.label, step.need = L["Honor"], { kind = "honor" }
    if bg then
        step.label, step.need = L["Marks"], { kind = "marks", bg = bg }
        step.bar.text = ("%d / %d %s"):format(owned, amount, L[bg.name])
        step.numbers = ("%d / %d %s"):format(owned, amount, bg.key:upper()) -- where space is scarce
    end
    if perGame > 0 and not step.isDone then
        step.games = math.ceil((before + missing) / perGame)
        step.seconds = step.games * stats.seconds
        step.urgency = total >= amount and -1 or math.ceil((amount - total) / perGame) * stats.seconds
        step.hint = before > 0 and not step.note and L["including what comes before"] or nil
    end
    return step
end

local function CreateRankStep(rank)
    local step = { label = L["Rank "] .. rank, short = L["Rank"], need = { kind = "rank" } }
    local info = ns.GetRankInfo()
    local earned = info and ns.GetRankPoints(info)
    local total = C_MajorFactions.GetTotalReputationForRenownLevel(ns.PVP_RANK_FACTION_ID, rank)
    step.isDone = info ~= nil and info.renownLevel >= rank
    if earned and total then
        step.bar = ns.CreateBar(math.min(earned, total), total, ns.style.rank)
    else
        step.text = L["unknown"]
    end
    if info and not step.isDone then
        step.games, step.seconds = ns.GetRankForecast(info, rank)
        if info.currentWeekProgressiveMaxLevel < rank then
            step.hint = L["This week only up to rank "] .. info.currentWeekProgressiveMaxLevel
        end
    end
    return step
end

-- target: optional, a number of points beyond the beginning of the standing.
local function CreateRepStep(bg, standing, target)
    local step = { label = ns.FormatStandingNeeded(standing, target), short = L["Rep"], need = { kind = "rep",
        bg = bg } }
    local reaction, points = ns.GetReaction(bg), ns.GetReputationPoints(bg)
    if not reaction then
        step.text = L["unknown"]
        return step
    end
    target = target or STANDING_POINTS[standing]
    step.isDone = reaction >= standing and points >= target
    if not step.isDone then
        step.bar = ns.GetReputationBar(bg)
        if standing > reaction + 1 then -- further than the next standing: everything from Neutral on
            step.bar = ns.CreateBar(math.max(0, points), target, step.bar.color)
        end
        step.games, step.seconds = ns.GetReputationForecast(bg, target)
    end
    return step
end

local function CreateLevelStep(needed)
    local level = UnitLevel("player")
    return { label = L["Level"], missingText = L["Level missing"], isDone = level >= needed,
        bar = ns.CreateBar(level, needed, ns.style.rank) }
end

-- Requirements and price of one item.
local function CreateItemSteps(context, item)
    local steps = {}
    if item.rank then
        steps[#steps + 1] = CreateRankStep(item.rank)
    end
    if item.source ~= "rank" then
        local standing = ns.GetStandingNumber(item.standing)
        steps[#steps + 1] = standing and CreateRepStep(ns.GetBattlegroundByKey(item.source), standing)
            or { label = L["Rep"], text = L["standing unknown"] }
    end
    if item.level and UnitLevel("player") < item.level then
        steps[#steps + 1] = CreateLevelStep(item.level)
    end
    for _, cost in ipairs(ns.GetCosts(item)) do
        steps[#steps + 1] = CreateCostStep(context, cost.key, cost.amount)
    end
    return steps
end

local function AreDone(steps)
    for _, step in ipairs(steps) do
        if not step.isDone then
            return false
        end
    end
    return true
end

-- Goals ----------------------------------------------------------------------------------------

-- Each fills in an entry: name, note, icon or letter or art, border, groups = { { title, steps, isDone, isReady } },
-- vendor or giver, isReached, isReady, readyText.
local READERS = {}

function READERS.item(entry, goal, context)
    local item = ns.GetItemByID(goal.id)
    if not item then
        entry.name = L["Unknown item"]
        return
    end
    entry.item, entry.name, entry.vendor = item, ns.FormatItemName(item), ns.GetVendor(item)
    local slot = L[item.type] or ns.GetSlotLabel(item.slot, true)
    entry.note = item.itemLevel and L["%s, item level %d"]:format(slot, item.itemLevel) or slot
    entry.icon, entry.border = C_Item.GetItemIconByID(item.id), ns.ITEM_QUALITIES[item.quality].border
    if goal.had then -- consumables are never finished, one more counts
        entry.isReached = C_Item.GetItemCount(item.id, true) > goal.had
    else
        entry.isReached = ns.IsItemOwned(item)
    end
    if entry.isReached then
        return
    end
    entry.readyText = L["Ready to buy"]
    local base = item.base
    if base then
        -- "Plate Gauntlets" in the color of the epic piece instead of "Lieutenant Commander's Plate Gauntlets".
        entry.shortName = ns.ITEM_QUALITIES[item.quality].text:format(ns.GetItemName(base))
        local group = { title = L["1  Blue item"], isDone = ns.IsItemOwned(base) }
        group.steps = group.isDone and {} or CreateItemSteps(context, base)
        group.isReady = not group.isDone and AreDone(group.steps)
        entry.groups[1] = group
        entry.groups[2] = { title = L["2  Upgrade"], steps = CreateItemSteps(context, item) }
        entry.isReady = group.isDone and AreDone(entry.groups[2].steps)
        entry.readyItem = entry.isReady and item or group.isReady and base or nil
    else
        entry.groups[1] = { title = L["Steps"], steps = CreateItemSteps(context, item) }
        entry.isReady = AreDone(entry.groups[1].steps)
        entry.readyItem = entry.isReady and item or nil
    end
end

local function ReadStep(entry, step)
    entry.groups[1] = { title = L["Steps"], steps = { step } }
    entry.isReached = step.isDone
end

local function ReadRank(entry, rank)
    entry.name, entry.letter = ns.GetRankName(rank), "R" .. rank
    entry.note = L["Rank"]
    ReadStep(entry, CreateRankStep(rank))
end

local function ReadRep(entry, bg, standing)
    entry.name = ("%s (%s)"):format(ns.GetStandingName(standing), bg.key:upper())
    entry.note, entry.art = ns.GetFactionName(bg), bg.art
    ReadStep(entry, CreateRepStep(bg, standing))
end

function READERS.rank(entry, goal) ReadRank(entry, goal.rank) end

function READERS.rep(entry, goal) ReadRep(entry, ns.GetBattlegroundByKey(goal.bg), goal.standing) end

function READERS.honor(entry, goal, context)
    local info = C_CurrencyInfo.GetCurrencyInfo(ns.HONOR_CURRENCY_ID)
    entry.name, entry.note = ns.Format(goal.amount) .. L[" Honor"], L["Saved honor"]
    entry.icon, entry.letter = info and info.iconFileID, "H"
    ReadStep(entry, CreateCostStep(context, "honor", goal.amount))
end

function READERS.marks(entry, goal, context)
    local bg = ns.GetBattlegroundByKey(goal.bg)
    entry.name, entry.note = L["%d %s marks"]:format(goal.amount, bg.key:upper()), L[bg.name]
    entry.icon = C_Item.GetItemIconByID(bg.mark)
    ReadStep(entry, CreateCostStep(context, goal.bg, goal.amount))
end

-- The weeks up to this one that are still to do, as each opens the next.
local function ReadWeeks(entry, last)
    entry.name, entry.note, entry.letter = L["Field of Honor: Week "] .. last, L["Quest"], "W" .. last
    local steps = {}
    for index, week in ipairs(ns.GetFieldOfHonor()) do
        if index <= last and week.state ~= "done" then
            local bg = week.bg
            steps[#steps + 1] = {
                label = L["Week "] .. index, short = index == last and week.unit or nil, text = week.name,
                    isInTurn = true,
                bar = week.state == "active" and week.needed > 0
                    and ns.CreateBar(week.done, week.needed, ns.style.rank) or nil,
                games = week.state == "ready" and 0 or week.gamesLeft,
                seconds = week.state == "ready" and 0 or week.secondsLeft,
                need = bg and { kind = "games", bg = bg } or nil,
                hint = week.state == "later" and L["not out yet"] or week.state == "ready" and L["Ready to turn in"]
                    or nil,
            }
            entry.giver = week.giver
            entry.isReady = index == last and week.state == "ready"
            if week.state == "ready" then -- told for each week, as it opens the next one
                entry.turnIn = { id = week.key, name = L["Field of Honor: Week "] .. index, giver = week.giver }
            end
            entry.openText = entry.openText or index < last and L["Week "] .. index .. L[" is next"]
                or week.state == "later" and L["not out yet"] or week.state == "active" and L["in progress"]
                    or L["Open"]
        end
    end
    entry.groups[1] = { title = L["Steps"], steps = steps }
    entry.isReached, entry.readyText = #steps == 0, L["Ready to turn in"]
end

function READERS.week(entry, goal) ReadWeeks(entry, goal.week) end

function READERS.quest(entry, goal, context)
    local quest = ns.GetQuestByID(goal.quest)
    entry.letter = "!"
    if not quest then
        entry.name = L["Unknown quest"]
        return
    end
    entry.name, entry.giver = quest.name, quest.giver
    entry.note = quest.bg and L[quest.bg.name] or quest.place or L["All battlegrounds"]
    entry.art = quest.bg and quest.bg.art
    local steps = {}
    if quest.kind == "marks" then
        for _, mark in ipairs((ns.GetQuestMarks(quest))) do
            steps[#steps + 1] = CreateCostStep(context, mark.bg.key, mark.needed)
        end
        entry.isReached = goal.isFirst and quest.state == "done"
        entry.isReady, entry.readyText = AreDone(steps), L["Ready to turn in"]
        entry.isRepeatable = not goal.isFirst
    else
        entry.isReached = quest.state == "done"
        entry.isReady, entry.readyText = quest.state == "ready", L["Ready to turn in"]
        entry.openText = quest.state == "locked" and L["needs something first"]
            or quest.state == "active" and L["in progress"] or L["Open"]
        if quest.state == "locked" or quest.state == "other" then
            for _, requirement in ipairs(ns.GetQuestRequirements(quest)) do
                steps[#steps + 1] = requirement.isStanding and CreateRepStep(quest.bg, quest.standing, quest.points)
                    or { label = requirement.text, isDone = requirement.isMet }
            end
        end
        steps[#steps + 1] = {
            label = L["Quest"], text = quest.objective, isDone = quest.state == "ready",
            bar = quest.state == "active" and quest.needed > 0
                and ns.CreateBar(quest.done, quest.needed, ns.style.rank) or nil,
            need = { kind = "games", bg = quest.bg },
        }
    end
    if entry.isReady then
        entry.turnIn = { id = "quest", name = quest.name, giver = quest.giver }
    end
    entry.groups[1] = { title = L["Steps"], steps = steps }
end

function READERS.legacy(entry, goal)
    for _, group in ipairs((ns.GetLegacy())) do
        for _, legacy in ipairs(group.entries) do
            if legacy.key == goal.key then
                if legacy.rank then
                    ReadRank(entry, legacy.rank)
                elseif legacy.bg then
                    ReadRep(entry, legacy.bg, 8)
                else
                    ReadWeeks(entry, legacy.week)
                end
                entry.note, entry.isReached = L["Legacy point"], legacy.isDone
            end
        end
    end
    entry.name = entry.name or L["Unknown legacy point"]
end

-- Whether a step tells more about what is missing. What the player has, but earlier goals use first, is not missing:
-- the goal only has to move up. So with enough honor for a piece its marks are shown, however long the honor takes.
local function IsMoreUrgent(step, other)
    local first, second = step.urgency or step.seconds or 0, other.urgency or other.seconds or 0
    if first == second then
        return (step.seconds or 0) > (other.seconds or 0)
    end
    return first > second
end

-- entry.main is the step for the bar of the goal, games and seconds are about the whole goal.
-- Steps run at the same time, since a game brings honor, marks, reputation and rank points together: the slowest one
-- decides. Only games in different battlegrounds, and quests that open each other, have to be added up.
local function AddForecast(entry, usualTime)
    local perBG, anywhere = {}, { games = 0, seconds = 0 }
    local isCovered = entry.readyText ~= nil and not entry.isReady
        and not (entry.item and entry.item.base and not ns.IsItemOwned(entry.item.base))
    local isUnknown = false -- one quest after the other, and the time of one is not known
    for _, group in ipairs(entry.groups) do
        for _, step in ipairs(group.steps) do
            if not step.isDone then
                isCovered = isCovered and step.urgency == -1
                entry.main = entry.main or step
                if IsMoreUrgent(step, entry.main) then
                    entry.main = step
                end
                if not step.games then
                    isUnknown = isUnknown or step.isInTurn == true
                else
                    local sum = anywhere
                    if step.need and step.need.bg then -- no need: duels that only have to be turned in
                        perBG[step.need.bg] = perBG[step.need.bg] or { games = 0, seconds = 0 }
                        sum = perBG[step.need.bg]
                    end
                    if step.isInTurn then
                        sum.games, sum.seconds = sum.games + step.games, sum.seconds + step.seconds
                    elseif step.seconds > sum.seconds then
                        sum.games, sum.seconds = step.games, step.seconds
                    end
                end
            end
        end
    end
    -- It would be ready if it was the first goal: everything is there, but goes to earlier goals.
    entry.isCovered = isCovered and entry.main ~= nil
    local games, seconds = 0, 0
    for _, sum in pairs(perBG) do
        games, seconds = games + sum.games, seconds + sum.seconds
    end
    if anywhere.seconds > seconds then
        games, seconds = anywhere.games, anywhere.seconds
    end
    if games > 0 and not isUnknown then
        entry.games, entry.seconds = games, seconds
        entry.days = usualTime and math.max(1, math.ceil(seconds / usualTime)) or nil
    end
end

local function Evaluate(goals, data)
    data = data or ns.char
    local cache = {}
    local context = {
        left = {},    -- by currency: what no goal has taken yet
        missing = {}, -- by currency: what the goals so far still have to earn
        users = {},   -- by currency: the places of the goals so far that need it
        GetStats = function(bg)
            local key = bg and bg.key or "all"
            if cache[key] == nil then
                cache[key] = GetStats(bg, data) or false
            end
            return cache[key] or nil
        end,
    }
    for _, currency in ipairs(ns.CURRENCIES) do
        context.left[currency.key] = ns.GetCurrency(currency.key)
    end
    local usualTime = GetUsualTime(data)
    local entries = {}
    for index, goal in ipairs(goals) do
        local entry = { goal = goal, key = ns.GetGoalKey(goal), index = index, groups = {} }
        context.index = index
        READERS[goal.kind](entry, goal, context)
        AddForecast(entry, usualTime)
        entries[index] = entry
    end
    return entries, context
end

local cached, cachedAt, cachedContext
local exampleOf, exampleGoals, exampleContext

local function Forget() cachedAt = nil end

-- All goals in their order, see READERS and AddForecast for what an entry has. While an empty page is explained, these
-- are the goals of the example (Help.lua), except with isOwn.
function ns.GetGoals(isOwn)
    local example = not isOwn and ns.helpExample
    if example and example.goals then
        if exampleOf ~= example then
            ns.evaluatedExample = example -- for the functions of other files that read the player's own values
            exampleGoals, exampleContext = Evaluate(example.goals, example)
            ns.evaluatedExample = nil
            exampleOf = example
        end
        return exampleGoals, exampleContext
    end
    if cachedAt ~= time() or cached.char ~= ns.char then
        cached, cachedContext = Evaluate(GetSaved())
        cached.char, cachedAt = ns.char, time()
    end
    return cached, cachedContext
end

function ns.HasGoal(key)
    for index, goal in ipairs(GetSaved()) do
        if ns.GetGoalKey(goal) == key then
            return true, index
        end
    end
    return false
end

-- What a goal would look like in the list, before it is added.
function ns.PreviewGoal(goal, isFirst)
    local goals = { unpack(GetSaved()) }
    table.insert(goals, isFirst and 1 or #goals + 1, goal)
    return Evaluate(goals)[isFirst and 1 or #goals]
end

local function Changed()
    Forget()
    ns.UpdateDashboard()
    ns.UpdateMini()
end

-- What the player can do for a goal right now: { id, item } to buy, or { id, name, giver } to turn in a quest.
local function GetReady(entry)
    local item = entry.readyItem
    return item and { id = item.id, item = item } or entry.turnIn
end

function ns.AddGoal(goal, isFirst)
    if ns.HasGoal(ns.GetGoalKey(goal)) then
        return
    end
    local entry = ns.PreviewGoal(goal, isFirst)
    local ready = GetReady(entry)
    goal.reminders = {}
    if ready then
        ns.SetReminder(goal.reminders, ready.id, "later") -- the player sees it right now
    end
    table.insert(GetSaved(), isFirst and 1 or #GetSaved() + 1, goal)
    Changed()
end

local function GetMessageKey(key, id) return ("goal:%s:%s"):format(key, id) end

-- What the player chose for the messages of a goal, except for id, see GetReady: "never" stays unless the goal is gone.
local function ForgetReminders(goal, key, id)
    for other, reminder in pairs(goal.reminders or {}) do
        if other ~= id and (not id or reminder ~= "never") then
            goal.reminders[other] = nil
            ns.DropMessage(GetMessageKey(key, other))
        end
    end
end

function ns.RemoveGoal(key)
    local _, index = ns.HasGoal(key)
    if index then
        ForgetReminders(table.remove(GetSaved(), index), key)
        Changed()
    end
end

-- target: the place it gets; the goals in between move by one.
function ns.MoveGoal(index, target)
    local goals = GetSaved()
    if index ~= target and goals[index] and goals[target] then
        table.insert(goals, target, table.remove(goals, index))
        Changed()
    end
end

-- For the buttons "Set as goal".
function ns.CreateItemGoal(item)
    return { kind = "item", id = item.id,
        had = item.group == "consumables" and C_Item.GetItemCount(item.id, true) or nil }
end

-- entry: of the page "Quests & Legacy".
function ns.CreateQuestGoal(entry)
    if entry.kind == "week" then
        return { kind = "week", week = entry.week }
    elseif entry.kind == "legacy" then
        return { kind = "legacy", key = entry.key }
    end
    return { kind = "quest", quest = entry.quest, isFirst = entry.kind == "marks" and entry.state ~= "done" or nil }
end

-- Marks or honor that the goals still use: the amount and the first goal that needs them, or nil.
function ns.GetGoalNeed(key)
    local amount, indices = 0, {}
    local function Add(entry, more)
        amount = amount + more
        if indices[#indices] ~= entry.index then
            indices[#indices + 1] = entry.index
        end
    end
    for _, entry in ipairs(ns.GetGoals()) do
        local item = entry.item
        for _, part in ipairs(item and { item, item.base } or {}) do
            if not ns.IsItemOwned(part) or part.group == "consumables" then
                for _, cost in ipairs(ns.GetCosts(part)) do
                    if cost.key == key then
                        Add(entry, cost.amount)
                    end
                end
            end
        end
        if entry.goal.kind == "marks" and entry.goal.bg == key then
            Add(entry, entry.goal.amount)
        end
    end
    return amount > 0 and amount, indices
end

ns.COVERED = ns.CreateShade("|cffc4c2cc%s|r") -- grey, but still readable on a grey bar

-- Games and seconds until the step of the bar is done, or nil. Quests that open each other count together.
local function GetMainForecast(entry)
    local main = entry.main
    if not main or main.isInTurn then
        return entry.games, entry.seconds
    end
    return main.games, main.seconds
end

-- "~213 BGs, ~62h", "Ready to buy" or what else there is to say. It belongs to the bar next to it; isWhole: until the
-- goal is reached, where there is no bar.
function ns.FormatGoalForecast(entry, isWhole)
    if entry.isReady then
        return ns.ui.GREEN:format(entry.readyText)
    elseif entry.isCovered and not isWhole then
        return ns.COVERED:format(entry.readyText)
    end
    local games, seconds = entry.games, entry.seconds
    if not isWhole then
        games, seconds = GetMainForecast(entry)
    end
    if games then
        return ns.FormatForecast(games, seconds)
    end
    return entry.openText or entry.main and entry.main.missingText or L["no forecast yet"]
end

-- "about 2 days" until the goal is reached. Empty if unknown, or if the forecast above it is only about one step.
function ns.FormatGoalDays(entry)
    local _, seconds = GetMainForecast(entry)
    if entry.isReady or entry.isCovered or not entry.days or not seconds or entry.seconds > seconds then
        return ""
    end
    return entry.days == 1 and L["about 1 day"] or L["about %s days"]:format(ns.Format(entry.days))
end

-- The step to show (see IsMoreUrgent) as a bar with its name and numbers: "Honor 4,1k / 7,5k". Green once the goal is
-- ready, grey if it would be ready as the first one.
function ns.GetGoalBar(entry)
    if entry.isReady then
        return { fraction = 1, text = entry.readyText, color = READY_COLOR }
    elseif entry.isCovered then
        return { fraction = 0, reserved = 1, text = ns.COVERED:format(entry.readyText), color = ns.style.rank }
    end
    local main = entry.main or {}
    if not main.bar then
        return { fraction = 0, text = main.text or main.label or "", color = ns.style.rank }
    end
    return { fraction = math.min(1, main.bar.fraction), color = main.bar.color, reserved = main.bar.reserved,
        text = (main.short or main.label) .. " " .. (main.numbers or main.bar.text) }
end

-- The first goals as rows of ns.CreateTable for the mini view and the tooltip, as many as the options say: name, then a
-- bar with the slowest step and the forecast, like the rank. Above them a heading: "Goals", or "Goals   3 of 7" if
-- there are more. Empty without goals. The mini view leaves out the forecast, to stay narrow (hasForecast).
function ns.GetGoalRows(hasForecast)
    local goals, rows = ns.GetGoals(not ns.miniExplained), {} -- see Help.lua
    local count = math.min(#goals, ns.db.mini.goalCount)
    if count > 0 then
        rows[1] = { text = ns.COLORS.heading:format(L["Goals"])
            .. (count < #goals and L["   %d of %d"]:format(count, #goals) or "") }
    end
    for index = 1, count do
        local entry = goals[index]
        local bar = ns.GetGoalBar(entry)
        if not entry.isReady and not (entry.main and entry.main.bar) then
            bar.text = "" -- a sentence would make the window wide
        end
        -- "in progress" or "Week 3 is next" says nothing new next to a bar with numbers.
        local isPlain = entry.isReady or entry.isCovered
            or bar.text ~= "" and (not hasForecast or not entry.games and entry.openText ~= nil)
        rows[index + 1] = { text = entry.shortName or entry.name, bar = bar, canShrink = true,
            right = not isPlain and ns.FormatGoalForecast(entry) or nil }
    end
    return rows
end

-- The best battleground ------------------------------------------------------------------------

-- How much a battleground brings for a step, per second. nil: it does not help or there are no own games.
local function GetPace(need, bg, stats)
    if need.bg then
        return need.bg == bg and 1 or nil -- there is no other one to compare with
    elseif not stats then
        return nil
    end
    return (need.kind == "rank" and GetRankPerGame(bg, stats) or stats.honor) / stats.realSeconds
end

-- The battleground that brings the goals forward fastest: for each goal its slowest step counts, compared with the
-- best battleground for it; goals further up count more. Returns { bg, goals = numbers of the goals it is best for },
-- or nil and the reason.
function ns.GetBestBattleground()
    local entries, context = ns.GetGoals()
    if not entries[1] then
        return nil, L["Set a goal first."]
    end
    local known = 0
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        known = known + (context.GetStats(bg) and 1 or 0)
    end
    if known < 2 then
        return nil, L["Not known yet: play two different battlegrounds, so they can be compared."]
    end
    local scores, goals = {}, {}
    for index, entry in ipairs(entries) do
        local need, paces, best = entry.main and entry.main.need, {}, 0
        for _, bg in ipairs(need and not entry.isReady and ns.BATTLEGROUNDS or {}) do
            paces[bg] = GetPace(need, bg, context.GetStats(bg))
            best = math.max(best, paces[bg] or 0)
        end
        for bg, pace in pairs(paces) do
            if best > 0 then
                scores[bg] = (scores[bg] or 0) + pace / best / index
                if pace == best then
                    goals[bg] = goals[bg] or {}
                    table.insert(goals[bg], index)
                end
            end
        end
    end
    local winner
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        if (scores[bg] or 0) > (winner and scores[winner] or 0) then
            winner = bg
        end
    end
    if not winner then
        return nil, L["None of your goals needs a battleground right now."]
    end
    return { bg = winner, goals = goals[winner] or {} }
end

-- Reached goals --------------------------------------------------------------------------------

-- Newest first.
function ns.GetReachedGoals()
    ns.char.reachedGoals = ns.char.reachedGoals or {}
    return ns.char.reachedGoals
end

-- By goal: the id of what was ready at the last check (see GetReady), false for nothing. Only what is the
-- same twice counts, since the game reports wrong values for a moment around a loading screen.
local lastReady = {}
local isNewSession = true

-- The chat tells it only the first time, the message on the screen as often as the player wants.
local function TellReady(entry, ready)
    local reminders = entry.goal.reminders
    if not ns.db.warnings.goals or not ns.IsReminderDue(reminders, ready.id) then
        return
    end
    local place = ready.item and ns.GetVendor(ready.item) or ready.giver
    if not reminders[ready.id] then
        reminders[ready.id] = 0
        ns.Print((ready.item and L["you can buy %s now: %s, %s"]
            or L["you can turn in %s now: %s, %s"]):format(ready.item and ns.FormatItemName(ready.item) or ready.name,
                place.name, place.place))
    end
    local key = GetMessageKey(entry.key, ready.id)
    local function OnRemind(choice) ns.SetReminder(reminders, ready.id, choice) end
    if ready.item then
        ns.ShowGoalReady(ready.item, entry.key, key, OnRemind)
    else
        ns.ShowQuestReady(entry, ready, key, OnRemind)
    end
end

-- Ticks off what is reached and tells when something can be bought or turned in, but not in a
-- battleground.
function ns.CheckGoals()
    if not ns.ready or ns.IsTravelling() then
        return
    end
    if isNewSession then
        isNewSession = false
        for _, goal in ipairs(GetSaved()) do
            goal.announced, goal.reminders = nil, goal.reminders or {} -- announced: until 0.6.0
            ns.RenewReminders(goal.reminders)
        end
    end
    Forget()
    local isChanged = false
    for _, entry in ipairs(ns.GetGoals(true)) do
        local goal = entry.goal
        if entry.isReached then
            isChanged = true
            local _, index = ns.HasGoal(entry.key)
            ForgetReminders(table.remove(GetSaved(), index), entry.key)
            local reached = ns.GetReachedGoals()
            table.insert(reached, 1, { name = entry.name, note = entry.note, icon = entry.icon,
                letter = entry.letter, border = entry.border, art = entry.art, at = time() })
            reached[MAX_REACHED + 1] = nil
            if ns.db.warnings.goals then
                ns.ShowGoalReached(entry)
            end
        elseif not ns.char.pending then
            local ready = GetReady(entry)
            local id = ready and ready.id or false
            local base = entry.item and entry.item.base
            goal.hadBase = goal.hadBase or base and ns.IsItemOwned(base) or nil
            local isKnown = lastReady[entry.key] == id
            lastReady[entry.key] = id
            -- The blue piece is never suggested again to somebody who had it.
            if ready and goal.hadBase and ready.item and ready.item == base then
                ready, id = nil, false
            end
            if isKnown then
                ForgetReminders(goal, entry.key, id or 0) -- 0: nothing is ready
                if ready then
                    TellReady(entry, ready)
                end
            end
        end
    end
    if isChanged then
        Changed()
    end
end

-- Called by Core.lua once the saved data is available.
function ns.StartGoals()
    C_Timer.NewTicker(CHECK_SECONDS, ns.CheckGoals)
end
