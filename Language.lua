-- The language of the addon: that of the game, or the one chosen in the options. English is written into the code,
-- ns.L["text"] gives it in the chosen language. German.lua has the German texts; a text without one stays English.
-- What the game says itself, such as the tooltip of an item, always has the language of the game.
local _, ns = ...

ns.LANGUAGES = { { key = "enUS", label = "English" }, { key = "deDE", label = "Deutsch" } }
-- By language: { texts, items = names by ID, game = texts of the game by their name there }.
ns.translations = { enUS = { texts = {}, items = {}, game = {} } }

local language = "enUS"
local texts, calls = {}, {} -- by the English text
local registered, translated = {}, {}
-- Only these fields of a table are texts to show, and everything without a name. Those of SKIPPED are left alone.
local FIELDS = {
    label = true, name = true, title = true, note = true, text = true, short = true, objective = true, place = true,
    step = true, question = true, copy = true, copyNote = true, heading = true, explain = true, right = true,
    all = true, extra = true, single = true, windowLabel = true,
}
local SKIPPED = { items = true, versions = true, art = true, area = true, bg = true, like = true }

-- A text in a color of its own is found without its color. "@word" at the end is not shown: it tells apart what is the
-- same in English.
local function Find(from, text)
    local color, inside = text:match("^(|c%x%x%x%x%x%x%x%x)(.+)|r$")
    return from[text] or color and from[inside] and color .. from[inside] .. "|r" or (text:gsub("@%l+$", ""))
end

ns.L = setmetatable({}, { __index = function(_, text) return text and Find(texts, text) end })
-- The same for callouts, which can stay English for teams with several languages.
ns.C = setmetatable({}, { __index = function(_, text) return text and Find(calls, text) end })

local function Translate(list, isAll)
    if translated[list] then
        return -- some tables share entries
    end
    translated[list] = true
    for key, value in pairs(list) do
        if type(value) == "table" then
            if not SKIPPED[key] then
                Translate(value, key == "label")
            end
        elseif type(value) == "string" and (isAll or FIELDS[key] or type(key) == "number") then
            list[key] = ns.L[value]
        end
    end
end

-- For tables that are written before the language is known: translated as soon as it is. Returns the table.
function ns.Localize(list)
    registered[#registered + 1] = list
    return list
end

function ns.GetLanguage() return language end

-- What is chosen in the options; nil: as the game.
function ns.GetLanguageChoice() return ns.db.language or "client" end

local function GetClientLanguage() return ns.translations[GetLocale()] and GetLocale() or "enUS" end

function ns.IsReloadNeeded() return (ns.db.language or GetClientLanguage()) ~= language end

function ns.SetLanguageChoice(key) ns.db.language = key ~= "client" and key or nil end

function ns.GetLanguageChoices()
    local choices = { { key = "client", label = ns.L["As in the game"] } }
    for _, info in ipairs(ns.LANGUAGES) do
        choices[#choices + 1] = info
    end
    return choices
end

function ns.SetEnglishCalls(isEnglish)
    ns.db.hasEnglishCalls = isEnglish or nil
    calls = isEnglish and {} or texts
end

-- A text of the game by its name there, such as FACTION_STANDING_LABEL5, in the language of the addon. read: how to
-- ask the game for it.
function ns.GetGameText(key, read)
    local client = GetLocale()
    if client == language or not ns.translations[client] then
        return read(key)
    end
    return ns.translations[language].game[key] or read(key)
end

function ns.GetClassName(class)
    return ns.GetGameText("CLASS_" .. (class or ""), function() return LOCALIZED_CLASS_NAMES_MALE[class] end)
end

-- Like date, with the names of days and months in the language of the addon.
local DAYS = { [0] = "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
    "November", "December" }
function ns.FormatDate(format, stamp)
    local L = ns.L
    local day, month = DAYS[tonumber(date("%w", stamp))], MONTHS[tonumber(date("%m", stamp))]
    return date((L[format]:gsub("%%([AaBb])", {
        A = L[day], a = L[day:sub(1, 3)], B = L[month], b = L[month:sub(1, 3) .. "@month"],
    })), stamp)
end

-- For a noun within a sentence: small in English, as it is in German.
function ns.ToSentence(text) return language == "deDE" and text or text:lower() end

-- The game only knows capitals of the English alphabet.
local CAPITALS = { ["ä"] = "Ä", ["ö"] = "Ö", ["ü"] = "Ü" }
local SMALL = { ["Ä"] = "ä", ["Ö"] = "ö", ["Ü"] = "ü" }
function ns.ToUpper(text) return (text:upper():gsub("\195[\128-\191]", CAPITALS)) end
function ns.ToLower(text) return (text:lower():gsub("\195[\128-\191]", SMALL)) end

-- Called by Core.lua before anything else.
function ns.StartLanguage()
    language = ns.translations[ns.db.language] and ns.db.language or GetClientLanguage()
    texts = ns.translations[language].texts
    calls = ns.db.hasEnglishCalls and {} or texts
    for _, list in ipairs(registered) do
        Translate(list)
    end
    registered, translated = {}, {}
    ns.LocalizeItems(ns.translations[language].items)
    ns.LocalizeGuide()
end
