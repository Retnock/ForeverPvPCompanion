-- Warns before honor or marks are lost to their cap: a message (Messages.lua) as soon as one of them is near it,
-- whatever it came from.
local _, ns = ...
local L = ns.L

local settings -- ns.db.warnings: { isShown, honor, marks }; honor and marks: from how many on to warn

-- Limits and defaults of the two values, for the options.
ns.WARNING_LIMITS = {
    honor = { lowest = 10000, highest = 25000, default = 20000, step = 1000, Format = ns.Format },
    marks = { lowest = 10, highest = 30, default = 25, step = 1, Format = ns.Format },
}

local CHECK_SECONDS = 5
local EXAMPLE_MARKS = 28

local function GetNote(currency, owned, cap)
    if owned >= cap then
        return currency.bg and L["Every new mark is lost."] or L["All new honor is lost."]
    end
    local lost = owned + ns.RESULT_REWARDS.win.mark - cap
    if currency.bg and lost > 0 then
        return L["The next win would lose %d."]:format(lost)
    end
    return ns.Format(cap - owned) .. L[" more until the cap."]
end

local function GetPicture(currency)
    if currency.bg then
        return { icon = C_Item.GetItemIconByID(currency.bg.mark) }
    end
    local info = C_CurrencyInfo.GetCurrencyInfo(ns.HONOR_CURRENCY_ID)
    return { icon = info and info.iconFileID, letter = "H" }
end

-- currency: of ns.CURRENCIES.
local function Warn(currency, owned, cap, key, onRemind)
    local name = currency.bg and currency.label .. L[" marks"] or currency.label
    ns.ShowMessage({ key = key, onRemind = onRemind, picture = GetPicture(currency),
        title = ns.COLORS.label:format(name .. (owned >= cap and L[" full"] or L[" almost full"])),
        note = ("%s / %s     "):format(ns.Format(owned), ns.Format(cap))
            .. ns.COLORS.muted:format(GetNote(currency, owned, cap)),
        onClick = function()
            if not ns.db.dashboard.hiddenPages.gear then
                ns.OpenGearCurrency(currency.key)
            end
        end })
end

-- By currency: whether it was near its cap at the last check. Only what is the same twice counts, since the game
-- reports wrong values for a moment around a loading screen.
local wasNear = {}
local isNewSession = true

-- Once a currency is below the value of the options again, what the player chose for its message is forgotten, "never",
-- too.
function ns.CheckCaps()
    if not ns.ready or ns.IsTravelling() or ns.char.pending then
        return
    end
    local reminders = ns.char.capReminders or {}
    ns.char.capReminders = reminders
    if isNewSession then
        isNewSession = false
        ns.RenewReminders(reminders)
    end
    for _, currency in ipairs(ns.CURRENCIES) do
        local id, key = currency.key, "cap:" .. currency.key
        local owned, cap, isNear = ns.GetCurrency(id)
        isNear = isNear or false
        local isKnown = wasNear[id] == isNear
        wasNear[id] = isNear
        if isKnown and not isNear then
            reminders[id] = nil
            ns.DropMessage(key)
        elseif isKnown and settings.isShown and ns.IsReminderDue(reminders, id) then
            Warn(currency, owned, cap, key, function(choice) ns.SetReminder(reminders, id, choice) end)
        end
    end
end

function ns.ShowWarningExample()
    for _, currency in ipairs(ns.CURRENCIES) do
        if currency.key == "av" then
            Warn(currency, EXAMPLE_MARKS, ns.MARK_CAP, "capExample", function() end)
        end
    end
end

-- Called by Core.lua once the saved data is available.
function ns.StartWarning()
    ns.db.warnings = ns.db.warnings or {}
    settings = ns.db.warnings
    if settings.isShown == nil then
        settings.isShown = true
    end
    settings.position = nil -- until 0.6.0 the warning was a window of its own
    for key, limits in pairs(ns.WARNING_LIMITS) do
        settings[key] = settings[key] or limits.default
    end
    C_Timer.NewTicker(CHECK_SECONDS, ns.CheckCaps)
end
