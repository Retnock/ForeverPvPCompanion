-- The example of the options: the current battleground, objectives, callouts and map with example values, to arrange
-- them outside of a battleground. It stays until "Off", a real battleground (Recorder.lua) or /reload.
local _, ns = ...

ns.EXAMPLE_CHOICES = { { key = "off", label = "Off" }, { key = "wsg", label = "WSG" }, { key = "ab", label = "AB" },
    { key = "av", label = "AV" }, { key = "di", label = "DI" } }
ns.Localize(ns.EXAMPLE_CHOICES)

-- since: how long ago the assault began, in seconds; it begins again when its time is over.
local STATES = {
    { key = "ab", score = { Alliance = 1160, Horde = 840 }, points = { stables = { owner = "Alliance" },
        mill = { owner = "Alliance" }, smith = { owner = "Horde", attacker = "Alliance", since = -22 },
        mine = { owner = "Horde" }, farm = { owner = "Horde" } } },
    { key = "di", score = { Alliance = 900, Horde = 1100 }, points = { camp = { owner = "Alliance" },
        cove = { owner = "Alliance" }, tower = { owner = "Horde", attacker = "Alliance", since = -38 },
        ruins = { owner = "Horde" } }, carriers = { Horde = { name = "Sylvanas Windrunner", class = "HUNTER" } },
        places = { Horde = { x = 0.6, y = 0.6 } } },
    { key = "wsg", score = { Alliance = 1, Horde = 2 }, points = {}, carriers = {
        Horde = { name = "Grom Hellscream", class = "WARRIOR" },
        Alliance = { name = "Malfurion Stormrage", class = "DRUID" } },
        places = { Horde = { x = 0.545, y = 0.36 }, Alliance = { x = 0.49, y = 0.66 } } },
    { key = "av", points = { dbNorth = { owner = "Alliance" },
        dbSouth = { owner = "Alliance", attacker = "Horde", since = -100 },
        icewing = { isDestroyed = true }, stonehearth = { owner = "Alliance", attacker = "Horde", since = -237 },
        iceblood = { owner = "Horde" }, towerPoint = { isDestroyed = true },
        fwEast = { owner = "Horde", attacker = "Alliance", since = -164 }, fwWest = { owner = "Horde" },
        aid = { owner = "Alliance" }, stormpike = { owner = "Alliance", attacker = "Horde", since = -188 },
        shYard = { owner = "Alliance" }, snowfall = { attacker = "Alliance", since = -50 },
        ibYard = { owner = "Horde" },
        fwYard = { owner = "Horde" }, hut = { owner = "Horde" } } },
}

function ns.GetExampleKey() return ns.example and ns.example.key or "off" end

-- ns.example: { key, name, start, gains, kills, GetState, isMiniClosed, isMapClosed }, name and start as in a recorded
-- match. Closed by hand, a window stays closed until another example is chosen.
function ns.SetExample(key)
    ns.example = nil
    for _, state in ipairs(ns.char.pending and {} or STATES) do
        if state.key == key then
            local began = time()
            ns.example = {
                key = key, start = began - 582, gains = { honor = 227, reputation = 33 }, kills = { 2, 15, 4 },
                GetState = function(Create)
                    local points = CopyTable(state.points)
                    for _, point in pairs(points) do
                        if point.since then
                            local seconds = key == "av" and 300 or 60
                            point.since = time() - (time() - began - point.since) % seconds
                        end
                    end
                    return Create(key, points, state.carriers or {}, state.places or {}, state.score)
                end,
            }
            for _, bg in ipairs(ns.BATTLEGROUNDS) do
                ns.example.name = bg.key == key and bg.name or ns.example.name
            end
        end
    end
    ns.UpdateMini()
    ns.UpdateMap()
end
