-- Small messages at the top of the screen, since the chat is easily missed: a goal is reached, an item can be bought, a
-- quest turned in, honor or marks are near their cap. Goals.lua and Warning.lua decide when there is something to tell.
-- Each closes by itself; they wait during a fight and until the end of a battleground.
local _, ns = ...
local L = ns.L

local WIDTH, HEIGHT, GAP = 320, 48, 6
local CHOICES_HEIGHT = 24 -- added below: "Remind me", with the buttons
local TOP = 12 -- to the edge of the screen
local SUMMARY_GAP = 24 -- at least, between the lowest message and the book of the summary
local TEXT_LEFT = 50
local BAR_MARGIN = 8 -- the line of the time, within the round corners
local FADE_SECONDS = 0.4
local SECONDS, CHOICE_SECONDS = 10, 20 -- without and with the buttons
local MAX_SHOWN = 4 -- the others follow

local settings -- ns.db.warnings: { goals, goalPosition, size } and what Warning.lua keeps there
local anchor -- carries the position, the messages hang on it
local toasts = {}
local queue = {} -- see ns.ShowMessage, the first ones are shown

-- Reminders ------------------------------------------------------------------------------------

-- What the player chose for a message is kept in a table by its id: a time (not before then), "login" or "never".
-- nil: never told so far.
local REMIND_SECONDS = 30 * 60
local CHOICES = {
    { key = "later", label = "In 30 min" },
    { key = "login", label = "Next login" },
    { key = "never", label = "Never" },
}
ns.Localize(CHOICES)

function ns.SetReminder(reminders, id, choice)
    reminders[id] = choice == "later" and time() + REMIND_SECONDS or choice
end

function ns.IsReminderDue(reminders, id)
    local reminder = reminders[id]
    return reminder == nil or type(reminder) == "number" and time() >= reminder
end

-- After a login or /reload everything is told again, except for "never".
function ns.RenewReminders(reminders)
    for id, reminder in pairs(reminders) do
        if reminder ~= "never" then
            reminders[id] = 0
        end
    end
end

-- The messages ---------------------------------------------------------------------------------

local CreateToast

local function GetHeight(message) return HEIGHT + (message.onRemind and CHOICES_HEIGHT or 0) end

-- How many messages have room above the summary, at least one.
local function LimitToSummary(count)
    local summary, above = ns.GetSummaryFrame()
    if count < 2 or not summary:IsShown() then
        return count
    end
    local scale, otherScale = anchor:GetEffectiveScale(), summary:GetEffectiveScale()
    local left, top = anchor:GetLeft(), anchor:GetTop()
    local otherLeft, otherTop = summary:GetLeft(), summary:GetTop()
    if not (left and otherLeft) then
        return count -- not placed yet
    end
    otherLeft, otherTop = otherLeft * otherScale, (otherTop + above) * otherScale
    if left * scale >= otherLeft + summary:GetWidth() * otherScale or (left + WIDTH) * scale <= otherLeft
        or top * scale <= otherTop then
        return count
    end
    local bottom = top - GetHeight(queue[1])
    for index = 2, count do
        bottom = bottom - GAP - GetHeight(queue[index])
        if (bottom - SUMMARY_GAP) * scale < otherTop then
            return index - 1
        end
    end
    return count
end

-- How high the summary may reach, in pixels of the screen, so that one message has room above it. nil: anywhere, as the
-- messages are switched off or the player has moved them.
function ns.GetSummaryLimit()
    if not anchor or settings.goalPosition or not (settings.goals or settings.isShown) then
        return nil
    end
    local height = TOP / settings.size + HEIGHT + CHOICES_HEIGHT + SUMMARY_GAP
    return UIParent:GetHeight() * UIParent:GetEffectiveScale() - height * anchor:GetEffectiveScale()
end

