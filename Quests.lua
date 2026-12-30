-- PvP quests and legacy points: the data and what the player has done. The page is in QuestsPage.lua.
-- Titles, objectives and reputation: https://www.wowhead.com/forever/quest=<id>, read on 2026-12-25. Which quests exist
-- and which the game remembers as done: table QuestV2 of build 1.60.1.71619 (wago.tools).
local _, ns = ...
local L = ns.L

local EXALTED = 42000 -- points from Neutral on
local FRIENDLY, HONORED, REVERED, EXALTED_STANDING = 5, 6, 7, 8 -- numbers of the standings
ns.QUEST_MARKS = 3 -- for every quest that takes marks
local LEGACY_FACTION = 2802 -- LEGACY_REWARD_TRACK_FACTION_ID in Blizzard's documentation

-- People ---------------------------------------------------------------------------------------

-- map: uiMapID of the table UiMap. Coordinates from outof.games, forevermastery.com, keldurn.com and Wowpedia.
local PEOPLE = {
    wizzik = { name = "Wizzik Dustfizz", place = "Gadgetzan, Tanaris", map = 1446, x = 51.8, y = 27.2 },
    general = { name = "Alliance Brigadier General", place = "Stormwind", map = 1453, x = 81.2, y = 38.3 },
    oslight = { name = "Field Marshal Oslight", place = "Refuge Pointe, Arathi Highlands",
        map = 1417, x = 45.8, y = 45.5 },
    brelinda = { name = "Brelinda McFarry", place = "Northwatch Hold, The Barrens", map = 1413, x = 63.3, y = 58.8 },
    haggerdin = { name = "Lieutenant Haggerdin", place = "Alterac Mountains", map = 1416, x = 39.5, y = 81.2 },
    stonehewer = { name = "Prospector Stonehewer", place = "Alterac Mountains", map = 1416, x = 40.7, y = 79.6 },
    rotimer = { name = "Lieutenant Rotimer", place = "Dun Morogh, near Ironforge", map = 1426, x = 56.3, y = 31.2 },
    hawke = { name = "Samuel Hawke", place = "Refuge Pointe, Arathi Highlands", map = 1417, x = 46.0, y = 45.2 },
    bryanna = { name = "Bryanna Embreeze", place = "Northwatch Hold, The Barrens", map = 1413, x = 63.4, y = 58.8 },
    mithril = { name = "Short John Mithril", place = "Gurubashi Arena, Stranglethorn Vale",
        map = 1434, x = 29.6, y = 47.4 },
    -- Without a map: they stand inside the battleground, no marker leads there.
    boombellow = { name = "Mountaineer Boombellow", place = "inside the BG Alterac Valley" },
    murgot = { name = "Murgot Deepforge", place = "Dun Baldar, inside the BG Alterac Valley" },
    philips = { name = "Commander Karl Philips", place = "inside the BG Alterac Valley" },
    duffy = { name = "Commander Duffy", place = "inside the BG Alterac Valley" },
    durgen = { name = "Sergeant Durgen Stormpike", place = "Alterac Mountains", map = 1416, x = 36.8, y = 77.2 },
    -- Horde: coordinates from outof.games, read on 2026-12-27.
    warbringer = { name = "Horde Warbringer", place = "Orgrimmar", map = 1454, x = 80.7, y = 30.5 },
    dwire = { name = "Deathmaster Dwire", place = "Hammerfall, Arathi Highlands", map = 1417, x = 73.3, y = 29.7 },
    twing = { name = "Rutherford Twing", place = "Hammerfall, Arathi Highlands", map = 1417, x = 73.4, y = 29.7 },
    nizook = { name = "Nizook Boof", place = "The Merchant Coast, The Barrens", map = 1413, x = 65.0, y = 34.9 },
    creeg = { name = "Creeg Bothunk", place = "north of Ratchet, The Barrens", map = 1413, x = 65.1, y = 34.6 },
    rokhstrom = { name = "Frostwolf Ambassador Rokhstrom", place = "Orgrimmar", map = 1454, x = 49.6, y = 71.2 },
    laggrond = { name = "Warmaster Laggrond", place = "Alterac Mountains", map = 1416, x = 62.3, y = 58.9 },
    voggah = { name = "Voggah Deathgrip", place = "Alterac Mountains", map = 1416, x = 63.8, y = 60.5 },
    teeka = { name = "Corporal Teeka Bloodsnarl", place = "Alterac Mountains", map = 1416, x = 65.6, y = 55.1 },
    jotek = { name = "Jotek", place = "inside the BG Alterac Valley" },
    regzar = { name = "Smith Regzar", place = "Frostwolf Village, inside the BG Alterac Valley" },
    louis = { name = "Commander Louis Philips", place = "inside the BG Alterac Valley" },
    mulfort = { name = "Commander Mulfort", place = "inside the BG Alterac Valley" },
}
ns.Localize(PEOPLE)

