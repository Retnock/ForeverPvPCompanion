-- Keys the player sets in the options. They press hidden buttons with override bindings, so the key bindings of
-- the game stay as they are: without the addon every key does what it did before.
local _, ns = ...

ns.HOTKEYS = {
    { key = "mini", label = "Mini view", note = "Opens and closes it.", run = function() ns.ToggleMini() end },
    { key = "dashboard", label = "Dashboard", note = "Opens and closes it.",
      run = function() ns.ToggleDashboard() end },
    { key = "map", label = "Map", note = "Opens and closes the map in a battleground.",
      run = function() ns.ToggleMap() end },
    { key = "range", label = "Time range", note = "The next range of the dashboard, and of what follows it.",
      run = function() ns.SetDashboardRange(ns.GetNextRange(ns.db.dashboard.range)) end },
    -- These press the buttons of Companion.lua, and only while those are shown.
    { key = "next", label = "Next place", note = "Callouts are for the next base, tower or flag.", isCall = true },
    { key = "call1", label = "Button 1", note = "1 inc. Alterac Valley: 1-3 inc. Warsong Gulch: Flag room.",
      isCall = true },
    { key = "call2", label = "Button 2", note = "2 inc. Alterac Valley: 4-6 inc. Warsong Gulch: Roof.", isCall = true },
    { key = "call3", label = "Button 3", note = "3 inc. Alterac Valley: 7-9 inc. Warsong Gulch: Tunnel.",
      isCall = true },
    { key = "call4", label = "Button 4", note = "4 inc. Alterac Valley: 10-14 inc. Warsong Gulch: Ramp.",
      isCall = true },
    { key = "call5", label = "Button 5", note = "5+ inc. Alterac Valley: 15+ inc. Warsong Gulch: Graveyard.",
      isCall = true },
    { key = "call6", label = "Button 6", note = "Only Warsong Gulch: Middle.", isCall = true },
    { key = "safe", label = "Safe", note = "Not in Warsong Gulch.", isCall = true },
    { key = "help", label = "Help", note = "In every battleground.", isCall = true },
    { key = "omw", label = "OMW", note = "On my way. In every battleground.", isCall = true },
    { key = "attack", label = "Attack", note = "In every battleground.", isCall = true },
    { key = "defend", label = "Defend", note = "In every battleground.", isCall = true },
    { key = "leaving", label = "Leaving", note = "Not in Warsong Gulch.", isCall = true },
}
ns.Localize(ns.HOTKEYS)

-- Short names for keys, always capital letters and never more than two signs: "N1" is 1 on the number pad, "M4" the
-- fourth mouse button, "WU" the wheel up. Letters, digits and F1 to F12 stay as they are.
local SHORT_KEYS = {
    NUMLOCK = "NL", NUMPADDIVIDE = "N/", NUMPADMULTIPLY = "N*", NUMPADMINUS = "N-", NUMPADPLUS = "N+",
    NUMPADDECIMAL = "N.", NUMPADENTER = "NE", NUMPADEQUALS = "N=", MOUSEWHEELUP = "WU", MOUSEWHEELDOWN = "WD",
    SPACE = "SP", TAB = "TB", CAPSLOCK = "CL", ENTER = "ET", BACKSPACE = "BS", INSERT = "IN", DELETE = "DE",
    HOME = "HM", END = "EN", PAGEUP = "PU", PAGEDOWN = "PD", UP = "UP", DOWN = "DN", LEFT = "LT", RIGHT = "RT",
    PRINTSCREEN = "PS", SCROLLLOCK = "SL", PAUSE = "PA",
}
local SHORT_MODIFIERS = { ALT = "A", CTRL = "C", SHIFT = "S", META = "CM" }

-- "CTRL-SHIFT-NUMPAD1" becomes "CSN1".
function ns.GetShortKey(binding)
    local modifiers, key = "", binding
    while true do
        local modifier, rest = key:match("^(%u+)%-(.+)$")
        if not SHORT_MODIFIERS[modifier] then
            break
        end
        modifiers, key = modifiers .. SHORT_MODIFIERS[modifier], rest
    end
    local short = SHORT_KEYS[key] or key:gsub("^NUMPAD(%d)$", "N%1"):gsub("^BUTTON(%d+)$", "M%1")
    if short:find("^%w+$") then
        short = short:sub(1, 3) -- anything unknown, such as the keys of a gamepad
    end
    return modifiers .. short
end

local owner
local isWaiting = false -- the game locks key bindings during combat

function ns.UpdateHotkeys()
    if not owner then
        return
    end
    isWaiting = InCombatLockdown()
    if isWaiting then
        return
    end
    ClearOverrideBindings(owner)
    for _, hotkey in ipairs(ns.HOTKEYS) do
        local key = ns.db.hotkeys[hotkey.key]
        local button = hotkey.isCall and ns.GetCallButton(hotkey.key) or hotkey.button
        if key and button then
            SetOverrideBindingClick(owner, false, key, button)
        end
    end
end

-- binding: a key like "CTRL-P", or nil for none. A key belongs to one function only.
function ns.SetHotkey(key, binding)
    for other, current in pairs(ns.db.hotkeys) do
        if current == binding then
            ns.db.hotkeys[other] = nil
        end
    end
    ns.db.hotkeys[key] = binding
    ns.UpdateHotkeys()
    ns.UpdateMini() -- may show it
end

-- Called by Core.lua once the saved data is available.
function ns.StartHotkeys()
    ns.db.hotkeys = ns.db.hotkeys or {}
    owner = CreateFrame("Frame")
    for _, hotkey in ipairs(ns.HOTKEYS) do
        if hotkey.run then
            hotkey.button = "ForeverPvPCompanionHotkey_" .. hotkey.key
            local button = CreateFrame("Button", hotkey.button, UIParent)
            button:SetScript("OnClick", hotkey.run)
        end
    end
    owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    owner:SetScript("OnEvent", function()
        if isWaiting then
            ns.UpdateHotkeys()
        end
    end)
    ns.UpdateHotkeys()
end
