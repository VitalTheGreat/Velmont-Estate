-- Maps estate time to each staff member's schedule entry (design.md 5.4), once a second
-- (design.md 6.4). Reads the one clock; writes StaffState.assignments, which NPCService reads,
-- and announces each change on the Bus. It knows nothing of NPC models, so a routine keeps
-- advancing whether or not its NPC has been spawned or anyone is near.
--
-- Lights out (design.md 5.8) is part of the same routine: at night the staff close the house room
-- by room (Config.LightsOut). This decides which rooms are dark (StaffState.darkRooms) and says so
-- on the Bus; LightingService, which owns the lights, puts them out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local NPCDefinitions = require(Shared:WaitForChild("NPCDefinitions"))
local StaffState = require(Shared:WaitForChild("StaffState"))

local ScheduleService = {}

local LOG = "[ScheduleService]"

local function entryFor(definition, hours)
	for _, entry in ipairs(definition.Schedule or {}) do
		if Clock.within(hours, entry.From, entry.To) then
			return entry
		end
	end
	return definition.Default
end

local function closeTheHouse(hours)
	local settings = Config.LightsOut
	for _, room in ipairs(settings.Rooms) do
		local dark = Clock.within(hours, room.OutAt, settings.MorningHour)
		if (StaffState.darkRooms[room.Room] or false) ~= dark then
			StaffState.darkRooms[room.Room] = dark or nil
			print(
				LOG,
				string.format(
					"%02d:%02d %s %s",
					math.floor(hours),
					math.floor(hours % 1 * 60),
					room.Room,
					dark and "-- lights out" or "-- lit"
				)
			)
			Bus.publish(Bus.Topics.RoomLightsChanged, room.Room, not dark)
		end
	end
end

local function evaluate(hours)
	for _, definition in ipairs(NPCDefinitions.Staff) do
		local entry = entryFor(definition, hours)
		if StaffState.assignments[definition.Id] ~= entry then
			StaffState.assignments[definition.Id] = entry
			print(
				LOG,
				string.format(
					"%02d:%02d %s -> %s at %s",
					math.floor(hours),
					math.floor(hours % 1 * 60),
					definition.Title,
					entry.Task,
					entry.Place or "-"
				)
			)
			Bus.publish(Bus.Topics.StaffAssignmentChanged, definition.Id, entry)
		end
	end
end

function ScheduleService.start()
	task.spawn(function()
		local waiting = false
		while true do
			local hours = Clock.hours()
			if hours then
				evaluate(hours)
				closeTheHouse(hours)
			elseif not waiting then
				waiting = true
				print(LOG, "waiting for TimeService to publish the estate clock")
			end
			task.wait(Config.NPC.ScheduleSeconds)
		end
	end)
	print(LOG, string.format("started -- %d staff schedules", #NPCDefinitions.Staff))
end

return ScheduleService