-- Quests ---------------------------------------------------------------------------------------

-- Field of Honor: one quest per week, each one opens the next. Rank points and honor from Wowhead's guide
-- (https://www.wowhead.com/forever/guide/pvp-overview-ranking-rewards). Week 9 from its page there
-- and https://wowforever.vi.ki/pvp (2026-12-30). Week 10 is not out yet; only its place is known.
ns.FIELD_OF_HONOR_REWARD = 300 -- honor for each week
local WEEKS = {
    { quest = 96912, name = "Win 10 duels", points = 500, duels = 10 },
    { quest = 96913, name = "Play 3 games of Warsong Gulch", points = 500, bg = "wsg", games = 3 },
    { quest = 96914, name = "Kill 25 players in Warsong Gulch", points = 500, bg = "wsg", kills = 25 },
    { quest = 96915, name = "Play 3 games of Arathi Basin", points = 750, bg = "ab", games = 3, hasLegacy = true },
    { quest = 96916, name = "Kill 25 players in Arathi Basin", points = 750, bg = "ab", kills = 25 },
    { quest = 96917, name = "Play 3 games of Darkspear Islands", points = 750, bg = "di", games = 3 },
    { quest = 96918, name = "Kill 25 players in Darkspear Islands", points = 750, bg = "di", kills = 25,
      hasLegacy = true },
    { quest = 96919, name = "Kill 25 players in the Battle Ring", points = 1000, kills = 25,
      note = "Gurubashi Arena, Stranglethorn Vale" },
    { quest = 96920, name = "Kill 200 players in Alterac Valley", points = 1000, bg = "av", kills = 200 },
    { quest = 96921, name = "Gadgetzan", hasLegacy = true },
}
ns.Localize(WEEKS)

-- Done once. versions: { quest, lowest level, honor }, the highest first. Honor, here and for marks below: the lists of
-- quests on Wowhead (https://www.wowhead.com/forever/quests/battlegrounds/type:41), 75 for Alterac Valley also seen in
-- game. The quests of Arathi Basin and Alterac Valley that are done once give none. It is the basic
-- amount; the legacy talent "For Great Honor" adds up to 10 %. The levels are those of the groups of ten the
-- battlegrounds are played in; those of Darkspear Islands, Alterac Valley and the highest ones are from outof.games.
-- What has to come first is from the same pages (https://outof.games/realms/forever/quest/<id>-<title>/):
--   standing       needed with the battleground, by its number
--   after          { title, one of these quests has to be done }
--   points         together with standing: points from Neutral on, where the standing alone is not enough
--   isOnePerLevel  one version done closes the others
--   reward         an item that tells the quest is done, as the game does not remember it (not in QuestV2)
-- Those of Alterac Valley besides the first five,
-- the care packages and the arena: https://foreverchanges.pro/quest/<id>
-- and the pages at outof.games; standings of the insignia: https://wowforever.be/reputations/stormpike-guard/.
-- Left out: "Vanquish the Invaders!" (8291 and others), not offered in game to a player of level 60 on 2026-12-26.
local ALLIANCE_ONCE = {
    { bg = "ab", name = "The Battle for Arathi Basin!", rep = 200, giver = "oslight",
      objective = "Assault the mine, the lumber mill, the blacksmith and the farm.", isOnePerLevel = true,
      versions = { { 8105, 50 }, { 8166, 40 }, { 8167, 30 }, { 8168, 20 } } },
    { bg = "ab", name = "Control Four Bases", rep = 800, giver = "oslight",
      objective = "Hold four bases at the same time.", versions = { { 8114, 60 } }, standing = FRIENDLY,
      after = { "The Battle for Arathi Basin!", 8105, 8166, 8167, 8168 } },
    { bg = "ab", name = "Control Five Bases", rep = 200, extra = "tabard", giver = "oslight",
      objective = "Hold five bases at the same time.", versions = { { 8115, 60 } }, standing = EXALTED_STANDING },
    { bg = "ab", name = "Arathor Care Package", rep = 10, extra = "supplies", giver = "hawke", isOnePerLevel = true,
      objective = "A gift of rations and bandages for Arathi Basin.", standing = FRIENDLY,
      versions = { { 8262, 45 }, { 8261, 35 }, { 8260, 25 } } },
    { bg = "di", name = "The Battle for Darkspear Islands!", rep = 200, giver = "brelinda",
      objective = "Win a game.", isOnePerLevel = true, versions = { { 98905, 50, 100 }, { 98904, 40, 50 },
          { 98903, 30, 30 } } },
    { bg = "di", name = "Conquering the Isles", rep = 200, giver = "brelinda",
      objective = "Win while holding at least three bases.", versions = { { 98918, 50, 100 } }, standing = FRIENDLY },
    { bg = "di", name = "Darkspear Island Domination", rep = 200, extra = "tabard", giver = "brelinda",
      objective = "Win while holding all four bases.", versions = { { 98917, 50, 100 } }, standing = EXALTED_STANDING },
    -- The sources name 10 reputation with The League of Arathor, probably a mistake.
    { bg = "di", name = "Theramore Care Package", extra = "supplies", giver = "bryanna", isOnePerLevel = true,
      objective = "A gift of rations and bandages for Darkspear Islands.", standing = FRIENDLY,
      versions = { { 98915, 50 }, { 98914, 40 }, { 98913, 30 } } },
    { bg = "av", name = "The Sovereign Imperative", rep = 100, giver = "rotimer",
      objective = "Speak with Lieutenant Haggerdin outside of Alterac Valley.", versions = { { 7261, 51 } } },
    { bg = "av", name = "Proving Grounds", rep = 100, extra = "insignia", giver = "haggerdin",
      objective = "Get the Stormpike Banner from the Icewing Caverns, southwest of Dun Baldar.",
      versions = { { 7162, 51 } }, after = { "The Sovereign Imperative", 7261 } },
    { bg = "av", name = "Rise and Be Recognized", rep = 100, extra = "insignia", giver = "haggerdin",
      objective = "Present your insignia; you get its next rank.", versions = { { 7168, 51 } }, standing = FRIENDLY,
      after = { "Proving Grounds", 7162 } },
    { bg = "av", name = "Honored Amongst the Guard", rep = 100, extra = "insignia", giver = "haggerdin",
      objective = "Present your insignia; you get its next rank.", versions = { { 7169, 51 } }, standing = HONORED,
      after = { "Rise and Be Recognized", 7168 } },
    { bg = "av", name = "Earned Reverence", rep = 150, extra = "insignia", giver = "haggerdin",
      objective = "Present your insignia; you get its next rank.", versions = { { 7170, 51 } }, standing = REVERED,
      after = { "Honored Amongst the Guard", 7169 } },
    { bg = "av", name = "Legendary Heroes", rep = 200, extra = "insignia", giver = "haggerdin",
      objective = "Present your insignia; you get its next rank.", versions = { { 7171, 51 } },
      standing = EXALTED_STANDING,
      after = { "Earned Reverence", 7170 } },
    { bg = "av", name = "The Eye of Command", rep = 200, extra = "insignia", giver = "haggerdin",
      objective = "Present your insignia; you get its next rank.", versions = { { 7172, 51 } },
      standing = EXALTED_STANDING, points = EXALTED + 999,
      after = { "Legendary Heroes", 7171 } },
    { bg = "av", name = "The Battle of Alterac", rep = 200, giver = "stonehewer",
      objective = "Defeat Drek'Thar.", versions = { { 7141, 58 } } },
    { bg = "av", name = "Hero of the Stormpike", rep = 10, extra = "weapon", giver = "stonehewer",
      objective = "Choose one of four weapons.", versions = { { 8271, 51 } },
      after = { "The Battle of Alterac", 7141 } },
    { bg = "av", name = "The Quartermaster", rep = 10, giver = "boombellow",
      objective = "Speak with the Stormpike Quartermaster.", versions = { { 7121, 51 } } },
    { bg = "av", name = "Capture a Mine", rep = 100, giver = "durgen",
      objective = "Capture a mine the Stormpike do not control.", versions = { { 7122, 51 } },
      after = { "The Quartermaster", 7121 } },
    { bg = "av", name = "Towers and Bunkers", rep = 100, giver = "durgen",
      objective = "Destroy the banner at an enemy tower or bunker.", versions = { { 7102, 51 } } },
    { bg = "av", name = "Alterac Valley Graveyards", rep = 100, giver = "durgen",
      objective = "Assault a graveyard.", versions = { { 7081, 51 } } },
    { bg = "av", name = "Armor Scraps", rep = 100, giver = "murgot",
      objective = "Bring 20 Armor Scraps.", versions = { { 7223, 51 } } },
    { bg = "av", name = "Brotherly Love", rep = 100, giver = "philips",
      objective = "Slay Commander Louis Philips in Frostwolf territory.", versions = { { 7282, 51 } } },
    { bg = "av", name = "Fallen Sky Lords", rep = 100, giver = "duffy",
      objective = "Find the wing commanders Slidore, Vipore and Ichman in Frostwolf territory.",
      versions = { { 7301, 51 } } },
}
ns.Localize(ALLIANCE_ONCE)

-- Those of the Horde: names, objectives and reputation from the tooltips of Wowhead
-- (https://nether.wowhead.com/forever/tooltip/quest/<id>) and https://foreverchanges.pro/quest/<id>; levels, quest
-- givers and what has to come first from outof.games, read on 2026-12-27. Nothing of it is tested in game. Concluded
-- from the quests of the Alliance: the honor (Wowhead confirms it for the marks of Arathi Basin), that Take Four Bases
-- gives four times 200, and Exalted 999.
-- Left out like their counterparts: "Quell the Silverwing Usurpers" (8294, 8295) and "Speak with Voggah Deathgrip", for
-- which no quest giver is named.
local HORDE_ONCE = {
    { bg = "ab", name = "The Battle for Arathi Basin!", rep = 200, giver = "dwire",
      objective = "Assault the mine, the lumber mill, the blacksmith and the stable.", isOnePerLevel = true,
      versions = { { 8120, 50 }, { 8169, 40 }, { 8170, 30 }, { 8171, 20 } } },
    { bg = "ab", name = "Take Four Bases", rep = 800, giver = "dwire",
      objective = "Hold four bases at the same time.", versions = { { 8121, 60 } }, standing = FRIENDLY },
    { bg = "ab", name = "Take Five Bases", rep = 200, extra = "tabard", giver = "dwire",
      objective = "Hold five bases at the same time.", versions = { { 8122, 60 } }, standing = EXALTED_STANDING },
    { bg = "ab", name = "Defiler's Care Package", rep = 10, extra = "supplies", giver = "twing", isOnePerLevel = true,
      objective = "A gift of rations and bandages for Arathi Basin.", standing = FRIENDLY,
      versions = { { 8265, 45 }, { 8264, 35 }, { 8263, 25 } } },
    { bg = "di", name = "The Battle for Darkspear Islands!", rep = 200, giver = "nizook",
      objective = "Win a game.", isOnePerLevel = true, versions = { { 98908, 50, 100 }, { 98907, 40, 50 },
          { 98906, 30, 30 } } },
    { bg = "di", name = "Conquering the Island", rep = 200, giver = "nizook",
      objective = "Win while holding at least three bases.", versions = { { 98919, 50, 100 } }, standing = FRIENDLY },
    { bg = "di", name = "Take Full Control", rep = 200, extra = "tabard", giver = "nizook",
      objective = "Win while holding all four bases.", versions = { { 98916, 50, 100 } }, standing = EXALTED_STANDING },
    -- The sources name 10 reputation with The Defilers, probably a mistake.
    { bg = "di", name = "Darkspear's Care Package", extra = "supplies", giver = "creeg", isOnePerLevel = true,
      objective = "A gift of rations and bandages for Darkspear Islands.", standing = FRIENDLY,
      versions = { { 98912, 50 }, { 98911, 40 }, { 98910, 30 } } },
    { bg = "av", name = "In Defense of Frostwolf", rep = 100, giver = "rokhstrom",
      objective = "Speak with Warmaster Laggrond outside of Alterac Valley.", versions = { { 7241, 51 } } },
    { bg = "av", name = "Proving Grounds", rep = 100, extra = "insignia", giver = "laggrond",
      objective = "Get the Frostwolf Banner from the Wildpaw cavern, southeast of the main base.",
      versions = { { 7161, 51 } }, after = { "In Defense of Frostwolf", 7241 } },
    { bg = "av", name = "Rise and Be Recognized", rep = 100, extra = "insignia", giver = "laggrond",
      objective = "Present your insignia; you get its next rank.", versions = { { 7163, 51 } },
      standing = FRIENDLY,
      after = { "Proving Grounds", 7161 } },
    { bg = "av", name = "Honored Amongst the Clan", rep = 100, extra = "insignia", giver = "laggrond",
      objective = "Present your insignia; you get its next rank.", versions = { { 7164, 51 } },
      standing = HONORED,
      after = { "Rise and Be Recognized", 7163 } },
    { bg = "av", name = "Earned Reverence", rep = 150, extra = "insignia", giver = "laggrond",
      objective = "Present your insignia; you get its next rank.", versions = { { 7165, 51 } },
      standing = REVERED,
      after = { "Honored Amongst the Clan", 7164 } },
    { bg = "av", name = "Legendary Heroes", rep = 200, extra = "insignia", giver = "laggrond",
      objective = "Present your insignia; you get its next rank.", versions = { { 7166, 51 } },
      standing = EXALTED_STANDING,
      after = { "Earned Reverence", 7165 } },
    { bg = "av", name = "The Eye of Command", rep = 200, extra = "insignia", giver = "laggrond",
      objective = "Present your insignia; you get its next rank.", versions = { { 7167, 51 } },
      standing = EXALTED_STANDING, points = EXALTED + 999,
      after = { "Legendary Heroes", 7166 } },
    { bg = "av", name = "The Battle for Alterac", rep = 200, giver = "voggah",
      objective = "Defeat Vanndar Stormpike.", versions = { { 7142, 58 } } },
    { bg = "av", name = "Hero of the Frostwolf", rep = 10, extra = "weapon", giver = "voggah",
      objective = "Choose one of four weapons.", versions = { { 8272, 51 } },
      after = { "The Battle for Alterac", 7142 } },
    { bg = "av", name = "Speak with our Quartermaster", rep = 10, giver = "jotek",
      objective = "Speak with the Frostwolf Quartermaster.", versions = { { 7123, 51 } } },
    { bg = "av", name = "Capture a Mine", rep = 100, giver = "teeka",
      objective = "Capture a mine the Frostwolf do not control.", versions = { { 7124, 51 } },
      after = { "Speak with our Quartermaster", 7123 } },
    { bg = "av", name = "Towers and Bunkers", rep = 100, giver = "teeka",
      objective = "Capture an enemy tower.", versions = { { 7101, 51 } } },
    { bg = "av", name = "The Graveyards of Alterac", rep = 100, giver = "teeka",
      objective = "Assault a graveyard.", versions = { { 7082, 51 } } },
    { bg = "av", name = "Enemy Booty", rep = 100, giver = "regzar",
      objective = "Bring 20 Armor Scraps.", versions = { { 7224, 51 } } },
    { bg = "av", name = "Brotherly Love", rep = 100, giver = "louis",
      objective = "Slay Commander Karl Philips in Stormpike territory.", versions = { { 7281, 51 } } },
    { bg = "av", name = "Fallen Sky Lords", rep = 100, giver = "mulfort",
      objective = "Find the wing commanders Guse, Jeztor and Mulverick in Stormpike territory.",
      versions = { { 7302, 51 } } },
}
ns.Localize(HORDE_ONCE)

-- For both sides, at the end of their lists.
local ARENA = {
    { place = "Gurubashi", name = "Arena Master", giver = "mithril",
      objective = "Win the trinket Arena Master from the chest in the Gurubashi Arena; it starts the quest.",
      versions = { { 7810, 1 } } },
    { place = "Gurubashi", name = "Arena Grandmaster", extra = "trinket", giver = "mithril", reward = 19024,
      objective = "Bring 12 trinkets Arena Master.", versions = { { 7838, 1 } }, after = { "Arena Master", 7810 } },
}
ns.Localize(ARENA)

-- Marks for reputation, as often as wanted. The quests below are those of the first time, which gives more (first);
-- the ones after it have IDs of their own, and the game does not remember them. Without bg: marks of all four.
-- One version done closes the first time of the others, too.
local ALLIANCE_MARKS = {
    { bg = "wsg", name = "Fight for Warsong Gulch", rep = 100, first = 150, giver = "general",
      versions = { { 8403, 60, 100 }, { 8402, 50, 50 }, { 8401, 40, 40 }, { 8400, 30, 30 }, { 8399, 20, 20 },
          { 8372, 10, 10 } } },
    { bg = "ab", name = "Claiming Arathi Basin", rep = 100, first = 150, giver = "general",
      versions = { { 8396, 60, 100 }, { 8395, 50, 50 }, { 8394, 40, 40 }, { 8393, 30, 30 }, { 8374, 20, 20 } } },
    { bg = "di", name = "Darkspear Islands Clash", rep = 100, first = 150, giver = "general",
      versions = { { 98901, 60, 100 }, { 98899, 50, 50 }, { 98897, 40, 40 }, { 98895, 30, 30 } } },
    { bg = "av", name = "Remember Alterac Valley!", rep = 100, first = 150, giver = "general",
      versions = { { 8375, 51, 75 } } },
    { name = "Concerted Efforts", rep = 100, first = 150, giver = "general",
      more = { av = { 150, 200 } }, versions = { { 8371, 51, 500 } } },
}
ns.Localize(ALLIANCE_MARKS)

-- Wowhead shows 150 for the first and 100 for the repeatable ones here, too.
local HORDE_MARKS = {
    { bg = "wsg", name = "Battle of Warsong Gulch", rep = 100, first = 150, giver = "warbringer",
      versions = { { 8430, 60, 100 }, { 8429, 50, 50 }, { 8428, 40, 40 }, { 8427, 30, 30 }, { 8426, 20, 20 },
          { 8368, 10, 10 } } },
    { bg = "ab", name = "Conquering Arathi Basin", rep = 100, first = 150, giver = "warbringer",
      versions = { { 8439, 60, 100 }, { 8438, 50, 50 }, { 8437, 40, 40 }, { 8436, 30, 30 }, { 8370, 20, 20 } } },
    { bg = "di", name = "Conflict at Darkspear Islands", rep = 100, first = 150, giver = "warbringer",
      versions = { { 98893, 60, 100 }, { 98891, 50, 50 }, { 98889, 40, 40 }, { 98887, 30, 30 } } },
    { bg = "av", name = "Invaders of Alterac Valley", rep = 100, first = 150, giver = "warbringer",
      versions = { { 8369, 51, 75 } } },
    { name = "For Great Honor", rep = 100, first = 150, giver = "warbringer",
      more = { av = { 150, 200 } }, versions = { { 8367, 51, 500 } } },
}
ns.Localize(HORDE_MARKS)

local QUESTS = {
    Alliance = { once = ALLIANCE_ONCE, marks = ALLIANCE_MARKS },
    Horde = { once = HORDE_ONCE, marks = HORDE_MARKS },
}

-- Returns "done", "ready" (to turn in), "active" or "open", and for quests in the log how much is done and needed.
function ns.GetQuestState(quest)
    if C_QuestLog.IsQuestFlaggedCompleted(quest) then
        return "done"
    elseif not C_QuestLog.IsOnQuest(quest) then
        return "open"
    end
    local done, needed = 0, 0
    for _, objective in ipairs(C_QuestLog.GetQuestObjectives(quest) or {}) do
        done = done + objective.numFulfilled
        needed = needed + objective.numRequired
    end
    return C_QuestLog.IsComplete(quest) and "ready" or "active", done, needed
end

-- The usual time of a game with its share of queueing, or nil before the first one.
local function GetGameSeconds(bg)
    local games, seconds, kills = 0, 0, 0
    for _, match in ipairs(ns.char.matches) do
        if match.name == bg.name and match.result ~= "left" then
            games = games + 1
            seconds = seconds + match.finish - match.start
            kills = kills + (match.score and match.score.honorableKills or 0)
        end
    end
    if games > 0 then
        return seconds / games * (1 + ns.GetQueueShare()), kills / games
    end
end

-- The ten weeks. state: as above, or "locked" (after an earlier week) or "later" (not out yet).
-- forecast: "~2 BGs, ~36m", from the player's own games.
function ns.GetFieldOfHonor()
    local info = ns.GetRankInfo()
    local list = {}
    for index, week in ipairs(WEEKS) do
        local state, done, needed = ns.GetQuestState(week.quest)
        if state == "open" and info and info.weekNumber and info.weekNumber < index then
            state = "later"
        elseif state == "open" and index > 1 and list[index - 1].state ~= "done" then
            state = "locked"
        end
        local name = week.name
        if not week.points and state ~= "later" then -- what the addon does not know yet, the game does
            local objectives = C_QuestLog.GetQuestObjectives(week.quest)
            name = objectives and objectives[1] and objectives[1].text or name
        end
        local entry = {
            kind = "week", key = "week" .. index, quest = week.quest, week = index, name = name, points = week.points,
            note = week.note, unit = week.kills and L["Kills"] or week.games and L["Games"] or week.duels
                and L["Duels"],
            hasLegacy = week.hasLegacy, games = week.games, kills = week.kills, state = state,
            done = done, needed = needed, giver = PEOPLE.wizzik,
        }
        local bg = week.bg and ns.GetBattlegroundByKey(week.bg)
        entry.bg = bg
        local seconds, kills = nil, nil
        if bg and state ~= "done" and state ~= "ready" then
            seconds, kills = GetGameSeconds(bg)
        end
        if seconds and (week.games or kills > 0) then
            local missing = (week.games or week.kills) - (done or 0)
            local games = math.ceil(week.games and missing or missing / kills)
            entry.gamesLeft, entry.secondsLeft = games, games * seconds
            entry.forecast = ns.FormatForecast(games, games * seconds)
        end
        list[index] = entry
    end
    return list
end

-- The versions to show: the one for the character's level, or all of them.
local function GetVersions(quest, hasAllLevels)
    if hasAllLevels then
        return quest.versions
    end
    for _, version in ipairs(quest.versions) do
        if version[2] <= UnitLevel("player") then
            return { version }
        end
    end
    return {}
end

local function IsAnyDone(quests, first)
    for index = first, #quests do
        local quest = quests[index]
        if C_QuestLog.IsQuestFlaggedCompleted(type(quest) == "table" and quest[1] or quest) then
            return true
        end
    end
    return false
end

-- "Revered", or "Exalted 999" if points, counted from Neutral on, say more than the standing.
function ns.FormatStandingNeeded(standing, points)
    return ns.GetStandingName(standing) .. (points and " " .. points - EXALTED or "")
end

-- What a quest needs, in the form of ns.GetRequirements.
function ns.GetQuestRequirements(quest)
    local level = UnitLevel("player")
    local list = { { text = L["Level "] .. quest.level, isMet = level >= quest.level, current = level } }
    if quest.standing then
        local reaction = ns.GetReaction(quest.bg)
        local points = quest.points and ns.GetReputationPoints(quest.bg) or 0
        list[#list + 1] = { text = ns.FormatStandingNeeded(quest.standing, quest.points),
            detail = ns.GetFactionName(quest.bg),
            isMet = reaction ~= nil and reaction >= quest.standing and points >= (quest.points or 0),
            current = reaction and ns.GetStandingName(reaction), isStanding = true }
    end
    if quest.after then
        list[#list + 1] = { text = quest.after[1], isMet = IsAnyDone(quest.after, 2) }
    end
    return list
end

-- An open quest that cannot be accepted is "other" (for another level) or "locked", with the first thing missing.
local function CheckRequirements(entry, isOwnLevel)
    if entry.state ~= "open" then
        return
    elseif not isOwnLevel then
        entry.state = "other"
        return
    end
    for _, requirement in ipairs(ns.GetQuestRequirements(entry)) do
        if not requirement.isMet then
            entry.state, entry.missing = "locked", requirement
            return
        end
    end
end

local function AddQuests(list, quests, kind, hasAllLevels)
    for _, quest in ipairs(quests) do
        local own = GetVersions(quest)[1]
        local isClosed = (kind == "marks" or quest.isOnePerLevel) and IsAnyDone(quest.versions, 1)
        for _, version in ipairs(GetVersions(quest, hasAllLevels)) do
            local state, done, needed = ns.GetQuestState(version[1])
            local hasReward = quest.reward and C_Item.GetItemCount(quest.reward, true) > 0
            if version == own and (isClosed or hasReward) and state == "open" then
                state = "done"
            end
            list[#list + 1] = {
                kind = kind, key = "quest" .. version[1], quest = version[1], name = quest.name, level = version[2],
                hasLevels = #quest.versions > 1, state = state, done = done, needed = needed,
                bg = quest.bg and ns.GetBattlegroundByKey(quest.bg), rep = quest.rep, first = quest.first,
                more = quest.more, extra = quest.extra, honor = version[3], objective = quest.objective,
                giver = PEOPLE[quest.giver], standing = quest.standing, after = quest.after,
                points = quest.points, place = quest.place,
            }
            CheckRequirements(list[#list], version == own)
        end
    end
end

-- Returns the quests done once,
-- the repeatable ones for marks and the other repeatable ones (kind "other").
-- The state of one for marks is that of its first time.
function ns.GetBattlegroundQuests(hasAllLevels)
    local once, repeatable = {}, {}
    local quests = QUESTS[UnitFactionGroup("player")]
    if quests then
        AddQuests(once, quests.once, "once", hasAllLevels)
        AddQuests(once, ARENA, "once", hasAllLevels)
        AddQuests(repeatable, quests.marks, "marks", hasAllLevels)
    end
    return once, repeatable
end

function ns.GetQuestByID(id)
    for _, list in ipairs({ ns.GetBattlegroundQuests(true) }) do
        for _, quest in ipairs(list) do
            if quest.quest == id then
                return quest
            end
        end
    end
end

-- The marks a repeatable quest takes, as a list of { bg, needed, owned }, and how often there are enough of them.
function ns.GetQuestMarks(quest)
    local list, times = {}, math.huge
    for _, bg in ipairs(quest.bg and { quest.bg } or ns.BATTLEGROUNDS) do
        local owned = ns.char.last["mark:" .. bg.key] or 0
        list[#list + 1] = { bg = bg, needed = ns.QUEST_MARKS, owned = owned }
        times = math.min(times, math.floor(owned / ns.QUEST_MARKS))
    end
    return list, times
end

-- The reputation a repeatable quest gives next with a battleground.
function ns.GetQuestReputation(quest, bg)
    local more = quest.more and quest.more[bg.key]
    if quest.state ~= "done" and quest.first then
        return more and more[2] or quest.first
    end
    return more and more[1] or quest.rep
end

-- How often a repeatable quest has to be done until Exalted, or nil once it is reached.
function ns.GetTimesToExalted(quest)
    local standing = ns.GetReputationPoints(quest.bg)
    if not standing or standing >= EXALTED then
        return nil
    end
    local missing = EXALTED - standing
    if quest.state ~= "done" and quest.first then
        return 1 + math.ceil(math.max(0, missing - quest.first) / quest.rep)
    end
    return math.ceil(missing / quest.rep)
end

-- Legacy points --------------------------------------------------------------------------------

-- The twelve that come from PvP, table Achievement. Each exists twice, the reason is unknown; one done is enough.
local LEGACY = {
    { label = "Rank", entries = {
        { ids = { 62041, 64021 }, rank = 3 }, { ids = { 62042, 64022 }, rank = 7 },
        { ids = { 62043, 64023 }, rank = 10 }, { ids = { 62044, 64024 }, rank = 13 },
        { ids = { 62045, 64025 }, rank = 14 } } },
    { label = "Exalted", entries = {
        { ids = { 62046, 64026 }, bg = "av" }, { ids = { 62047, 64027 }, bg = "ab" },
        { ids = { 62048, 64028 }, bg = "wsg" }, { ids = { 62049, 64029 }, bg = "di" } } },
    { label = "Field of Honor", entries = {
        { ids = { 63340, 64031 }, week = 4 }, { ids = { 63341, 64032 }, week = 7 },
        { ids = { 63342, 64033 }, week = 10 } } },
}
ns.Localize(LEGACY)
ns.LEGACY_IDS = {}
for _, group in ipairs(LEGACY) do
    for _, entry in ipairs(group.entries) do
        for _, id in ipairs(entry.ids) do
            ns.LEGACY_IDS[#ns.LEGACY_IDS + 1] = id
        end
    end
end

local function IsAchievementDone(ids)
    for _, id in ipairs(ids) do
        if C_AchievementInfo.IsValidAchievement(id) and select(4, GetAchievementInfo(id)) then
            return true
        end
    end
    return false
end

-- Returns the groups as { label, entries, done } with entries as { key, name, isDone, rank, bg, week }, then how many
-- points are done and how many there are.
function ns.GetLegacy()
    local groups, done, total = {}, 0, 0
    for index, group in ipairs(LEGACY) do
        local entries, groupDone = {}, 0
        for _, entry in ipairs(group.entries) do
            local bg = entry.bg and ns.GetBattlegroundByKey(entry.bg)
            local isDone = IsAchievementDone(entry.ids)
            entries[#entries + 1] = {
                kind = "legacy", key = "legacy" .. entry.ids[1], isDone = isDone, rank = entry.rank, bg = bg,
                week = entry.week, state = isDone and "done" or "open",
                name = entry.rank and ns.GetRankName(entry.rank) or bg and L[bg.name] or L["Week "] .. entry.week,
            }
            groupDone = groupDone + (isDone and 1 or 0)
        end
        groups[index] = { label = group.label, entries = entries, done = groupDone }
        done, total = done + groupDone, total + #entries
    end
    return groups, done, total
end

-- What the points of the whole account buy (https://forg.gg/en/forever/legacy, a search excerpt; names confirmed in
-- game). For 15 points the game has no name, only a long description, so the names from here come first.
local REWARDS = {
    { points = 15, name = "Replica Ironforge Air Rifle" }, { points = 25, name = "Spectral Bear Cub" },
    { points = 40, name = "Spectral Bear Tabard" }, { points = 55, name = "Reins of the Spectral Bear" },
}
ns.Localize(REWARDS)
ns.LEGACY_VENDOR = "Innkeeper Wiley, Ratchet"

-- Returns the points of the account, or nil if unknown, and the rewards as { points, name }.
function ns.GetLegacyRewards()
    local points = C_MajorFactions.GetCurrentRenownLevel(LEGACY_FACTION)
    local rewards = {}
    for _, info in ipairs(C_MajorFactions.GetRenownLevels(LEGACY_FACTION) or {}) do
        for _, reward in ipairs(C_MajorFactions.GetRenownRewardsForLevel(LEGACY_FACTION, info.level) or {}) do
            local name = reward.name or reward.description
            for _, known in ipairs(REWARDS) do
                name = known.points == info.level and known.name or name
            end
            if name and name ~= "" then
                rewards[#rewards + 1] = { points = info.level, name = name }
            end
        end
    end
    return points, rewards[1] and rewards or REWARDS
end
