local ADDON_NAME, ns = ...
local L = ns.L

function ns.Print(message)
    print(ns.ForDark(ns.GetTitle() .. ": " .. message))
end

-- Slash command handlers by name; other files add their own.
ns.commands = {}

local function PrintHelp()
    ns.Print(ns.L["commands"])
    print(L["  /fpc dashboard - open or close the dashboard"])
    print(L["  /fpc options - open the options"])
    print(L["  /fpc mini - show or hide the mini view"])
    print(L["  /fpc map - show or hide the map of the battleground"])
    print(L["  /fpc summary - show the summary of the last battleground again"])
    print(L["  /fpc log - show this session and the last battlegrounds"])
    print(L["  /fpc diag - collect diagnostic data in a window you can copy from"])
end

SLASH_FOREVERPVPCOMPANION1 = "/fpc"
SlashCmdList.FOREVERPVPCOMPANION = function(input)
    local command = (input or ""):match("^%s*(%S*)"):lower()
    local handler = ns.commands[command]
    if handler then
        handler()
    else
        PrintHelp()
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
    if name ~= ADDON_NAME then
        return
    end
    self:UnregisterEvent(event)

    local isFirstStart = ForeverPvPCompanionDB == nil
    ForeverPvPCompanionDB = ForeverPvPCompanionDB or {}
    ns.db = ForeverPvPCompanionDB
    -- Shown by /fpc diag: if this never rises above 1, saved data is not restored.
    ns.db.loadCount = (ns.db.loadCount or 0) + 1

    ns.db.battlegroundLogs = nil -- the log for building the BG Companion, gone since 0.8.0
    if ns.db.style == "ledger" then -- its name for a short time
        ns.db.style = nil
    end
    ns.StartLanguage()
    ns.SetStyle(ns.db.style)
    ns.StartErrors()
    ns.StartCallToArms()
    ns.StartRecorder()
    ns.StartEncounters()
    ns.StartObjectives()
    ns.StartMini()
    ns.StartCompanion()
    ns.StartMap()
    ns.StartSummary()
    ns.StartWarning()
    ns.StartMessages()
    ns.StartDashboard()
    ns.StartGear()
    ns.StartGoals()
    ns.StartMinimapButton()
    ns.StartAddonLists()
    ns.StartHotkeys()
    ns.StartSetup(isFirstStart)
    ns.StartChangelog(isFirstStart)
    ns.Print(L["loaded. Type /fpc for commands."])
end)
