-- What PvP items cost: honor, the marks of the four battlegrounds and gold. How much the player has, and the caps.
local _, ns = ...

-- In the order of the page "Gear". bg: one of ns.BATTLEGROUNDS.
ns.CURRENCIES = { { key = "honor", label = "Honor" } }
for _, bg in ipairs(ns.BATTLEGROUNDS) do
    ns.CURRENCIES[#ns.CURRENCIES + 1] = { key = bg.key, label = bg.key:upper(), bg = bg }
end
ns.CURRENCIES[#ns.CURRENCIES + 1] = { key = "gold", label = "Gold" }
ns.Localize(ns.CURRENCIES)

-- Returns how much the player has, the cap, and whether it is near, which the options decide. Gold (in copper) has no
-- cap.
function ns.GetCurrency(key)
    if ns.evaluatedExample then -- see ns.GetGoals
        local cap = key == "honor" and 25000 or key == "gold" and 0 or ns.MARK_CAP
        return ns.evaluatedExample.currencies[key], cap, false
    end
    if key == "gold" then
        return GetMoney()
    end
    local owned = ns.char.last[key == "honor" and "honor" or "mark:" .. key] or 0
    local cap = ns.MARK_CAP
    if key == "honor" then
        local info = C_CurrencyInfo.GetCurrencyInfo(ns.HONOR_CURRENCY_ID)
        cap = info and not ns.IsSecret(info.maxQuantity) and info.maxQuantity or 0
    end
    return owned, cap, cap > 0 and owned >= math.min(cap, ns.db.warnings[key == "honor" and "honor" or "marks"])
end
