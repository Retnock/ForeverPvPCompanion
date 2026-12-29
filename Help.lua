-- The speech bubbles of the addon help: they explain a page of the dashboard, or a window outside of it, one part after
-- the other. The rest of the dashboard or of the screen is dark meanwhile. A page without records of its own shows
-- example values for that time, a window always shows its example.
-- Positions are measured from the top left corner of the dashboard or the screen; y is positive downwards.
local _, ns = ...
local L = ns.L

local GameTooltip = ns.GameTooltip -- readable in every style
local ui = ns.ui
local MEDIA = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\"
local BUBBLE_WIDTH, INNER = 320, 292
local GAP = 12 -- between the part and its bubble, room for the arrow
local BORDER = 8 -- to the edge of the window
local NUMBER_SIZE = 18
local EXAMPLE_DAYS = 10

ns.HELP_LEVEL = 60 -- of the bubbles, above everything in the window

-- The bubbles by page. area: names of ui.regions, which are framed together; those that are not shown do not count, and
-- without any the bubble is left out. part: { x, y, width, height } inside the first of them, instead of all of it, or a
-- function that gets the size of the area and returns these four. view: see VIEWS.
-- Texts as in GuideTexts.lua.
local BUBBLES = {
    overview = {
        { title = "Time range", area = { "ranges" },
          text = "Everything here counts only this time, and other windows can follow it. A star means that it began before you "
              .. "installed the addon, so older values are missing." },
        { title = "Rank and forecast", area = { "overview.rank" },
          text = "Your way to the next [rank]. The lighter part of the bar came in the chosen time. At the top right: how many "
              .. "battlegrounds you still need for the next rank, worked out from your own games." },
        { title = "Marks", area = { "overview.marks" },
          text = "How many [marks|mark] you have of each battleground. Move the mouse over them to see what you gained and spent." },
        { title = "Your progress", area = { "overview.rankChart", "overview.honorChart" },
          text = "Move the mouse along a curve to read each hour, day or week. At the top right you switch between the honor you own "
              .. "and what you gained." },
        { title = "Goals and last battlegrounds", area = { "overview.goals", "overview.lastGames" },
          text = "The first three of your goals and your newest games. A click opens the goal or the game." },
    },
    goals = {
        { title = "Best battleground now", area = { "goals.best" },
          text = "The battleground that brings your goals forward fastest, worked out from your own games. The first goals count most." },
        { title = "The order matters", area = { "goals.list" }, part = { 6, 6, 504, 126 },
          text = "[Honor] and [marks|mark] go to the first goal, then to the next one. Drag a goal to another place or use the arrows." },
        { title = "What the bar shows", area = { "goals.list" }, part = { 6, 69, 504, 63 },
          text = "The step that takes longest, next to it how long. Grey means: you have it, but earlier goals use it first. Move the "
              .. "goal up to buy it first." },
        { title = "All steps", area = { "goals.details" },
          text = "Everything the chosen goal still needs, with a forecast for each step. They run at the same time, as one game brings "
              .. "honor, marks and reputation together." },
        { title = "Choose a goal", area = { "goals.add" },
          text = "A piece of gear, a rank, reputation, honor, marks, a quest or a legacy point. Reached goals are ticked off by themselves." },
        { title = "New goal", view = "form", area = { "goals.form" }, part = { 8, 30, 244, 64 },
          text = "First the kind of the goal. For an item or a quest you find links here to the pages Gear and Quests & Legacy, where you "
              .. "click \"Set as goal\"." },
        { title = "Before you add it", view = "form", area = { "goals.form" }, part = { 8, 374, 244, 90 },
          text = "The forecast tells how long it takes, before you decide. \"First\" puts the goal at the top of your list, so it gets your "
              .. "honor and marks before all others." },
    },
    gear = {
        { title = "Find what you want", area = { "gear.category", "gear.grouping" },
          text = "On the left what you look for, on the right how it is sorted. \"Status\" shows first what you can buy now. The row below "
              .. "shows what you own and lists only what costs that currency." },
        { title = "Your set", area = { "gear.set" },
          text = "On the left the [blue piece|bluepiece], on the right its [epic version|upgrade] with the rank it needs. What you own "
              .. "is in color and has a green tick. Move the mouse over the counts at the top to see what is still missing." },
        { title = "Signs on the icons", area = { "gear.page" }, part = { 14, 563, 560, 22 },
          text = "Gold coins: you can buy it right now. A tick: you own it. A violet number: it is a goal, at this place of your list." },
        { title = "Details", area = { "gear.details" },
          text = "Price, what it requires, and the vendor with a map. \"Set as goal\" tells you how long it takes, \"Try on\" shows it on "
              .. "your character." },
        { title = "Search", area = { "gear.search" },
          text = "By name, slot, rank, vendor, place or battleground. It looks through all items for the chosen class." },
    },
    quests = {
        { title = "Three views", area = { "quests.views" },
          text = "[Field of Honor|field] are the weekly quests with many rank points. Battlegrounds has all other PvP quests, Legacy your "
              .. "[legacy points|legacy] from PvP." },
        { title = "White and grey", area = { "quests.list" },
          text = "White: you can do it now. Grey: something is still missing, the right side tells what. A green tick: completed." },
        { title = "What to show", area = { "quests.levels", "quests.done" },
          text = "Violet means switched on. \"Completed\" shows finished quests, \"All levels\" those for other levels, too." },
        { title = "Details", area = { "quests.details" },
          text = "What a quest asks for and gives, and who has it. If it takes [marks|mark] one of your goals needs, you are warned here." },
        { title = "Search", area = { "quests.search" },
          text = "Looks through all three views at once: names, rewards, quest givers, places." },
    },
    battlegrounds = {
        { title = "One card for each", area = { "battlegrounds.card1", "battlegrounds.card2", "battlegrounds.card3",
            "battlegrounds.card4" },
          text = "Wins and losses, the newest games, average honor per game and per hour, and your way to the next [standing]. A click "
              .. "shows only this battleground, a second one all again." },
        { title = "Your games", area = { "battlegrounds.list" },
          text = "Click a column title to sort. The buttons on top show only wins or only losses." },
        { title = "Average and record", area = { "battlegrounds.details" },
          text = "Without a chosen game: your average and your highest value, and what a win and a loss bring. A click on a record opens "
              .. "its game. With a game: this game next to your average." },
    },
    duels = {
        { title = "By class", area = { "duels.card1", "duels.card2", "duels.card3", "duels.card4", "duels.card5",
            "duels.card6", "duels.card7", "duels.card8", "duels.card9" },
          text = "How you do against each class. A click shows only this one, a second click all again." },
        { title = "Your duels", area = { "duels.groups", "duels.list" },
          text = "Grouped by week and day. A click on such a line opens or closes it. \"Group by\" makes groups of players or zones instead." },
        { title = "Search", area = { "duels.search" }, text = "Type the name of a player or a zone. The cross shows everything again." },
        { title = "Sums and single duels", area = { "duels.details" },
          text = "The sums of everything on the left. Click a duel for all about it, click a player to see only duels with them." },
    },
    world = {
        { title = "Hot spots", area = { "world.card1", "world.card2", "world.card3", "world.card4" },
          text = "The zones where you fought most. A click shows only this zone, a second click all again." },
        { title = "Your fights", area = { "world.groups", "world.list" },
          text = "Kills and deaths by players outside battlegrounds, grouped by week and day. A click on such a line opens or closes it. The game "
              .. "does not always tell who it was." },
        { title = "Search", area = { "world.search" }, text = "Type the name of a player or a zone. The cross shows everything again." },
        { title = "Sums and single fights", area = { "world.details" },
          text = "The sums of everything on the left. Click a fight for all about it, click a player to see only fights with them." },
    },
    history = {
        { title = "What counts", area = { "history.page" }, part = { 330, 86, 476, 28 },
          text = "Only what is lit is counted, everywhere on this page. A right-click switches on only this one." },
        { title = "The calendar", area = { "history.calendar" },
          text = "Every day of the season. The stronger the violet, the more. The row above it decides what the days show: wins and losses, honor "
              .. "and so on." },
        { title = "Choose days", area = { "history.calendar" }, part = { 3, 56, 0, 344 },
          text = "Click a day, the date on the left for its week, a weekday in the top row for all of them, or \"Season\" in the corner "
              .. "for everything. The same click again takes it back. Ctrl adds one more, Shift all in between." },
        { title = "Compare", area = { "history.details" },
          text = "Your choice next to your average, or next to other days. A right-click on a day, a week or a weekday compares with exactly "
              .. "that one. Green means better." },
        { title = "Records", view = "records", area = { "history.views" }, text = "The second view of this page: your best "
              .. "from the whole time, without choosing any days." },
        { title = "Your best", view = "records", area = { "history.records" }, part = { 18, 118, 784, 192 },
          text = "Your best day, week and game. A click opens it. What is lit at the top right counts." },
        { title = "In a row", view = "records", area = { "history.streaks" },
          text = "How often you won or lost in a row, in each battleground and in duels, and where you stand now. Next to it your records in "
              .. "duels and in the open world." },
    },

    -- Windows outside of the dashboard, see WINDOWS.
    helpMini = {
        { title = "Mini view", area = { "mini.window" },
          text = "Stays on the screen while you play. You choose what it shows, outside and inside of battlegrounds. Drag it to where you "
              .. "want it." },
        { title = "Time range", area = { "mini.range" },
          text = "What you gained and won counts in this time. A click shows the next one: day, week or season." },
        { title = "Rank and honor", area = { "mini.overall" },
          text = "R5 means rank 5. The bar leads to the next rank, \"~26 BGs\" is how many battlegrounds you still need for it. The lighter "
              .. "part of the bar and the numbers in brackets came in the chosen time." },
        { title = "Battlegrounds", area = { "mini.battlegrounds" },
          text = "Wins and losses, time, [marks|mark] and [reputation] of each battleground. A click opens its page." },
        { title = "Goals", area = { "mini.goals" },
          text = "The first goals of your list, each with the step that takes longest. Grey goes to earlier goals first." },
        { title = "Windows of their own", area = { "mini.battlegrounds" }, part = { 0, -9, 0, 9 },
          text = "With the mouse here, a small handle appears on the line. A click gives the section below it a window of its own. Drag it "
              .. "back to put it back." },
        { title = "Settings", area = { "mini.window" }, part = function(width) return 0, 0, width, ns.TITLE_BAR_HEIGHT end,
          text = "A right-click anywhere on the mini view opens its settings. Its size changes with the corner at the bottom right, which "
              .. "appears with the mouse." },
    },
    helpCompanion = {
        { title = "This battleground", area = { "mini.current" },
          text = "What this game brought so far: [reputation], time, [honor], and KB / HK / D for [killing blows|blow], [honorable "
              .. "kills|kill] and deaths." },
        { title = "Who wins, and when", area = { "mini.objectives.1" },
          text = "Worked out from points and bases. \"We need 3 to win\": with three bases your side wins from now on. A click tells your team." },
        { title = "Bases", area = { "mini.objectives.2" },
          text = "A tile for each [base] in the color of its side. One that fills up is under [attack|assault], and the clock tells when it "
              .. "changes its owner. A right-click tells your team." },
        { title = "Callouts: where", area = { "mini.callouts.1" },
          text = "The place your callout is about. It is the one you stand at, until you click another tile." },
        { title = "Callouts: what", area = { "mini.callouts.2", "mini.callouts.3" },
          text = "A click tells your team, for example \"Stables: 3 [inc]!\" or \"[OMW]: Stables!\". Also during a fight, and with hotkeys. "
              .. "Nothing is ever sent by itself." },
        { title = "The other battlegrounds", area = { "mini.objectives", "mini.callouts" },
          text = "It always fits the battleground: [Warsong Gulch|wsg] shows who carries the flags, [Alterac Valley|av] all towers and "
              .. "graveyards, [Darkspear Islands|di] bases and the flag." },
        { title = "A window of its own", area = { "mini.companion" }, part = { 0, -9, 0, 9 },
          text = "The handle on this line gives objectives and callouts a window of their own, with its own size and opacity." },
    },
    helpMap = {
        { title = "Map", area = { "map.window" },
          text = "The whole battleground. It opens by itself when you enter one. Drag it to where you want it: each battleground remembers its "
              .. "own place and size." },
        { title = "Under attack", area = { "map.smith" },
          text = "The clock tells when this base changes its owner. The other bases show who holds them." },
        { title = "Your team", area = { "map.window" }, part = function(width, height) return 6, 6, width - 12, height / 2 end,
          text = "In a battleground you see your team as dots and yourself as an arrow. Move the mouse over the dots for the names. The game "
              .. "does not tell where enemies are, only who carries a flag." },
        { title = "Zoom", area = { "map.window" }, part = function(width, height) return 6, height / 2, width - 12, height / 2 - 6 end,
          text = "The mouse wheel makes the map larger. Then drag it to move it, a right-click shows all of it again." },
        { title = "Size", area = { "map.window" }, part = function(width, height) return width - 22, height - 22, 22, 22 end,
          text = "With the mouse here, a corner appears that changes the size of the window." },
    },
    helpMessages = {
        { title = "Summary", area = { "summary.window" },
          text = "Opens after each battleground and closes by itself, but not while the mouse is over it." },
        { title = "This game", area = { "summary.row1", "summary.row2" },
          text = "What this battleground brought, in grey below it your average there." },
        { title = "Rank and reputation", area = { "summary.row3", "summary.row4" },
          text = "Three shades: the brightest part came from this game, the next one in the chosen time, the rest is older." },
        { title = "Messages", area = { "messages.toast1", "messages.toast2", "messages.toast3", "messages.toast4" },
          text = "They tell you that a goal is reached, that you can buy something, or that you are close to a [cap]. Never inside a "
              .. "battleground. A click opens the page, a right-click closes the message." },
        { title = "Remind me", area = { "messages.choices1", "messages.choices2", "messages.choices3", "messages.choices4" },
          text = "When this message comes back. Without a choice it is in 30 minutes." },
    },
}
ns.Localize(BUBBLES)

