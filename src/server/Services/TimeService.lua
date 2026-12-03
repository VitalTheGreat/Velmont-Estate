-- The single authoritative estate clock (design.md 5.3, 6.3).
--
-- Publishes an anchor, not a ticking value: estate hours at a server instant, plus the rate, as
-- ReplicatedStorage attributes. Everything else reads the time through Clock, on either side,
-- with no per-frame network traffic. Nothing else may write these attributes or keep a clock.
--
-- It also publishes the real calendar day (UTC). Estate hours restart with every server, so
-- anything on a cycle longer than a visit -- the season -- counts calendar days instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))

local TimeService = {}

local LOG = "[TimeService]"
local SECONDS_PER_MINUTE = 60
local SECONDS_PER_DAY = 86400

local function calendarDay()
	return math.floor(os.time() / SECONDS_PER_DAY)
end

local function publish(totalHours, rate)
	-- Readers treat any missing attribute as "not started", so set hours last.
	ReplicatedStorage:SetAttribute(Attributes.TimeAnchorServerTime, Workspace:GetServerTimeNow())
	ReplicatedStorage:SetAttribute(Attributes.TimeRate, rate)
	ReplicatedStorage:SetAttribute(Attributes.TimeAnchorHours, totalHours)
end

function TimeService.start()
	local rate = Clock.HoursPerDay / (Config.Time.RealMinutesPerEstateDay * SECONDS_PER_MINUTE)
	local day = calendarDay()
	ReplicatedStorage:SetAttribute(Attributes.CalendarDay, day)
	publish(Config.Time.StartHour, rate)
	print(
		LOG,
		string.format(
			"started -- estate clock at %05.2f, one estate day every %d real minutes",
			Config.Time.StartHour,
			Config.Time.RealMinutesPerEstateDay
		)
	)

	-- Hourly line in the server output, so the clock is visibly alive.
	task.spawn(function()
		local lastHour = math.floor(Clock.hours() or 0)
		while true do
			task.wait(Config.Time.HourLogCheckSeconds)
			local today = calendarDay()
			if today ~= day then
				day = today
				ReplicatedStorage:SetAttribute(Attributes.CalendarDay, day)
			end
			local hour = math.floor(Clock.hours() or 0)
			if hour ~= lastHour then
				lastHour = hour
				print(LOG, string.format("%02d:00 on the estate", hour))
			end
		end
	end)
end

return TimeService
