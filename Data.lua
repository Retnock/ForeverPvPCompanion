-- Game IDs. Read in game on build 1.60.1.71619 unless marked otherwise.
local _, ns = ...

ns.PVP_RANK_FACTION_ID = 2800
ns.HONOR_CURRENCY_ID = 1792

-- Per battleground.
ns.MARK_CAP = 30

-- What a battleground gives for its result. The marks, and rank points of 25 and 100 without and 35 and 150 with
-- Call to Arms, are measured in game or seen there in other addons; that all battlegrounds but Alterac Valley are
-- alike comes from players (https://wowhonor.com/guides/honor-and-rank-points/). Blizzard has published no numbers.
ns.RESULT_REWARDS = {
    win = { mark = 3, rank = 100, rankCallToArms = 150 },
    loss = { mark = 1, rank = 25, rankCallToArms = 35 },
}

-- Statistics over all battlegrounds.
ns.STAT_PLAYED = 839
ns.STAT_WON = 840

-- Outside of battlegrounds; the deaths are those by players everywhere. From the table Achievement of build
-- 1.60.1.71619 (wago.tools), not tested in game.
ns.STAT_WORLD_KILLS = 381
ns.STAT_WORLD_BLOWS = 1488
ns.STAT_DEATHS_BY_PLAYERS = 318
ns.STAT_DUELS_WON = 319
ns.STAT_DUELS_LOST = 320

-- map: the instance ID.
-- played, won, killingBlows, honorableKills, deaths: statistics; those of the kills are from the table Achievement, not
-- tested in game.
-- hasNoRank: gives no rank points.
-- repFaction: those of the Alliance are confirmed in game, those of the Horde are from the table Faction, not tested.
-- art: the loading screen, from the tables Map and LoadingScreens of build 1.60.1.71619 (wago.tools).
-- top: where the visible strip begins, as a share of the height; ratio: width by height as the game shows it.
-- x, y: top left corner of a detail that is recognized in a small picture.
ns.BATTLEGROUNDS = {
    { key = "wsg", name = "Warsong Gulch", mark = 20558, map = 489, repFaction = { Alliance = 890, Horde = 889 },
      played = 52, won = 105, killingBlows = 1497, honorableKills = 1115, deaths = 56,
      art = { file = 131883, top = 0.28, ratio = 4 / 3, x = 0.04, y = 0.3 } },
    { key = "ab", name = "Arathi Basin", mark = 20559, map = 529, repFaction = { Alliance = 509, Horde = 510 },
      played = 55, won = 51, killingBlows = 1496, honorableKills = 1114, deaths = 59,
      art = { file = 131820, top = 0.24, ratio = 4 / 3, x = 0, y = 0.13 } },
    { key = "av", name = "Alterac Valley", mark = 20560, map = 30, hasNoRank = true,
      repFaction = { Alliance = 730, Horde = 729 },
      played = 53, won = 49, killingBlows = 1495, honorableKills = 1113, deaths = 57,
      art = { file = 131861, top = 0.24, ratio = 4 / 3, x = 0.58, y = 0.2 } },
    { key = "di", name = "Darkspear Islands", mark = 274895, map = 2997, repFaction = { Alliance = 2799, Horde = 2798 },
      played = 64179, won = 64176, killingBlows = 64181, honorableKills = 64180, deaths = 64182,
      art = { file = 8423398, top = 0.36, ratio = 16 / 9, x = 0.28, y = 0.45 } },
}