-- Pages with several views: functions that open the view of a bubble, or that of the player with nil. The first view is
-- that of bubbles without one.
local VIEWS = {
    history = { first = "calendar", Set = function(view) ns.SetHistoryHelpView(view) end },
    goals = { first = "list", Set = function(view) ns.SetGoalsHelpView(view) end },
}

-- Pages whose bubbles need a certain time range: only a season has groups for certain.
local RANGES = { duels = "season", world = "season" }

-- Example values -------------------------------------------------------------------------------

local EXAMPLE_GAMES = { -- battleground, won, minutes, honor, rep, killing blows, honorable kills, deaths, damage, healing
    { "wsg", true, 14, 412, 148, 4, 31, 3, 48200, 2100 }, { "ab", false, 17, 236, 22, 3, 24, 6, 39500, 1800 },
    { "ab", true, 19, 398, 60, 5, 38, 4, 61200, 2600 }, { "di", true, 16, 371, 80, 6, 29, 2, 57300, 900 },
    { "av", true, 22, 644, 1037, 2, 57, 3, 40100, 5200 }, { "wsg", false, 21, 187, 40, 2, 19, 7, 33900, 1500 },
    { "di", false, 15, 214, 35, 3, 17, 5, 36700, 1200 }, { "ab", true, 18, 421, 70, 7, 41, 3, 66800, 3100 },
}
local EXAMPLE_PLAYERS = { { "Grom Hellscream", "WARRIOR" }, { "Sylvanas Windrunner", "HUNTER" }, { "Malfurion Stormrage", "DRUID" },
    { "Sylvanas Windrunner", "HUNTER" }, { "Garona Halforcen", "ROGUE" }, { "Grom Hellscream", "WARRIOR" }, { "Garona Halforcen", "ROGUE" },
    { "Malfurion Stormrage", "DRUID" }, { "Sylvanas Windrunner", "HUNTER" }, { "Garona Halforcen", "ROGUE" } }
