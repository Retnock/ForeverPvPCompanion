-- What each released version brought, the newest first, and when the player is told. The page is in ChangelogPage.lua.
-- This is the only place for these texts: tools/build_changelog.lua makes the CHANGELOG.md of a release from them.
local _, ns = ...
local L = ns.L

local CHECK_SECONDS = 5

-- Groups are shown in the order of ns.CHANGE_KINDS, note (optional) below them.
ns.CHANGELOG = {
    { version = "1.0.1", date = "30 Dec 2026", new = {
        'Added quest: "Field of Honor: Week 9" (kill 200 players in Alterac Valley)',
    } },
    { version = "1.0.0", date = "29 Dec 2026", new = {
        "First public release",
        "Goals for items, ranks, reputation, honor, marks, quests and legacy points, each with a forecast",
        "All PvP gear, quests and legacy points at a glance",
        "BG Companion: objectives, callouts and a map",
        "Statistics and history of battlegrounds, duels and open world",
        "A guide for everybody who is new to PvP",
        "Eight styles, in English and German",
    },
    note = "Thank you for trying it! Found a bug or have an idea? "
        .. "Click the bug icon at the top right of the dashboard." },
}
ns.Localize(ns.CHANGELOG)
ns.CHANGE_KINDS = {
    { key = "new", label = "New" },
    { key = "changed", label = "Changed" },
    { key = "fixed", label = "Fixed" },
}
ns.Localize(ns.CHANGE_KINDS)
ns.CHANGELOG_CHOICES = { { key = "once", label = "Once@changelog" }, { key = "never", label = "Never" } }
ns.Localize(ns.CHANGELOG_CHOICES)

local settings -- ns.db.changelog: { shows, seen, told }, the last two are versions

local function GetNewest() return ns.CHANGELOG[1].version end

function ns.GetChangelogChoice() return settings.shows end

function ns.SetChangelogChoice(key) settings.shows = key end

-- Whether the dashboard has to open with the changelog.
function ns.IsChangelogDue() return settings.shows == "once" and settings.seen ~= GetNewest() end

function ns.SetChangelogSeen()
    settings.seen, settings.told = GetNewest(), GetNewest()
    ns.DropMessage("changelog")
end

-- With only the mini view open: a message, once.
local function Tell()
    if not ns.IsChangelogDue() or settings.told == GetNewest() or not ns.ready or not ns.IsMiniShown()
        or InCombatLockdown() or ns.char.pending or ns.IsTravelling() or ns.GetOpenPage() or ns.IsSetupOpen() then
        return
    end
    settings.told = GetNewest()
    ns.ShowMessage({
        key = "changelog",
        title = ns.COLORS.heading:format(L["Version "] .. GetNewest()),
        note = L["Click to see what is new."],
        picture = { icon = "Interface\\AddOns\\ForeverPvPCompanion\\Media\\Book" },
        onClick = function() ns.OpenDashboard(ns.CHANGELOG_PAGE) end,
    })
end

-- Called by Core.lua. New players have nothing to catch up on.
function ns.StartChangelog(isFirstStart)
    ns.db.changelog = ns.db.changelog or { shows = "once" }
    settings = ns.db.changelog
    if isFirstStart or settings.shows == "never" then
        settings.seen = GetNewest()
    end
    C_Timer.NewTicker(CHECK_SECONDS, Tell)
end
