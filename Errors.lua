-- Remembers the last Lua error of this addon, for the page "Report". Loaded first, so that errors while
-- loading are noticed, too. It only looks on: the game shows and counts errors as always.
-- The hook follows Blizzard_ScriptErrorsFrame.lua of build 1.60.1.71619
-- (https://github.com/Gethe/wow-ui-source/tree/forever): every error passes DisplayMessageInternal, shown or not.
-- An addon that collects errors itself (BugGrabber) takes them away before that.
local ADDON_NAME, ns = ...

local ERROR_TYPE = 0 -- 1 is a warning
local MAX_STACK_LINES = 6
local COLLECTOR = "!BugGrabber"

local last -- { text, stack = lines, count, stamp, version }

function ns.GetVersion() return C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") end

-- Paths without the folders in front, as everything here is about this addon.
local function Shorten(text)
    return (text:gsub("Interface[/\\]AddOns[/\\]" .. ADDON_NAME .. "[/\\]", ""))
end

local function GetStack(stack)
    local lines = {}
    for line in stack:gmatch("[^\r\n]+") do
        if line:find(ADDON_NAME, 1, true) and #lines < MAX_STACK_LINES then
            lines[#lines + 1] = Shorten(line)
        end
    end
    return lines
end

local function Remember(message, messageType, stack)
    if messageType ~= ERROR_TYPE or issecretvalue(message) or issecretvalue(stack) then
        return
    end
    message, stack = tostring(message), tostring(stack or "")
    if not message:find(ADDON_NAME, 1, true) and not stack:find(ADDON_NAME, 1, true) then
        return
    end
    local text = Shorten(message)
    if not last or last.text ~= text then
        last = { text = text, count = 0 }
    end
    last.stack, last.count, last.stamp, last.version = GetStack(stack), last.count + 1, time(), ns.GetVersion()
    if ns.db then
        ns.db.lastError = last
    end
end

if ScriptErrorsFrame and ScriptErrorsFrame.DisplayMessageInternal then
    -- An error in here must not lead to the next one.
    hooksecurefunc(ScriptErrorsFrame, "DisplayMessageInternal", function(_, ...) pcall(Remember, ...) end)
end

-- Players often reload before they report something, so the error is saved, until there is a new version.
function ns.StartErrors()
    local saved = ns.db.lastError
    if not last and saved and saved.version == ns.GetVersion() then
        last = saved
    end
    ns.db.lastError = last
end

function ns.GetLastError() return last end

-- The name of the addon that collects the errors instead, or nil.
function ns.GetErrorCollector() return C_AddOns.IsAddOnLoaded(COLLECTOR) and "BugGrabber" or nil end
