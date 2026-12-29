-- Entries in the lists of the game: the box with all addons at the minimap and the settings of the game (AddOns).
-- Both work without the minimap button, so that the options can always be found.
-- Fields of the .toc and functions: Blizzard_Minimap/Mainline/AddonCompartment.lua and Blizzard_Settings_Shared of
-- https://github.com/Gethe/wow-ui-source/tree/forever
local _, ns = ...
local L = ns.L

-- The box at the minimap. The .toc names these functions, so they have to be global.

function ForeverPvPCompanion_OnCompartmentClick(_, mouseButton)
    ns.HideTooltip()
    ns.ClickMinimapButton(mouseButton)
end

function ForeverPvPCompanion_OnCompartmentEnter(_, entry)
    ns.ShowTooltip(entry)
end

function ForeverPvPCompanion_OnCompartmentLeave()
    ns.HideTooltip()
end

-- The settings of the game: only a button that opens the options in the dashboard. Called by Core.lua.
function ns.StartAddonLists()
    local page = CreateFrame("Frame")
    page:Hide()
    local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Forever PvP Companion")
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", 16, -48)
    button:SetSize(160, 24)
    button:SetText(L["Open options"])
    button:SetScript("OnClick", function()
        if not InCombatLockdown() then -- windows of the game cannot be closed by addons during a fight
            HideUIPanel(SettingsPanel)
        end
        ns.OpenDashboard(ns.OPTIONS_PAGE)
    end)
    Settings.RegisterAddOnCategory((Settings.RegisterCanvasLayoutCategory(page, "Forever PvP Companion")))
end
