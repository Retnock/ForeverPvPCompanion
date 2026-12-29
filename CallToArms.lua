-- Call to Arms: every week one battleground gives more honor and rank points (an article by Blizzard without numbers,
-- as quoted on https://wowhonor.com/guides/honor-and-rank-points/, read on 2026-12-27).
local _, ns = ...

local WEEK = 7 * 24 * 60 * 60

-- The turn in the game's table Holidays, build 1.60.1.71619 (wago.tools): 1842, 1840 and 1841 last a week each and
-- begin one week apart. Alterac Valley has no such week. That the turn takes three weeks is concluded.
local TURN = { "wsg", "di", "ab" }
local TURN_START = 1797998400 -- the reset on 23 Dec 2026 in Europe; Warsong Gulch, as players report, too

-- How the calendar names them in each language of the game (table HolidayNames, same build).
local CALENDAR_NAMES = {
    wsg = { "Warsong Gulch", "Kriegshymnenschlucht", "goulet des Chanteguerres", "Garganta Grito de Guerra",
        "Ravina Brado Guerreiro", "Ущелье Песни Войны", "전쟁노래 협곡", "战歌峡谷", "戰歌峽谷", "Warsongschlucht" },
    ab = { "Arathi Basin", "Arathibecken", "bassin Arathi", "Cuenca de Arathi", "Bacia Arathi", "Низина Арати",
        "아라시 분지", "阿拉希盆地" },
    av = { "Alterac Valley", "Alteractal", "vallée d'Alterac", "Valle de Alterac", "Vale Alterac",
        "Альтеракская долина", "알터랙 계곡", "奥特兰克山谷", "奧特蘭克山谷" },
    di = { "Darkspear Islands", "Darkspear-Inseln", "îles des Sombrelances", "Islas Lanza Negra", "Ilhas Lançanegra",
        "острова Черного Копья", "검은창 군도", "暗矛群岛", "暗矛島嶼" },
}

local function GetByKey(key)
    for _, bg in ipairs(ns.BATTLEGROUNDS) do
        if bg.key == key then
            return bg
        end
    end
end

-- What the table says about any time. The week of the region decides, not the exact hour.
function ns.GetCallToArmsByDate(stamp)
    local weekStart = C_DateAndTime.GetWeeklyResetStartTime()
    local weeks = math.floor((weekStart - TURN_START) / WEEK + 0.5) + math.floor((stamp - weekStart) / WEEK)
    return GetByKey(TURN[weeks % #TURN + 1])
end

-- The battleground named in the calendar of the game ("Call to Arms: Warsong Gulch"), or nil. The middle of the
-- week is read: on the day of the reset the calendar may name both the old and the new one.
local function ReadCalendar(weekStart)
    local day = date("*t", weekStart + WEEK / 2)
    -- Months count from the one the player looks at in the calendar.
    local open = C_Calendar.GetMonthInfo(0)
    local offset = (day.year - open.year) * 12 + day.month - open.month
    for index = 1, C_Calendar.GetNumDayEvents(offset, day.day) do
        local event = C_Calendar.GetDayEvent(offset, day.day, index)
        -- Events can be secret while the game restricts chat messages.
        if event and not ns.IsSecret(event) and not ns.IsSecret(event.title) and not ns.IsSecret(event.calendarType)
            and event.calendarType == "HOLIDAY" then
            for _, bg in ipairs(ns.BATTLEGROUNDS) do
                for _, name in ipairs(CALENDAR_NAMES[bg.key]) do
                    if event.title:find(name, 1, true) then
                        return bg
                    end
                end
            end
        end
    end
end

-- What the calendar says about this week, or nil. Remembered for the week, as it cannot always be read.
function ns.GetCallToArmsFromCalendar()
    local weekStart = C_DateAndTime.GetWeeklyResetStartTime()
    local saved = ns.db.callToArms
    if saved and saved.week == weekStart then
        return GetByKey(saved.key)
    end
    local bg = ReadCalendar(weekStart)
    if bg then
        ns.db.callToArms = { week = weekStart, key = bg.key }
    end
    return bg
end

-- The battleground of this week: the calendar decides, the table helps out.
function ns.GetCallToArms()
    return ns.GetCallToArmsFromCalendar() or ns.GetCallToArmsByDate(time())
end

-- The calendar is empty until it is asked for. Its events arrive a little later.
function ns.StartCallToArms()
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:SetScript("OnEvent", function()
        local today = C_DateAndTime.GetCurrentCalendarTime()
        C_Calendar.SetAbsMonth(today.month, today.year) -- as Blizzard's calendar does when it opens
        C_Calendar.OpenCalendar()
    end)
end

-- Rank points or marks for a result this week. key: "rank" or "mark"; without bg the general value.
function ns.GetResultReward(key, bg, result)
    local rewards = ns.RESULT_REWARDS[result]
    if not rewards then
        return nil
    elseif key == "mark" then
        return rewards.mark
    elseif bg and bg.hasNoRank then
        return 0
    end
    return bg and bg == ns.GetCallToArms() and rewards.rankCallToArms or rewards.rank
end
