-- The texts of the guide: chapters and terms. GuidePage.lua draws them, Setup.lua and Help.lua link to them.
-- A chapter: { key, title, parent = key of the chapter it belongs to, section = key of ns.GUIDE_SECTIONS, ...blocks }.
-- A block is a text or a table:
--   "# Title"   "- Point of a list"   "Text"   function() return text end, or nil for nothing
--   { map = key of a battleground }, the texts after it stand next to it   { bars = { { label, share, note }, ... }, title }   { diagram = true }
--   { buttons = { { label, run }, ... } }
-- A term: { key, title, text, see = "keys", label and run = a button }.
-- In a text [Honor] links to the term or chapter of this title, [marks|mark] shows "marks" and links to the key "mark".
--
-- Rules: only facts with a source, numbers from the data of the addon where it has them, and only a few examples with
-- a link to the page that has them all. Sources: https://www.wowhead.com/forever/guide/pvp-overview-ranking-rewards and
-- the guides of the battlegrounds below https://www.wowhead.com/forever/guide/pvp/ (read on 2026-12-28), own
-- measurements in game, and the sources named in Gear.lua and Quests.lua.
local _, ns = ...
local L = ns.L

local HONOR_CAP, MARKS = ns.Format(25000), ns.RESULT_REWARDS
local POINTS = ("%d [rank points] for a win and %d for a loss, in the week of its [Call to Arms] %d and %d"):format(
    MARKS.win.rank, MARKS.loss.rank, MARKS.win.rankCallToArms, MARKS.loss.rankCallToArms)

local function GetFaction(key) return ns.GetFactionName(ns.GetBattlegroundByKey(key)) end

local function GetDay()
    return L["A new day begins at %s."]:format(date("%H:%M", ns.GetRangeStart("day")))
end

local function GetWeek()
    local reset = ns.GetRangeStart("week")
    return L["A new week begins on %s at %s."]:format(ns.FormatDate("%A", reset), date("%H:%M", reset))
end

local function OpenQuestView(view) return function() ns.OpenQuests(view) end end
local function OpenPage(key) return function() ns.OpenDashboard(key) end end
local function OpenGear(category, grouping) return function() ns.OpenGear(category, grouping) end end
local function OpenMarks(key) return function() ns.OpenGearCurrency(key) end end