local EXAMPLE_ZONES = { 1434, 1417, 1434, 1440, 1434, 1417 } -- from the game table UiMap

-- Two pieces the character does not own yet, and a rank.
local function GetExampleGoals()
    local goals = {}
    local set, info = ns.GetGearSets(select(2, UnitClass("player")))[1], ns.GetRankInfo()
    for _, piece in ipairs(set and ns.GetSetPieces(set) or {}) do
        if #goals < 2 and not ns.IsItemOwned(piece.blue) and not ns.IsItemOwned(piece.epic) then
            goals[#goals + 1] = { kind = "item", id = piece.blue.id }
        end
    end
    if info and info.renownLevel < info.maxLevel then
        goals[#goals + 1] = { kind = "rank", rank = info.renownLevel + 1 }
    end
    return goals
end

-- The same fields as ns.char, as far as the pages read them, spread over the time from start until now.
local function CreateExample(start)
    local finish, season = time(), GetCurrentArenaSeason()
    start = math.max(start, finish - EXAMPLE_DAYS * 24 * 60 * 60)
    local data = { isExample = true, matches = {}, duels = {}, fights = {}, hours = {}, seasons = {}, stats = {},
        last = ns.char.last, firstSeen = start }
    local function Add(stamp, key, amount)
        local hour = math.max(start, stamp - stamp % 3600)
        data.hours[hour] = data.hours[hour] or {}
        local change = data.hours[hour][key] or { 0, 0, 0 }
        data.hours[hour][key] = change
        change[1] = change[1] + amount
    end
    local function GetStamp(index, count) return math.floor(start + (finish - start) * (index - 0.5) / count) end

    for index, game in ipairs(EXAMPLE_GAMES) do
        local bg, result = ns.GetBattlegroundByKey(game[1]), game[2] and "win" or "loss"
        local stamp, seconds = GetStamp(index, #EXAMPLE_GAMES), game[3] * 60
        local gains = { honor = game[4], ["rep:" .. bg.key] = game[5],
            rank = ns.GetResultReward("rank", bg, result), ["mark:" .. bg.key] = ns.GetResultReward("mark", bg, result) }
        data.matches[index] = { isExample = true, name = bg.name, start = stamp, finish = stamp + seconds, season = season,
            result = result, queued = 180, gains = gains, ownDeaths = game[8], score = { killingBlows = game[6],
            honorableKills = game[7], deaths = game[8], damageDone = game[9], healingDone = game[10] } }
        for key, amount in pairs(gains) do
            Add(stamp, key, amount)
        end
        Add(stamp, "time:bg", seconds)
        Add(stamp, "time:queue", 180)
    end
    for index, player in ipairs(EXAMPLE_PLAYERS) do
        local stamp, map = GetStamp(index, #EXAMPLE_PLAYERS), EXAMPLE_ZONES[(index - 1) % #EXAMPLE_ZONES + 1]
        data.duels[index] = { finish = stamp, season = season, opponent = player[1], class = player[2],
            result = index % 3 == 0 and "loss" or "win", seconds = 40 + index * 13, level = 60, map = map }
        local isKill = index % 4 ~= 0
        data.fights[index] = { time = stamp, season = season, result = isKill and "kill" or "death", name = player[1],
            class = player[2], level = 60, honor = isKill and 21 or nil, isBlow = index % 2 == 1, map = map }
        Add(stamp, isKill and "world:hk" or "world:death", 1)
        Add(stamp, ("zone:%d:%s"):format(map, isKill and "hk" or "death"), 1)
        Add(stamp, "world:honor", isKill and 21 or 0)
        Add(stamp, "honor", isKill and 21 or 0)
    end
    return data
end

-- Whether a page has nothing of its own to explain.
local IS_EMPTY = {
    goals = function() return #ns.GetGoals() == 0 end,
    battlegrounds = function(range) return #ns.GetMatches(range, nil, ns.GetShownData()) == 0 end,
    duels = function(range) return #ns.GetDuels(range) == 0 end,
    world = function(range) return #ns.GetFights(range) == 0 end,
    history = function()
        local data = ns.GetShownData()
        return #data.matches + #data.duels + #data.fights == 0
    end,
}

local EXAMPLE_CURRENCIES = { honor = 11200, wsg = 7, ab = 12, av = 9, di = 4, gold = 0 }

local function CreateGoalsExample()
    local example = CreateExample(ns.GetRangeStart("season"))
    example.goals, example.currencies = GetExampleGoals(), EXAMPLE_CURRENCIES
    return example
end

local function StartExample(key)
    local range = ns.GetDashboardRange()
    if not IS_EMPTY[key] or not IS_EMPTY[key](range) then
        return
    end
    ns.helpExample = key == "goals" and CreateGoalsExample()
        or CreateExample(ns.GetRangeStart(key == "history" and "season" or range))
    ns.ResetHistory()
end

function ns.IsHelpExample() return ns.helpExample ~= nil end

-- Windows outside of the dashboard ---------------------------------------------------------------

-- Each opens its example, with everything it can show; what it changed is put back by CloseWindow.
local WINDOWS = {
    helpMini = function()
        ns.SetExample("off")
        ns.miniExplained = true
        if #ns.GetGoals(true) == 0 then
            ns.helpExample = CreateGoalsExample()
        end
    end,
    helpCompanion = function()
        ns.miniExplained = { battlegrounds = false, goals = false }
        ns.SetExample("ab")
        ns.example.isMapClosed = true
    end,
    helpMap = function()
        ns.SetExample("ab")
        ns.example.isMiniClosed = true
    end,
    helpMessages = function()
        ns.SetExample("off")
        ns.ShowSummaryExample()
        ns.ShowGoalMessageExample(true)
    end,
}
local before -- { example, isMiniPreview, page }: how it was before a window opened

local function OpenWindow(key)
    before = { example = ns.GetExampleKey(), isMiniPreview = ns.isMiniPreview, page = ns.GetOpenPage() }
    ns.HideDashboard()
    ns.isMiniPreview = nil
    WINDOWS[key]()
    if ns.miniExplained then -- whatever is not excluded is shown
        ns.miniExplained = setmetatable(ns.miniExplained == true and {} or ns.miniExplained,
            { __index = function() return true end })
    end
    ns.UpdateMini()
    ns.UpdateMap()
end

local function CloseWindow(key)
    ns.miniExplained, ns.isMiniPreview = nil, before.isMiniPreview
    if key == "helpMessages" then
        ns.HideSummary()
        ns.DropMessage("example")
    end
    ns.SetExample(before.example)
    before = nil
end

-- Drawing ----------------------------------------------------------------------------------------

local overlay, bubble, shades, numbers, frameBox, arrow -- of the current host
local layers = {} -- by host: the same six
local shown, current = {}, 1 -- the bubbles of the open page that have something to point at
local openKey
local host -- what the bubbles stand in: the dashboard or the whole screen
local view -- of VIEWS, the one that is open now
local Show, Finish

-- Left, top, right and bottom of a bubble's part, inside the window, or nil if nothing of it is shown.
local function GetArea(entry)
    local window = host
    local left, top, right, bottom
    for _, name in ipairs(entry.area) do
        local region = ui.regions[name]
        if region and region:IsVisible() and region:GetLeft() then
            local share = region:GetEffectiveScale() / window:GetEffectiveScale()
            local x, y = region:GetLeft() * share - window:GetLeft(), window:GetTop() - region:GetTop() * share
            local width, height = region:GetWidth() * share, region:GetHeight() * share
            local partX, partY, partWidth, partHeight
            if type(entry.part) == "function" then
                partX, partY, partWidth, partHeight = entry.part(width / share, height / share)
            elseif entry.part then
                partX, partY, partWidth, partHeight = unpack(entry.part)
            end
            if partX then -- a width of 0 is all of it
                x, y, height = x + partX * share, y + partY * share, partHeight * share
                width = partWidth == 0 and width - 2 * partX * share or partWidth * share
            end
            left, top = math.min(left or x, x), math.min(top or y, y)
            right, bottom = math.max(right or 0, x + width), math.max(bottom or 0, y + height)
        end
    end
    if left then
        return math.max(2, left - 3), math.max(2, top - 3), math.min(window:GetWidth() - 2, right + 3),
            math.min(window:GetHeight() - 2, bottom + 3)
    end
end

local function Limit(value, lowest, highest) return math.max(lowest, math.min(value, highest)) end

-- Where the bubble stands: below its part, above it, right or left of it, or inside. Returns its left and top, and the
-- side of the part it is on.
local function GetPlace(left, top, right, bottom, height)
    local width, tall = host:GetWidth(), host:GetHeight()
    local x = Limit((left + right - BUBBLE_WIDTH) / 2, BORDER, width - BUBBLE_WIDTH - BORDER)
    local y = Limit((top + bottom - height) / 2, BORDER, tall - height - BORDER)
    if bottom + GAP + height <= tall - BORDER then
        return x, bottom + GAP, "below"
    elseif top - GAP - height >= BORDER then
        return x, top - GAP - height, "above"
    elseif right + GAP + BUBBLE_WIDTH <= width - BORDER then
        return right + GAP, y, "right"
    elseif left - GAP - BUBBLE_WIDTH >= BORDER then
        return left - GAP - BUBBLE_WIDTH, y, "left"
    end
    return x, bottom - height - GAP, "inside"
end

local ARROWS = { -- point of the arrow, point of the bubble, offset, rotation; the picture points down
    below = { "BOTTOM", "TOPLEFT", 0, -1, math.pi }, above = { "TOP", "BOTTOMLEFT", 0, 1, 0 },
    right = { "RIGHT", "TOPLEFT", 1, 0, -math.pi / 2 }, left = { "LEFT", "TOPRIGHT", -1, 0, math.pi / 2 },
}

local function PlaceArrow(side, x, y, height, left, top, right, bottom)
    local look = ARROWS[side]
    arrow:SetShown(look ~= nil)
    if not look then
        return
    end
    arrow:ClearAllPoints()
    arrow:SetRotation(look[5])
    if side == "below" or side == "above" then
        local middle = Limit((left + right) / 2 - x, 20, BUBBLE_WIDTH - 20)
        arrow:SetPoint(look[1], bubble.frame, look[2], middle, look[4])
    else
        local middle = Limit((top + bottom) / 2 - y, 20, height - 20)
        arrow:SetPoint(look[1], bubble.frame, look[2], look[3], -middle)
    end
end

-- Four dark surfaces around the part.
local function PlaceShades(left, top, right, bottom)
    local edge = host == UIParent and 0 or 2 -- within the round corners
    local width, height = host:GetWidth() - edge, host:GetHeight() - edge
    local areas = { { edge, edge, width, top }, { edge, bottom, width, height }, { edge, top, left, bottom },
        { right, top, width, bottom } }
    for index, area in ipairs(areas) do
        local shade, wide, tall = shades[index], area[3] - area[1], area[4] - area[2]
        shade:SetShown(wide > 0 and tall > 0)
        shade:ClearAllPoints()
        shade:SetPoint("TOPLEFT", area[1], -area[2])
        shade:SetSize(math.max(1, wide), math.max(1, tall))
    end
end

local function CreateNumber(index)
    local button = CreateFrame("Button", nil, overlay)
    button:SetSize(NUMBER_SIZE, NUMBER_SIZE)
    button:SetFrameLevel(overlay:GetFrameLevel() + 3)
    local fill, edge = ns.CreateBox(button, 8, "ARTWORK", 0)
    ns.SetTone(edge, "raise", 0.6)
    local text = ns.CreateFontString(button, "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    button:SetScript("OnClick", function() Show(index) end)
    ui.SetTooltip(button, function() ui.SetTooltipTitle(shown[index].title) end)
    return { button = button, ShowState = function(isCurrent)
        ns.SetTone(fill, isCurrent and "current" or "selected")
        ns.SetBrightness(text, 1, true)
        text:SetText(isCurrent and ("|cff201830%d|r"):format(index) or tostring(index))
    end }
end

-- One number at the top left corner of each part; those that would cover another one move down.
local function PlaceNumbers()
    local taken = {}
    for index = 1, math.max(#numbers, #shown) do
        numbers[index] = numbers[index] or CreateNumber(index)
        local isHere = shown[index] ~= nil and shown[index].view == shown[current].view
        numbers[index].button:SetShown(isHere)
        if isHere then
            local x, y = GetArea(shown[index])
            local isFree
            repeat
                isFree = true
                for _, other in pairs(taken) do
                    if math.abs(other[1] - x) < NUMBER_SIZE and math.abs(other[2] - y) < NUMBER_SIZE then
                        isFree, y = false, other[2] + NUMBER_SIZE + 2
                    end
                end
            until isFree
            taken[index] = { x, y }
            numbers[index].button:ClearAllPoints()
            numbers[index].button:SetPoint("CENTER", overlay, "TOPLEFT", math.max(12, x), -math.max(12, y))
            numbers[index].ShowState(index == current)
        end
    end
end

local function CreateBubble()
    local frame = CreateFrame("Frame", nil, overlay)
    frame:SetFrameLevel(overlay:GetFrameLevel() + 6)
    frame:EnableMouse(true)
    local fill, edge = ns.CreateBox(frame, 8, "BACKGROUND", 0)
    ns.Paint(function(style)
        local r, g, b = ns.Lighten(style.window, 0.08)
        fill:SetVertexColor(r, g, b, 1)
        edge:SetVertexColor(style.ornament[1], style.ornament[2], style.ornament[3], 1)
    end)
    ns.SetGuideLinks(frame)
    local title = ui.CreateText(frame, "GameFontNormal", "TOPLEFT", 14, 12)
    local text = ui.CreateText(frame, "GameFontHighlight", "TOPLEFT", 14, 32)
    text:SetWidth(INNER)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetSpacing(3)
    local count = ui.CreateText(frame, "GameFontHighlightSmall", "LEFT", 0, 0)
    count:ClearAllPoints()
    count:SetPoint("LEFT", frame, "BOTTOMLEFT", 14, 22)
    local function AddButton(label, onClick, isPrimary)
        local button = ui.CreateTextButton(frame, 0, 0, label, onClick, isPrimary)
        button:ClearAllPoints()
        return button
    end
    local all = AddButton(L["All help"], function() ns.OpenGuide("help") end)
    all:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -14, 22)
    local forward = AddButton(L["Next"], function()
        if current < #shown then
            Show(current + 1)
        else
            Finish()
        end
    end, true)
    forward:SetPoint("RIGHT", all, "LEFT", -6, 0)
    local back = AddButton(L["Back"], function() Show(current - 1) end)
    back:SetPoint("RIGHT", forward, "LEFT", -6, 0)
    local close = ns.AddButton(frame, { symbol = "Close", tooltip = L["Close"], onClick = function() Finish() end }, 10, 10)
    close:SetSize(11, 11)
    return {
        frame = frame,
        -- Returns the height it needs.
        Fill = function(entry)
            title:SetText(ns.COLORS.label:format(entry.title))
            text:SetText(ns.FormatGuideText(entry.text))
            count:SetText(ns.COLORS.muted:format(L["%d of %d%s"]:format(current, #shown,
                (ns.IsHelpExample() or WINDOWS[openKey]) and L[", example"] or "")))
            forward.SetLabel(current < #shown and L["Next"] or L["Done"])
            back:SetShown(current > 1)
            local height = 32 + text:GetStringHeight() + 46
            frame:SetSize(BUBBLE_WIDTH, height)
            return height
        end,
    }
end

local function CreateLayer()
    overlay = CreateFrame("Frame", host == UIParent and "ForeverPvPCompanionHelp" or nil, host)
    overlay:Hide()
    overlay:SetAllPoints()
    overlay:SetFrameStrata(host == UIParent and "FULLSCREEN" or host:GetFrameStrata())
    overlay:SetFrameLevel(host:GetFrameLevel() + ns.HELP_LEVEL)
    overlay:EnableMouse(true) -- nothing below it can be clicked
    overlay:EnableMouseWheel(true)
    overlay:SetScript("OnMouseWheel", function() end)
    if host == UIParent then
        tinsert(UISpecialFrames, "ForeverPvPCompanionHelp") -- closes with Escape
        overlay:SetScript("OnHide", function() -- a moment later: Escape would close at once what opens again
            C_Timer.After(0, function()
                if ns.IsWindowHelpOpen() and not overlay:IsShown() then
                    Finish()
                end
            end)
        end)
        -- The screen has to be free for a fight, and the example ends with a real battleground.
        overlay:RegisterEvent("PLAYER_REGEN_DISABLED")
        overlay:RegisterEvent("PLAYER_LEAVING_WORLD")
        overlay:SetScript("OnEvent", function()
            if ns.IsWindowHelpOpen() then
                ns.CloseHelp()
            end
        end)
    else
        overlay:RegisterForDrag("LeftButton")
        for _, script in ipairs({ "OnDragStart", "OnDragStop" }) do
            local window = host
            overlay:SetScript(script, function() window:GetScript(script)(window) end)
        end
    end
    shades, numbers = {}, {}
    for index = 1, 4 do
        shades[index] = overlay:CreateTexture(nil, "BACKGROUND")
        shades[index]:SetColorTexture(0.03, 0.02, 0.06, 0.72)
    end
    frameBox = CreateFrame("Frame", nil, overlay)
    local fill, edge = ns.CreateBox(frameBox, 5, "ARTWORK", 0)
    ns.SetTone(fill, "raise", 0)
    ns.Paint(function(style) edge:SetVertexColor(style.ornament[1], style.ornament[2], style.ornament[3], 1) end)
    bubble = CreateBubble()
    arrow = bubble.frame:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(MEDIA .. "Arrow")
    arrow:SetSize(14, 14)
    ns.Paint(function(style) arrow:SetVertexColor(style.ornament[1], style.ornament[2], style.ornament[3], 1) end)
end

-- One layer for the dashboard and one for the whole screen, created with their first use.
local function UseLayer(newHost)
    host = newHost
    local layer = layers[host]
    if layer then
        overlay, bubble, shades, numbers, frameBox, arrow = unpack(layer)
    else
        CreateLayer()
        layers[host] = { overlay, bubble, shades, numbers, frameBox, arrow }
    end
end

-- Opens the view a bubble belongs to.
local function ShowView(entry)
    local views = VIEWS[openKey]
    local wanted = views and (entry.view or views.first)
    if wanted ~= view then
        view = wanted
        views.Set(wanted)
        ns.UpdateDashboard()
    end
end

function Show(index)
    current = index
    ShowView(shown[index])
    local left, top, right, bottom = GetArea(shown[index])
    if not left then -- it has disappeared meanwhile
        Finish()
        return
    end
    local height = bubble.Fill(shown[index])
    local x, y, side = GetPlace(left, top, right, bottom, height)
    bubble.frame:ClearAllPoints()
    bubble.frame:SetPoint("TOPLEFT", overlay, "TOPLEFT", x, -y)
    PlaceArrow(side, x, y, height, left, top, right, bottom)
    PlaceShades(left, top, right, bottom)
    frameBox:ClearAllPoints()
    frameBox:SetPoint("TOPLEFT", overlay, "TOPLEFT", left, -top)
    frameBox:SetSize(right - left, bottom - top)
    PlaceNumbers()
    GameTooltip:Hide()
end

-- Opening ----------------------------------------------------------------------------------------

function ns.IsHelpOpen() return openKey ~= nil end

function ns.HasHelp(key) return BUBBLES[key] ~= nil end

-- Whether it is about a window outside of the dashboard.
function ns.IsWindowHelp(key) return WINDOWS[key] ~= nil end

function ns.IsWindowHelpOpen() return WINDOWS[openKey] ~= nil end

-- Ends it and puts everything back. Does not draw the page again, which comes back from its example values with its
-- next update.
function ns.CloseHelp()
    if not openKey then
        return
    end
    local key = openKey
    openKey = nil
    overlay:Hide()
    if view then
        view = nil
        VIEWS[key].Set(nil)
    end
    ns.helpRange = nil
    if ns.helpExample then
        ns.helpExample = nil
        ns.ResetHistory()
    end
    if WINDOWS[key] then
        CloseWindow(key)
        ns.UpdateSetup()
    end
end

-- Ends it and returns to where the player was.
function Finish()
    local page = before and before.page
    ns.CloseHelp()
    if page then
        ns.OpenDashboard(page)
    else
        ns.UpdateDashboard()
    end
end

-- Shows the first bubble, or returns false if there is nothing to point at.
local function Start(key)
    shown = {}
    for _, entry in ipairs(BUBBLES[key]) do
        ShowView(entry)
        if GetArea(entry) then
            shown[#shown + 1] = entry
        end
    end
    if not shown[1] then
        Finish()
        return false
    end
    overlay:Show()
    Show(1)
    return true
end

-- Explains the page that is open, or ends that. Returns false for a page without bubbles.
function ns.ToggleHelp(key)
    if openKey then
        Finish()
        return true
    elseif not BUBBLES[key] then
        return false
    end
    UseLayer(ns.GetDashboard())
    openKey = key
    ns.helpRange = RANGES[key]
    StartExample(key)
    ns.UpdateDashboard()
    return Start(key)
end

-- Explains a window outside of the dashboard, which closes for that time.
local function ExplainWindow(key)
    if InCombatLockdown() or ns.char.pending then
        ns.Print(L["this opens after the fight or battleground."])
        return
    end
    ns.CloseHelp()
    OpenWindow(key)
    UseLayer(UIParent)
    openKey = key
    ns.UpdateSetup()
    Start(key)
end

-- From the guide: explains a page of the dashboard, which it opens, or one of the windows.
function ns.ExplainPage(key)
    if WINDOWS[key] then
        ExplainWindow(key)
    else
        ns.OpenDashboard(key)
        ns.ToggleHelp(key)
    end
end
