-- The weather (design.md 5.3): a state machine run on the one clock. Each state lasts a random
-- span of estate hours (Config.Weather), then eases into one of its Next states over
-- TransitionHours. The lighting is never touched here: the blend is written as scale and offset
-- attributes on Lighting, which AtmosphereService applies on top of the time of day. The state
-- being moved toward is published on ReplicatedStorage for clients (rain, ambience, the watch)
-- and on the Bus for services.
--
-- Night is not a weather state: it is the time of day, and AtmosphereService already has it.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))

local WeatherService = {}

local LOG = "[WeatherService]"
local settings = Config.Weather
local random = Random.new()

-- Every field any state scales or offsets, so a field a state leaves alone is written back to
-- neutral rather than keeping the last state's value.
local scaleFields, offsetFields = {}, {}

local current -- name of the state in force (or being moved toward)
local endsAt -- estate total hours at which it gives way
local fromValues, toValues -- { scale = {field = n}, offset = {field = n} }
local changeStartedAt -- estate total hours the current change began
local written = {} -- [attribute name] = last value written

local function valuesOf(name)
	local state = settings.States[name]
	local values = { scale = {}, offset = {} }
	for field in pairs(scaleFields) do
		values.scale[field] = (state.Scale and state.Scale[field]) or 1
	end
	for field in pairs(offsetFields) do
		values.offset[field] = (state.Add and state.Add[field]) or 0
	end
	return values
end

local function write(attribute, value)
	-- Rounded so a slow blend does not replicate a new value every step for nothing.
	value = math.floor(value * 1000 + 0.5) / 1000
	if written[attribute] ~= value then
		written[attribute] = value
		Lighting:SetAttribute(attribute, value)
	end
end

local function applyBlend(t)
	for field in pairs(scaleFields) do
		local a, b = fromValues.scale[field], toValues.scale[field]
		write(Attributes.WeatherScalePrefix .. field, a + (b - a) * t)
	end
	for field in pairs(offsetFields) do
		local a, b = fromValues.offset[field], toValues.offset[field]
		write(Attributes.WeatherOffsetPrefix .. field, a + (b - a) * t)
	end
end

local function allowedAt(name, hour)
	local during = settings.States[name].During
	if not during then
		return true
	end
	for _, window in ipairs(during) do
		if Clock.within(hour, window[1], window[2]) then
			return true
		end
	end
	return false
end

local function span(name)
	local hours = settings.States[name].Hours
	return random:NextNumber(hours[1], hours[2])
end

local function chooseNext(hour)
	local choices, total = {}, 0
	for _, name in ipairs(settings.States[current].Next) do
		if settings.States[name] and allowedAt(name, hour) then
			table.insert(choices, name)
			total = total + settings.States[name].Weight
		end
	end
	if #choices == 0 then
		return settings.Start
	end
	local roll = random:NextNumber(0, total)
	for _, name in ipairs(choices) do
		roll = roll - settings.States[name].Weight
		if roll <= 0 then
			return name
		end
	end
	return choices[#choices]
end

local function formatHour(hour)
	local whole = math.floor(hour)
	return string.format("%02d:%02d", whole, math.floor((hour - whole) * 60))
end

-- Starts moving to `name` from wherever the blend is now, so a change mid-change is smooth.
local function changeTo(name, now)
	local previous = current
	local t = changeStartedAt and math.clamp((now - changeStartedAt) / settings.TransitionHours, 0, 1) or 1
	local blended = { scale = {}, offset = {} }
	for field in pairs(scaleFields) do
		local a, b = fromValues.scale[field], toValues.scale[field]
		blended.scale[field] = a + (b - a) * t
	end
	for field in pairs(offsetFields) do
		local a, b = fromValues.offset[field], toValues.offset[field]
		blended.offset[field] = a + (b - a) * t
	end
	fromValues = blended
	toValues = valuesOf(name)
	current = name
	changeStartedAt = now
	endsAt = now + settings.TransitionHours + span(name)
	ReplicatedStorage:SetAttribute(Attributes.Weather, name)
	ReplicatedStorage:SetAttribute(Attributes.WeatherSince, now)
	if previous ~= name then
		print(
			LOG,
			string.format(
				"%s %s -> %s, settling over %.2f estate hours, for %.1f",
				formatHour(now % Clock.HoursPerDay),
				previous,
				name,
				settings.TransitionHours,
				endsAt - now - settings.TransitionHours
			)
		)
		Bus.publish(Bus.Topics.WeatherChanged, name, previous)
	end
end

local function step()
	local now = Clock.totalHours()
	if not now then
		return
	end
	-- The owner may set the clock back; a span measured from the future would never end.
	if now < changeStartedAt then
		changeStartedAt = now
		endsAt = now + span(current)
	end
	applyBlend(math.clamp((now - changeStartedAt) / settings.TransitionHours, 0, 1))
	local hour = now % Clock.HoursPerDay
	if now >= endsAt or not allowedAt(current, hour) then
		changeTo(chooseNext(hour), now)
	end
end

function WeatherService.start()
	for name, state in pairs(settings.States) do
		for field in pairs(state.Scale or {}) do
			scaleFields[field] = true
		end
		for field in pairs(state.Add or {}) do
			offsetFields[field] = true
		end
		for _, nextName in ipairs(state.Next) do
			if not settings.States[nextName] then
				warn(LOG, string.format("%s names an unknown next state %s -- it is skipped", name, nextName))
			end
		end
	end
	task.spawn(function()
		local now = Clock.totalHours()
		if not now then
			print(LOG, "waiting for TimeService to publish the estate clock")
			repeat
				task.wait(settings.StepSeconds)
				now = Clock.totalHours()
			until now
		end
		current = settings.Start
		fromValues = valuesOf(current)
		toValues = fromValues
		changeStartedAt = now - settings.TransitionHours
		endsAt = now + span(current)
		ReplicatedStorage:SetAttribute(Attributes.Weather, current)
		ReplicatedStorage:SetAttribute(Attributes.WeatherSince, changeStartedAt)
		applyBlend(1)
		print(LOG, string.format("started -- %s for %.1f estate hours", current, endsAt - now))
		while true do
			task.wait(settings.StepSeconds)
			step()
		end
	end)
end

return WeatherService
