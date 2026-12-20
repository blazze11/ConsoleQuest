local _, addon = ...

-- Group only the quests whose default hide can be lifted by an event.
local byHoliday, active = {}, {}
for id, rule in pairs(addon.foreverQuestInfo) do
    if rule.eventID then
        local group = byHoliday[rule.eventID] or {}
        byHoliday[rule.eventID] = group
        group[id] = rule
    end
end

function addon.IsQuestEventActive(id)
    return active[id] == true
end

-- The generic Faire uses Forever's odd-month Elwynn / even-month Mulgore
-- rotation. Prefer an explicit location if the calendar supplies one.
local aliases = {[374] = 264, [375] = 264, [423] = 335}
local function IncludeQuest(id, rule, eventID, month, day)
    if id == 7905 or id == 7926 then
        local elwynn = eventID == 374 or (eventID == 264 and month % 2 == 1)
        return (id == 7905) == elwynn
    end
    -- Some Winter Veil quests open only on Christmas or New Year's Eve.
    local first, last = rule.fromDay, rule.throughDay
    if not first then return true end
    if first <= last then return first <= day and day <= last end
    return first <= day or day <= last
end

local function DateKey(date)
    return date.year * 10000 + date.month * 100 + date.monthDay
end

local function Minute(date)
    return date.hour * 60 + date.minute
end

local function ReadClock()
    local now = C_DateAndTime.GetCurrentCalendarTime()
    return now, DateKey(now), Minute(now)
end

-- Vendor visibility follows the holiday itself, without individual quest
-- date restrictions. An unreadable calendar is distinct from an empty day.
local vendorHolidays = {[141] = true, [201] = true, [324] = true}
local visible = {}
function addon.IsVendorHolidayActive(eventID)
    return visible[eventID]
end

local function SetVendorHolidays(current)
    for id in pairs(vendorHolidays) do
        if visible[id] ~= current[id] then
            visible = current
            if addon.RefreshVendorLocations then addon.RefreshVendorLocations() end
            return
        end
    end
end

-- Read today's windows without changing the displayed month or any filters.
-- Questie already requests the calendar at login. Its data may arrive later.
local function ReadWindows(now)
    local calendar = C_Calendar
    if not (calendar and calendar.GetNumDayEvents and calendar.GetDayEvent) then return end
    local offset = 0
    if calendar.GetMonthInfo then
        local selected = calendar.GetMonthInfo(0)
        if not selected then return end
        offset = (now.year - selected.year) * 12 + now.month - selected.month
    end
    local count = calendar.GetNumDayEvents(offset, now.monthDay)
    if type(count) ~= "number" or count < 0 or count % 1 ~= 0 or (count == 0 and offset ~= 0) then return end
    local windows = {}
    for i = 1, count do
        local event = calendar.GetDayEvent(offset, now.monthDay, i)
        if not event or (issecretvalue and (issecretvalue(event) or issecretvalue(event.calendarType))) then return end
        if not event.calendarType or event.calendarType == "HOLIDAY" then
            local id = event.eventID
            if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
            local group = byHoliday[aliases[id] or id]
            local start, finish = event.startTime, event.endTime
            if group or vendorHolidays[id] then
                if not (start and finish) then return end
                windows[#windows + 1] = {
                    id = id, group = group or {},
                    startDay = DateKey(start), first = Minute(start),
                    endDay = DateKey(finish), last = Minute(finish),
                }
            end
        end
    end
    return windows, calendar.GetMonthInfo ~= nil
end

local function Changed(first, second)
    for id in pairs(first) do
        if not second[id] then return true end
    end
end

local windows, alarm, readDay = {}
local function OnBoundary()
    alarm = nil
    addon.RefreshQuestCalendar()
    -- An unreadable clock leaves no next boundary. Retry once, then wait for events.
    if not alarm and C_Timer and C_Timer.NewTimer then
        alarm = C_Timer.NewTimer(2, addon.RefreshQuestCalendar)
    end
end

function addon.RefreshQuestCalendar()
    local vendors = {}
    local ok, now, today, minute = pcall(ReadClock)
    if not ok then return SetVendorHolidays(vendors) end
    -- Keep confirmed dates across incomplete reads, including at midnight.
    -- A successful empty read clears them. Expired windows never grant access.
    local readable, result, knownMonth = pcall(ReadWindows, now)
    if readable and result then windows, readDay = result, knownMonth and today or nil end
    -- Only a validated day establishes absence. An unexpired window can
    -- still establish presence after midnight while today's list loads.
    if readDay == today then
        for id in pairs(vendorHolidays) do vendors[id] = false end
    end
    local nextActive, boundary = {}, 1440
    for _, window in ipairs(windows) do
        if window.startDay == today and minute < window.first then
            boundary = math.min(boundary, window.first)
        elseif window.startDay <= today and (today < window.endDay
                or today == window.endDay and minute < window.last) then
            if today == window.endDay then boundary = math.min(boundary, window.last) end
            if vendorHolidays[window.id] then vendors[window.id] = true end
            for id, rule in pairs(window.group) do
                if IncludeQuest(id, rule, window.id, now.month, today % 10000) then nextActive[id] = true end
            end
        end
    end
    SetVendorHolidays(vendors)

    -- One wake-up at the next start, end or midnight. Never poll from pan/hover.
    if alarm then alarm:Cancel() end
    if C_Timer and C_Timer.NewTimer then
        local seconds = GetServerTime and GetServerTime() % 60 or 0
        alarm = C_Timer.NewTimer((boundary - minute) * 60 - seconds + 1, OnBoundary)
    end
    if Changed(active, nextActive) or Changed(nextActive, active) then
        active = nextActive
        if addon.InvalidatePanQuestTooltip then addon.InvalidatePanQuestTooltip() end
        if addon.RefreshJournalFollowUps then addon.RefreshJournalFollowUps() end
    end
end

local events = addon.CreateFrame("Frame", "QuestCalendarEvents")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
events:SetScript("OnEvent", addon.RefreshQuestCalendar)