-- "Head, Shoulders" for all pieces of a set that cost marks of this battleground.
local function GetSlots(key)
    local set, slots = ns.GetGearSets()[1], {}
    for _, piece in ipairs(set and ns.GetSetPieces(set) or {}) do
        if piece.blue.markOf == key then
            slots[#slots + 1] = ns.ToSentence(ns.GetSlotLabel(piece.blue.slot, true))
        end
    end
    return ns.FormatList(slots)
end

local function GetMarkUse(key)
    return function() return L["Its [marks|mark] pay for the [blue pieces|bluepiece] for "] .. GetSlots(key) .. "." end
end

local function GetReputation(key, how)
    return function() return L["[Reputation] with %s: %s"]:format(GetFaction(key), L[how]) end
end

ns.GUIDE_SECTIONS = {
    { key = "setup", label = "Setup", chapter = "setup" },
    { key = "basics", label = "PvP Primer", chapter = "why" },
    { key = "help", label = "Addon help", chapter = "help" },
    { key = "terms", label = "All terms", chapter = "terms" },
}
ns.Localize(ns.GUIDE_SECTIONS)

ns.GUIDE_CHAPTERS = {
    { key = "setup", title = "Setup", section = "setup",
        "Leads you through the settings, step by step. The windows change at once, so you see what you get.",
        "It begins with what you have set now and changes only what you touch.",
        "- The essentials: style, pages, time ranges and the mini view",
        "- Everything: also a first goal, the BG Companion, the map, the summary, messages and hotkeys",
        { buttons = { { "Start the setup", function() ns.OpenSetup() end } } },
        "Every single option is behind the gear at the top right.",
    },

    -- PvP Primer -------------------------------------------------------------------------------
    { key = "why", title = "Why should I do PvP?", section = "basics",
        "Because it gives you things to work for, and you get them for sure: no luck, no raid, no fixed evenings.",
        "# What you can get",
        "- Gear: a [blue set|set] of eight pieces for your class, later its [epic version|upgrade], weapons, a trinket and more",
        "- Mounts, tabards and a battle standard",
        "- [Legacy points|legacy] that count for your whole account",
        "# What you need for it",
        "Much less than many think. The blue set needs no [rank] at all, only [honor] and [marks|mark]. You collect both in every "
            .. "battleground, even when you lose.",
        "Next: [How it all belongs together|together].",
        { buttons = { { "Show me the gear", OpenGear("armor", "slot") }, { "What each rank unlocks", OpenGear("all", "rank") } } },
    },
    { key = "together", title = "How it all belongs together", section = "basics",
        "You play, you collect, you get. Click on a box to read more.",
        { diagram = true },
        "# In short",
        "- [Honor] is the money of PvP. Almost everything costs it.",
        "- [Marks|mark] come from one battleground each. A piece of gear needs those of one certain battleground.",
        "- [Rank points|rankpoints] raise your [rank], and the rank unlocks the best things. You still have to buy them.",
        "- [Reputation] opens the shop of a battleground. There you pay with gold.",
        "All of this comes together in every game, so you never collect only one of them.",
    },
    { key = "battlegrounds", title = "Battlegrounds", section = "basics",
        "Two teams, one from each side, fight for a goal. Kills help, but they do not win the game.",
        "# The four of them",
        "- [Warsong Gulch|wsg]: 10 against 10, capture the flag, from level 10",
        "- [Arathi Basin|ab]: 15 against 15, hold bases, from level 20",
        "- [Darkspear Islands|di]: 15 against 15, bases and a flag, from level 30",
        "- [Alterac Valley|av]: 40 against 40, kill the general, from level 51",
        "# How to join",
        "Talk to a [battlemaster] in a big city, or go to the portal of the battleground. Then you wait in the [queue] and can do "
            .. "something else until you are asked to enter.",
        "You meet players of your level: 10 to 19, 20 to 29 and so on, 60 alone. Only Alterac Valley takes everybody from 51 to 60.",
        "# If you die",
        "You wake up at a [graveyard] of your team, together with all others who died, every 30 seconds.",
        "# What you always get",
        ("%d [marks|mark] for a win and %d for a loss. %s, but none in Alterac Valley."):format(MARKS.win.mark, MARKS.loss.mark,
            POINTS),
        "One battleground gives more each week: see [Call to Arms].",
        { buttons = { { "Your battlegrounds", OpenPage("battlegrounds") } } },
    },
    { key = "wsg", title = "Warsong Gulch", section = "basics", parent = "battlegrounds",
        { map = "wsg" },
        "Take the flag from the enemy base and bring it to your own. The first team with three captures wins.",
        "# How it works",
        "- A click takes the enemy flag. A click on your own flag, if it lies on the ground, sends it home.",
        "- You can only capture while your own flag is at home.",
        "- Whoever carries a flag drops it when dying, mounting, using stealth or becoming immune.",
        "# Good to know",
        "- Protect your [flag carrier|fc] and hunt the enemy one, the [EFC|fc].",
        "- Tell your team where the EFC is. The callouts of this addon do that with one click.",
        "# What you get",
        "- [Honor] for every flag your team captures",
        "- " .. POINTS,
        GetReputation("wsg", "for every flag your team captures."),
        "# What it is good for",
        GetMarkUse("wsg"),
        { buttons = { { "Your games", OpenPage("battlegrounds") }, { "What its marks buy", OpenMarks("wsg") } } },
    },
    { key = "ab", title = "Arathi Basin", section = "basics", parent = "battlegrounds",
        { map = "ab" },
        "Five [bases|base] bring points to the team that holds them. The first team with 2.000 points wins.",
        "# How it works",
        "- A click on the flag of a base takes 10 seconds, and any damage interrupts it. The base is then [under attack|assault].",
        "- After 60 seconds it is yours, unless the other team clicks the flag before that.",
        "- While a base is under attack, it brings no points to anybody.",
        { title = "Points by bases held", bars = {
            { "1", 0.12, "10 in 12s" }, { "2", 0.16, "10 in 9s" }, { "3", 0.24, "10 in 6s" }, { "4", 0.42, "10 in 3s" },
            { "5", 1, "30 per second" } } },
        "# Good to know",
        "- Three bases are enough to win. Better hold three than chase five.",
        "- Never leave a base alone, and say how many enemies are coming: \"[3 inc|inc]\".",
        "# What you get",
        "- [Honor] for every 200 points of your team",
        "- " .. POINTS,
        GetReputation("ab", "the more points your team makes, the more."),
        "# What it is good for",
        GetMarkUse("ab"),
        { buttons = { { "Your games", OpenPage("battlegrounds") }, { "What its marks buy", OpenMarks("ab") } } },
    },
    { key = "av", title = "Alterac Valley", section = "basics", parent = "battlegrounds",
        { map = "av" },
        "Kill the enemy [general]: Drek'Thar of the Horde, Vanndar Stormpike of the Alliance. That ends the game at once.",
        "# How it works",
        "- The general has four helpers and a buff. Every [tower] you destroy takes away one helper and weakens the buff.",
        "- So the towers come first, usually all four. After the attack each of them has to be held for five minutes.",
        "- [Graveyards|graveyard] decide where your team wakes up. Take those near the enemy base.",
        "- Each side has a [captain], who strengthens the whole team and does not come back once killed.",
        "# Quests for the battle",
        "Only here there are [quests for the battle|inside]: bring supplies from the mines, for example, and your troops become stronger. "
            .. "That helps your team to win, but gives you nothing yourself.",
        "# What you get",
        "- [Honor] and [marks|mark], but no [rank points]",
        GetReputation("av", "for what your team destroys and captures."),
        "# What it is good for",
        GetMarkUse("av"),
        "Its shop has some of the strongest [faction items|factionitems], for example The Immovable Object.",
        { buttons = { { "Your games", OpenPage("battlegrounds") }, { "What its marks buy", OpenMarks("av") } } },
    },
    { key = "di", title = "Darkspear Islands", section = "basics", parent = "battlegrounds",
        { map = "di" },
        "Four [bases|base] and one flag in the middle. The first team with 2.000 points wins.",
        "# How it works",
        "- Bases work as in [Arathi Basin|ab]: click the flag, hold it for 60 seconds.",
        "- Take the flag in the middle and bring it to one of your bases. That gives points at once, more of them the more bases "
            .. "you hold: 75 with one, 85 with two, 100 with three.",
        "- About 20 seconds later there is a new flag in the middle.",
        "# Good to know",
        "- The flag is worth nothing without a base.",
        "# What you get",
        "- [Honor], and at the end " .. POINTS,
        GetReputation("di", "for every game."),
        "# What it is good for",
        GetMarkUse("di"),
        { buttons = { { "Your games", OpenPage("battlegrounds") }, { "What its marks buy", OpenMarks("di") } } },
    },
    { key = "duels", title = "Duels", section = "basics",
        "A fair fight between two players, also of the same side. Nobody dies.",
        "Duels are good practice, and the first week of [Field of Honor|field] asks for ten won ones.",
        "This addon remembers each of your duels: against whom, which class, how long and where.",
        { buttons = { { "Your duels", OpenPage("duels") } } },
    },
    { key = "world", title = "Open world", section = "basics",
        "Fights outside of battlegrounds. A kill gives a little [honor], but no [rank points].",
        "- Players whose level is grey to you give nothing.",
        "- On a PvP realm you can be attacked in all contested zones, on a normal realm only if you allow PvP.",
        "It is no fast way to anything. For a piece of gear, play [battlegrounds].",
        { buttons = { { "Your fights", OpenPage("world") } } },
    },
    { key = "gurubashi", title = "Gurubashi Arena", section = "basics",
        "An arena in Stranglethorn Vale where everybody fights everybody. Down in the [Battle Ring|ring] only your own group is "
            .. "safe, not even your own side.",
        "# The chest",
        "Every three hours, counted from midnight of the server, a chest appears in the ring. To open it you need a few seconds "
            .. "without being hit.",
        "In it you find the trinket Arena Master. Twelve of them make the better one, Arena Grand Master.",
        "# The weekly quest",
        "Week 8 of [Field of Honor|field] asks for 25 kills in the Battle Ring.",
        { buttons = { { "The quests", OpenQuestView("battlegrounds") }, { "Your fights", OpenPage("world") } } },
    },
    { key = "ranks", title = "Ranks", section = "basics",
        "There are 14 ranks. You climb them with [rank points], during a [season].",
        function()
            local info = ns.GetRankInfo()
            return info and L["You are %s."]:format(ns.GetRankName(info.renownLevel)) or nil
        end,
        "# What brings rank points",
        "- [Battlegrounds], except Alterac Valley: " .. POINTS,
        "- The weekly quests of [Field of Honor|field]: 500 to 1.000 each",
        "# How far you can get",
        "Every week the [highest possible rank|weeklycap] rises. If you start late, you can catch up completely.",
        "# What a rank unlocks",
        "A rank only unlocks something, you still buy it. Some examples:",
        "- Rank 2: the [insignia]",
        "- Rank 8 to 13: the [upgrades|upgrade] of your set to epic, piece by piece",
        "- Rank 11: Black War mounts",
        "- Rank 14: epic weapons",
        { buttons = { { "All 14 ranks", OpenGear("all", "rank") } } },
    },
    { key = "gear", title = "Gear and vendors", section = "basics",
        "PvP gear comes in two steps, and you only pay for the second one when you can.",
        "# Step 1: the blue piece",
        "It costs [honor] and [marks|mark], needs no [rank] and can be worn from level 55. Which marks, depends on the slot:",
        function()
            local lines = {}
            for _, bg in ipairs(ns.BATTLEGROUNDS) do
                lines[#lines + 1] = ("[%s|%s]: %s"):format(L[bg.name], bg.key, GetSlots(bg.key))
            end
            return "- " .. table.concat(lines, "\n- ")
        end,
        "# Step 2: the epic piece",
        "A [seal] turns the blue piece into its epic version. It costs only honor, but needs a certain rank and level 60.",
        "# Where to buy",
        function()
            return UnitFactionGroup("player") == "Horde" and L["In the Hall of Legends in Orgrimmar."]
                or L["In the Champions' Hall in Stormwind."]
        end,
        "The page Gear shows each piece with its price and its [vendor], and what you own already.",
        { buttons = { { "Your set", OpenGear("armor", "slot") }, { "By vendor", OpenGear("all", "vendor") } } },
    },
    { key = "reputation", title = "Reputation", section = "basics",
        "Every battleground has a faction of your side. The better it knows you, the more its vendor sells.",
        function()
            local lines = {}
            for _, bg in ipairs(ns.BATTLEGROUNDS) do
                lines[#lines + 1] = ("[%s|%s]: %s"):format(L[bg.name], bg.key, GetFaction(bg.key))
            end
            return "- " .. table.concat(lines, "\n- ")
        end,
        "# The standings",
        "Friendly, Honored, Revered, Exalted. See [standing].",
        "# How to raise it",
        "- Play the battleground",
        "- Hand in [marks|mark] with [repeatable quests|repeatable]",
        "# What it is good for",
        "The [faction items|factionitems] cost gold, no honor and no marks. Exalted also gives a [legacy point|legacy].",
        { buttons = { { "All faction items", OpenGear("all", "vendor") } } },
    },
    { key = "quests", title = "Quests", section = "basics",
        "PvP has quests of its own. They come on top of what a game gives anyway.",
        "# The weekly ones",
        "[Field of Honor|field]: ten quests, one after the other, with many [rank points].",
        "# Once",
        "[One-time quests|once] such as winning a battleground for the first time. Do them early, they cost nothing extra.",
        "# Again and again",
        "[Repeatable quests|repeatable] take [marks|mark] and give [honor] and [reputation]. Look at your goals first: marks you hand in "
            .. "are missing for your gear.",
        "# For the battle only",
        "All of these bring something for you. [Alterac Valley|av] also has [quests for the battle|inside]: they only strengthen your team "
            .. "in the game that is running. The page Quests & Legacy leaves them out.",
        { buttons = { { "All PvP quests", OpenQuestView("battlegrounds") }, { "Weekly quests", OpenQuestView("field") } } },
    },
    { key = "legacypoints", title = "Legacy points", section = "basics",
        "[Legacy points|legacy] count for your whole account, not only for one character. 12 of them come from PvP:",
        "- Five for certain [ranks|rank]",
        "- Four for Exalted with each faction of a battleground",
        "- Three for certain weeks of [Field of Honor|field]",
        { buttons = { { "Your legacy points", OpenQuestView("legacy") } } },
    },
    { key = "week", title = "The PvP week", section = "basics",
        "Much in PvP runs by the week. It begins with the [weekly reset|weeklyreset].",
        function() return "- " .. GetDay() .. "\n- " .. GetWeek() end,
        "# What is new every week",
        "- Another battleground has the [Call to Arms]",
        "- The [highest possible rank|weeklycap] rises",
        "- A new quest of [Field of Honor|field], until all ten are there",
        "# What does not wait",
        ("You can own %s [honor] and %d [marks|mark] of each kind. More is lost, so spend them before."):format(HONOR_CAP, ns.MARK_CAP),
        "This addon warns you before that happens.",
        "# Day, week and season in this addon",
        "The buttons at the top of this window decide which time the numbers count: what you earned today, since the weekly reset or in the "
            .. "whole season. What you own, such as your honor and your rank, always stays the same.",
        "The mini view and the summary follow this choice, or have one of their own.",
        { buttons = { { "Options: time ranges", function() ns.OpenOptions("ranges") end } } },
    },
    { key = "steps", title = "Your first steps", section = "basics",
        "- Level 10: your first [Warsong Gulch|wsg]",
        "- Level 20: [Arathi Basin|ab]",
        "- Level 30: [Darkspear Islands|di]",
        "- Level 51: [Alterac Valley|av]",
        "- Level 55: your first [blue piece|bluepiece]",
        "- Level 60: [Field of Honor|field] and the [epic versions|upgrade]",
        "# How to begin",
        "- Choose one thing you want and set it as a goal. The addon then shows what is missing and how long it takes.",
        "- Play the battleground of the [Call to Arms] when you need rank points.",
        "- Do the [one-time quests|once] on the way.",
        "- Save your [marks|mark] for your goals.",
        { buttons = { { "Choose some gear", OpenGear("armor", "slot") }, { "Your goals", OpenPage("goals") } } },
    },

    -- Addon help -------------------------------------------------------------------------------
    { key = "help", title = "Addon help", section = "help",
        "Choose something on the left: it opens and explains itself, one bubble after the other. A right-click on the \"?\" at the top "
            .. "right does the same for the page you are on.",
        "# Where things are",
        "- The button at the minimap: left-click opens this window, right-click the mini view, Ctrl-click the options",
        "- The gear at the top right: all options, each with a short explanation",
        "- The mini view: always on the screen, if you like",
        "# Colors",
        "- White: a value, or something you can do now",
        "- Green and red: more or less than before",
        "- Grey: not possible yet, or it goes to an earlier goal",
        "- A star behind a time range: it began before you installed this addon",
    },
    -- These four open their window with speech bubbles instead of a chapter, see Help.lua. The text is for tooltips.
    { key = "helpMini", title = "Mini view", section = "help",
        "A small window that stays on the screen while you play." },
    { key = "helpCompanion", title = "BG Companion", section = "help",
        "Helps you during a battleground: who holds what, when it changes, who will win, and callouts to your team." },
    { key = "helpMap", title = "Map", section = "help",
        "The whole battleground with its bases, flags and your team." },
    { key = "helpMessages", title = "Summary and messages", section = "help",
        "What opens after a battleground, and the small messages at the top of the screen." },
    { key = "terms", title = "All terms", section = "terms" },
}
ns.Localize(ns.GUIDE_CHAPTERS)

ns.GUIDE_TERMS = {
    { key = "assault", title = "Assault", text = "To click the flag of a base, tower or graveyard of the enemy. It takes 10 seconds, any damage "
        .. "interrupts it. After a while the place is yours, unless it is defended.", see = "base tower graveyard" },
    { key = "base", title = "Base", text = "A place that brings points to the team that holds it, in [Arathi Basin|ab] and [Darkspear Islands|di]. "
        .. "It changes its owner 60 seconds after an [assault].", see = "assault ab di" },
    { key = "ring", title = "Battle Ring", text = "The floor of the [Gurubashi Arena|gurubashi]. Everybody outside your own group can attack you "
        .. "there, your own side, too.", see = "gurubashi field" },
    { key = "battlemaster", title = "Battlemaster", text = "The person who lets you join a battleground. They stand in the big cities, for example in "
        .. "Stormwind Keep or in the Valley of Honor in Orgrimmar.", see = "queue battlegrounds" },
    { key = "bluepiece", title = "Blue piece", text = "The first version of a PvP armor piece, from level 55. It costs honor and marks and needs no "
        .. "rank.", see = "honor mark upgrade set", label = "Show in Gear", run = OpenGear("armor", "slot") },
    { key = "calltoarms", title = "Call to Arms", text = function()
        local current = ns.GetCallToArms()
        return L["Every week one battleground gives more honor and rank points: %d instead of %d for a win.%s"]:format(
            MARKS.win.rankCallToArms, MARKS.win.rank, current and L[" This week: [%s|%s]."]:format(L[current.name], current.key) or "")
    end, see = "rankpoints week" },
    { key = "cap", title = "Cap", text = ("The most you can own: %s honor and %d marks of each battleground. What you earn above it is lost."):format(
        HONOR_CAP, ns.MARK_CAP), see = "honor mark weeklycap" },
    { key = "captain", title = "Captain", text = "In [Alterac Valley|av] each side has one: Balinda for the Alliance, Galvangar for the Horde. A living "
        .. "captain strengthens the team, a dead one does not come back.", see = "general av" },
    { key = "dailyreset", title = "Daily reset", text = GetDay, see = "weeklyreset week" },
    { key = "exalted", title = "Exalted 999", text = "The very end of a [reputation]. Exalted goes on counting up to 999. Only the last upgrade of the "
        .. "Alterac Valley insignia needs that much.", see = "standing reputation" },
    { key = "factionitems", title = "Faction items", text = "What the vendor of a battleground sells for gold once your standing is high enough: cloaks, "
        .. "rings, weapons, bandages and more.", see = "standing reputation vendor", label = "Show in Gear", run = OpenGear("all", "vendor") },
    { key = "field", title = "Field of Honor", text = "Ten weekly quests for level 60, from Wizzik Dustfizz in Gadgetzan. Each opens the next and gives "
        .. "300 honor and 500 to 1.000 rank points. A missed week is not lost.", see = "rankpoints quests legacy",
        label = "Show in Quests", run = OpenQuestView("field") },
    { key = "fc", title = "Flag carrier (FC, EFC)", text = "The player with the flag. In the chat FC is your own one, EFC the enemy one.",
        see = "wsg di" },
    { key = "general", title = "General", text = "In [Alterac Valley|av] the game is won by killing the one of the enemy: Drek'Thar (Horde) or Vanndar "
        .. "Stormpike (Alliance). First destroy the towers, they protect him.", see = "tower captain av" },
    { key = "graveyard", title = "Graveyard", text = "Where you wake up after dying in a battleground, every 30 seconds. In Alterac Valley and at bases "
        .. "you use only those your team holds.", see = "assault av" },
    { key = "honor", title = "Honor", text = function()
        return L["The money of PvP, for gear and upgrades. You get it in battlegrounds, for kills and for quests. You have %s of %s."]:format(
            ns.Format(ns.char.last.honor or 0), HONOR_CAP)
    end, see = "cap mark gear", label = "What it buys", run = OpenMarks("honor") },
    { key = "kill", title = "Honorable kill", text = "An enemy player who died while you helped. Written as HK. Players whose level is "
        .. "grey to you give nothing.", see = "blow honor" },
    { key = "inc", title = "Inc", text = "Short for incoming: enemies are on their way. \"Stables: 3 inc!\" means three enemies are coming to the "
        .. "Stables.", see = "omw safe helpCompanion" },
    { key = "insignia", title = "Insignia", text = "The PvP trinket of your side. Rank 2 unlocks it, and it costs 5.250 honor.", see = "ranks honor",
        label = "Show in Gear", run = OpenGear("all", "rank") },
    { key = "blow", title = "Killing blow", text = "The last hit on an enemy was yours. Written as KB.", see = "kill" },
    { key = "legacy", title = "Legacy point", text = "Counts for your whole account and buys talents and rewards. 12 of them come from PvP.",
        see = "legacypoints", label = "Show in Legacy", run = OpenQuestView("legacy") },
    { key = "mark", title = "Mark", text = ("An item in your bags, another one for each battleground: %d for a win, %d for a loss, %d at most. "
        .. "Pays for blue pieces, together with honor."):format(MARKS.win.mark, MARKS.loss.mark, ns.MARK_CAP), see = "bluepiece cap repeatable gear" },
    { key = "omw", title = "OMW", text = "Short for \"on my way\": you are coming to help.", see = "inc safe helpCompanion" },
    { key = "once", title = "One-time quest", text = "A quest you can do only once, such as winning a battleground for the first time.",
        see = "quests repeatable", label = "Show in Quests", run = OpenQuestView("battlegrounds") },
    { key = "inside", title = "Quest for the battle", text = "It only helps your team in the game that is "
        .. "running, for example supplies from the mines for "
        .. "stronger troops in [Alterac Valley|av]. All other PvP quests bring something for yourself.", see = "quests av" },
    { key = "queue", title = "Queue", text = "The waiting line for a battleground. You can do something else meanwhile, and wait for a second "
        .. "battleground while you play the first.", see = "battlemaster battlegrounds" },
    { key = "rank", title = "Rank", text = function()
        local info = ns.GetRankInfo()
        return L["Your PvP level, from 1 to 14. It unlocks rewards, which you then buy.%s"]:format(
            info and L[" You are rank %d."]:format(info.renownLevel) or "")
    end, see = "ranks rankpoints weeklycap", label = "Show in Gear", run = OpenGear("all", "rank") },
    { key = "rankpoints", title = "Rank points", text = "What raises your rank. They come from battlegrounds, except Alterac Valley, and from Field "
        .. "of Honor. You never spend them.", see = "rank calltoarms field weeklycap" },
    { key = "repeatable", title = "Repeatable quest", text = "A quest that takes marks and gives honor and reputation, as often as you like.",
        see = "mark quests once", label = "Show in Quests", run = OpenQuestView("battlegrounds") },
    { key = "safe", title = "Safe, Help", text = "\"Safe\" means that no enemy is near this place, \"Help\" that you need more players there.",
        see = "inc omw helpCompanion" },
    { key = "seal", title = "Seal", text = "Turns a blue piece into its epic version. There is one for each slot. It costs honor and needs a rank "
        .. "from 8 to 13.", see = "upgrade bluepiece rank" },
    { key = "season", title = "Season", text = "The time in which you climb the 14 ranks. The first one began on 4 November 2026, with the "
        .. "release of the game.", see = "ranks week" },
    { key = "set", title = "Set", text = "Eight armor pieces with the same name: head, shoulders, chest, wrist, hands, waist, legs and feet. Each "
        .. "class has at least one.", see = "bluepiece upgrade gear", label = "Show in Gear", run = OpenGear("armor", "slot") },
    { key = "standing", title = "Standing", text = "How well a faction knows you: Neutral, Friendly, Honored, Revered, Exalted. The vendor sells more "
        .. "with each step.", see = "reputation factionitems exalted" },
    { key = "tower", title = "Tower, bunker", text = "In [Alterac Valley|av] the Horde has four towers, the Alliance four bunkers. Five minutes after an "
        .. "assault one is destroyed for good, and the general gets weaker.", see = "general assault av" },
    { key = "upgrade", title = "Epic upgrade", text = "The second version of a PvP armor piece, for level 60. You need the blue piece, a seal and the "
        .. "right rank.", see = "seal bluepiece ranks", label = "Show in Gear", run = OpenGear("armor", "slot") },
    { key = "vendor", title = "Vendor", text = "Rank items and sets are sold in the capital of your side, faction items near each battleground. A click on "
        .. "the place in Gear opens the map.", see = "gear factionitems", label = "Show in Gear", run = OpenGear("all", "vendor") },
    { key = "weeklycap", title = "Weekly rank cap", text = function()
        local info = ns.GetRankInfo()
        return L["The highest rank you can reach this week. It rises every week, and a late start can be made up for.%s"]:format(
            info and info.currentWeekProgressiveMaxLevel and L[" This week it is rank %d."]:format(info.currentWeekProgressiveMaxLevel) or "")
    end, see = "ranks week" },
    { key = "weeklyreset", title = "Weekly reset", text = GetWeek, see = "week dailyreset" },
}
ns.Localize(ns.GUIDE_TERMS)

-- For the order of the terms: umlauts as their plain letters.
local PLAIN = { ["ä"] = "a", ["ö"] = "o", ["ü"] = "u" }
function ns.GetSortText(text) return (ns.ToLower(text):gsub("\195[\128-\191]", PLAIN)) end

-- Called once the language is known.
function ns.LocalizeGuide()
    table.sort(ns.GUIDE_TERMS, function(a, b) return ns.GetSortText(a.title) < ns.GetSortText(b.title) end)
end

-- Links --------------------------------------------------------------------------------------

local chapters, terms, titles = {}, {}, {}
for _, chapter in ipairs(ns.GUIDE_CHAPTERS) do
    chapters[chapter.key], titles[chapter.title:lower()] = chapter, chapter.key
end
for _, term in ipairs(ns.GUIDE_TERMS) do
    terms[term.key], titles[term.title:lower()] = term, term.key
end

function ns.GetGuideChapter(key) return chapters[key] end

function ns.GetGuideTerm(key) return terms[key] end

function ns.GetGuideTitle(key) return (terms[key] or chapters[key]).title end

local function ReadLink(content)
    local label, key = content:match("^(.-)|(.+)$")
    label = label or content
    key = key or titles[content:lower()] or content:lower() -- a title, or a key itself
    assert(terms[key] or chapters[key], "guide: no such link: " .. content)
    return label, key
end

-- [marks|mark] becomes a link the game reports with its mouse events, see ns.ReadGuideLink.
function ns.FormatGuideText(text)
    return (text:gsub("%[(.-)%]", function(content)
        local label, key = ReadLink(content)
        return ns.COLORS.link:format(("|Haddon:ForeverPvPCompanion:%s|h%s|h"):format(key, label))
    end))
end

function ns.ReadGuideLink(link) return link:match("^addon:ForeverPvPCompanion:(.+)$") end

-- The first sentence, without links, for tooltips.
function ns.GetGuideSummary(key)
    local text
    if terms[key] then
        text = terms[key].text
    else
        for _, block in ipairs(chapters[key]) do
            if type(block) == "string" and not text then
                text = block
            end
        end
    end
    text = type(text) == "function" and text() or text or ""
    text = text:gsub("%[(.-)%]", function(content) return (ReadLink(content)) end):gsub("^[#%-] ", "")
    return text:match("^.-[%.!]%f[%s%z]") or text
end