-- Also called when a battleground begins or ends, and by the summary.
function ns.UpdateMessages()
    if not anchor then
        return
    end
    local isWaiting = InCombatLockdown() or ns.char ~= nil and ns.char.pending ~= nil
    local count = isWaiting and 0 or math.min(#queue, MAX_SHOWN)
    anchor:SetShown(count > 0)
    count = LimitToSummary(count)
    local y = 0
    for index = 1, math.max(count, #toasts) do
        toasts[index] = toasts[index] or CreateToast(index)
        local message = index <= count and queue[index] or nil
        toasts[index](message, y)
        if message and message.chat then
            ns.Print(message.chat)
            message.chat = nil
        end
        y = y + (message and GetHeight(message) + GAP or 0)
    end
end

-- choice: of CHOICES, nil if the message only disappears.
local function Remove(message, choice)
    for index, other in ipairs(queue) do
        if other == message then
            table.remove(queue, index)
            break
        end
    end
    if choice and message.onRemind then
        message.onRemind(choice)
    end
    ns.UpdateMessages()
end

-- Returns a function that shows a message at y, or hides the frame.
function CreateToast(index)
    local toast = CreateFrame("Button", nil, anchor)
    ns.AddWindowBackground(toast)
    ns.AddHover(toast, 8)
    local ShowPicture = ns.ui.CreatePicture(toast, 8, HEIGHT / 2, 32)
    local function CreateText(font, y)
        local text = ns.ui.CreateText(toast, font, "LEFT", TEXT_LEFT, y)
        text:SetWidth(WIDTH - TEXT_LEFT - 8)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false) -- a long name ends with "..."
        return text
    end
    local title, note = CreateText("GameFontHighlight", 16), CreateText("GameFontHighlightSmall", 33)
    local line = toast:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", BAR_MARGIN, 2)
    line:SetHeight(1)
    ns.SetTone(line, "selected", 1, true)
    local message

    local choices = CreateFrame("Frame", nil, toast)
    choices:SetSize(WIDTH, CHOICES_HEIGHT)
    choices:SetPoint("TOPLEFT", 0, -HEIGHT + 4)
    ns.ui.regions["messages.toast" .. index], ns.ui.regions["messages.choices" .. index] = toast, choices
    local label = ns.ui.CreateText(choices, "GameFontHighlightSmall", "LEFT", TEXT_LEFT, CHOICES_HEIGHT / 2)
    ns.Paint(function() label:SetText(ns.COLORS.muted:format(L["Remind me"])) end)
    local x = TEXT_LEFT + label:GetStringWidth() + 8
    for _, choice in ipairs(CHOICES) do
        local button = ns.ui.CreateTextButton(choices, x, CHOICES_HEIGHT / 2, choice.label,
            function() Remove(message, choice.key) end)
        button:SetSize(button:GetWidth() - 8, 18)
        x = x + button:GetWidth() + 6
    end

    toast:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    toast:SetScript("OnClick", function(_, button)
        local clicked = message
        Remove(clicked, "later")
        if button ~= "RightButton" then
            clicked.onClick()
        end
    end)
    toast:RegisterForDrag("LeftButton")
    toast:SetScript("OnDragStart", function() anchor:GetScript("OnDragStart")(anchor) end)
    toast:SetScript("OnDragStop", function() anchor:GetScript("OnDragStop")(anchor) end)
    toast:SetScript("OnUpdate", function(_, elapsed)
        if toast:IsMouseOver() or ns.IsWindowHelpOpen() then
            message.remaining = math.max(message.remaining, FADE_SECONDS)
        else
            message.remaining = message.remaining - elapsed
        end
        if message.remaining <= 0 then
            Remove(message, "later")
            return
        end
        toast:SetAlpha(math.min(1, message.remaining / FADE_SECONDS))
        line:SetWidth(math.max(1, (WIDTH - 2 * BAR_MARGIN) * message.remaining / message.seconds))
    end)
    return function(new, y)
        message = new
        toast:SetShown(new ~= nil)
        if not new then
            return
        end
        toast:SetPoint("TOPLEFT", 0, -y)
        toast:SetSize(WIDTH, GetHeight(new))
        toast:SetAlpha(1)
        ShowPicture(new.picture)
        title:SetText(new.title)
        note:SetText(new.note)
        choices:SetShown(new.onRemind ~= nil)
    end
end

-- message: { key, title, note, picture, onClick, onRemind, chat }. picture: see ui.CreatePicture. chat: told there once
-- the message is shown. onRemind(choice): shows the buttons, choice is the key of one of CHOICES; "later" without a
-- choice of the player. A message with the same key that is still there only changes.
function ns.ShowMessage(message)
    message.seconds = message.onRemind and CHOICE_SECONDS or SECONDS
    message.remaining = message.seconds
    for index, other in ipairs(queue) do
        if message.key and other.key == message.key then
            message.remaining = other.remaining
            queue[index] = message
            ns.UpdateMessages()
            return
        end
    end
    queue[#queue + 1] = message
    ns.UpdateMessages()
end

-- What the message says is no longer true.
function ns.DropMessage(key)
    for _, message in ipairs(queue) do
        if message.key == key then
            Remove(message)
            return
        end
    end
end

-- Goals ----------------------------------------------------------------------------------------

-- entry: of ns.GetGoals().
function ns.ShowGoalReached(entry, isExample)
    ns.ShowMessage({ title = ns.ui.GREEN:format(L["Goal reached"]) .. "   " .. entry.name,
        note = ns.COLORS.muted:format(entry.note or ""), picture = entry,
        chat = not isExample and L["goal reached: "] .. entry.name or nil,
        onClick = function() ns.OpenGoals(nil, true) end })
end

-- item: what can be bought for the goal goalKey. key and onRemind: see ns.ShowMessage.
function ns.ShowGoalReady(item, goalKey, key, onRemind)
    local vendor = ns.GetVendor(item)
    ns.ShowMessage({ key = key, onRemind = onRemind,
        title = ns.ui.COINS .. " " .. ns.ui.GREEN:format(L["Ready to buy"]) .. "   " .. ns.FormatItemName(item),
        note = ns.COLORS.muted:format(vendor.name .. ", " .. vendor.place),
        picture = { icon = C_Item.GetItemIconByID(item.id), border = ns.ITEM_QUALITIES[item.quality].border },
        onClick = function() ns.OpenGoals(goalKey) end })
end

-- entry: of ns.GetGoals(). ready: its quest that can be turned in, { name, giver }.
function ns.ShowQuestReady(entry, ready, key, onRemind)
    ns.ShowMessage({ key = key, onRemind = onRemind, picture = entry,
        title = ns.ui.GREEN:format(L["Ready to turn in"]) .. "   " .. ready.name,
        note = ns.COLORS.muted:format(ready.giver.name .. ", " .. ready.giver.place),
        onClick = function() ns.OpenGoals(entry.key) end })
end

-- isOnlyReady: without "Goal reached".
function ns.ShowGoalMessageExample(isOnlyReady)
    if not isOnlyReady then
        ns.ShowGoalReached({ name = ns.GetRankName(2), note = L["Rank"], letter = "R2" }, true)
    end
    for _, item in ipairs(ns.GetGearItems(nil, "weapons")) do
        if item.id == 19321 then -- The Immovable Object
            ns.ShowGoalReady(item, nil, "example", function() end)
        end
    end
end

-- The usual place, unless the player has dragged the messages somewhere else.
local function PlaceAtTop()
    if not settings.goalPosition then
        anchor:ClearAllPoints()
        anchor:SetPoint("TOP", 0, -TOP / settings.size)
    end
end

function ns.SetMessageSize(size)
    settings.size = size
    if settings.goalPosition then
        ns.ScaleWindow(anchor, settings, "goalPosition", size)
    else
        anchor:SetScale(size)
        PlaceAtTop()
    end
    ns.UpdateMessages() -- the room above the summary has changed
end

-- Called by Core.lua once the saved data is available.
function ns.StartMessages()
    settings = ns.db.warnings
    if settings.goals == nil then
        settings.goals = true
    end
    settings.remindsGoals = nil -- until 0.6.0: "Ready to buy" after every battleground
    anchor = CreateFrame("Frame", "ForeverPvPCompanionMessages", UIParent)
    anchor:Hide()
    anchor:SetSize(WIDTH, HEIGHT)
    anchor:SetFrameStrata("DIALOG")
    settings.size = settings.size or 1
    anchor:SetScale(settings.size)
    ns.MakeMovable(anchor, settings, "goalPosition", 0, 0)
    PlaceAtTop()
    anchor:RegisterEvent("PLAYER_REGEN_ENABLED")
    anchor:RegisterEvent("PLAYER_REGEN_DISABLED")
    anchor:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            ns.UpdateMessages()
        elseif anchor:IsShown() then
            anchor:Hide() -- the rest of their time comes after the fight
        end
    end)
end
