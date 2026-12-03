-- Reads the one estate clock (design.md 6.3). TimeService publishes an anchor -- estate hours at a
-- server instant, plus a rate -- and everything else computes the time from it, so the clock
-- costs no network traffic while it runs and every reader agrees.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Attributes = require(script.Parent:WaitForChild("Attributes"))

local Clock = {}

local HOURS_PER_DAY = 24

-- Total estate hours since the anchor's day zero (keeps counting past midnight), or nil before
-- TimeService has started.
function Clock.totalHours()
	local anchorHours = ReplicatedStorage:GetAttribute(Attributes.TimeAnchorHours)
	local anchorTime = ReplicatedStorage:GetAttribute(Attributes.TimeAnchorServerTime)
	local rate = ReplicatedStorage:GetAttribute(Attributes.TimeRate)
	if anchorHours == nil or anchorTime == nil or rate == nil then
		return nil
	end
	return anchorHours + (Workspace:GetServerTimeNow() - anchorTime) * rate
end

-- Hour of the day in [0, 24), or nil before TimeService has started.
function Clock.hours()
	local total = Clock.totalHours()
	return total and total % HOURS_PER_DAY or nil
end

-- Whole estate days elapsed, or nil.
function Clock.day()
	local total = Clock.totalHours()
	return total and math.floor(total / HOURS_PER_DAY) or nil
end

-- Estate hours per real second, or nil.
function Clock.rate()
	return ReplicatedStorage:GetAttribute(Attributes.TimeRate)
end

-- Converts a span of estate hours to real seconds at the current rate.
function Clock.realSeconds(estateHours)
	local rate = Clock.rate()
	if not rate or rate <= 0 then
		return nil
	end
	return estateHours / rate
end

-- Whole real days since 1970 (UTC), as TimeService last published it, or nil before it has
-- started. For cycles longer than a visit; estate hours restart with each server.
function Clock.calendarDay()
	return ReplicatedStorage:GetAttribute(Attributes.CalendarDay)
end

-- True when `hour` lies in [startHour, endHour), wrapping past midnight.
function Clock.within(hour, startHour, endHour)
	if startHour <= endHour then
		return hour >= startHour and hour < endHour
	end
	return hour >= startHour or hour < endHour
end

Clock.HoursPerDay = HOURS_PER_DAY

return Clock
