-- The house lights (design.md 6.1). Claims EstateLight: a part carrying lights (PointLight,
-- SpotLight, SurfaceLight, directly or on an attachment), whose Room attribute names its light
-- group. When the staff close a room for the night (ScheduleService, through StaffState.darkRooms
-- and RoomLightsChanged) its lamps go out one after another; in the morning they come back.
-- A glowing (Neon) lamp part dims with its light, and returns to what it was.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local StaffState = require(Shared:WaitForChild("StaffState"))
local Tags = require(Shared:WaitForChild("Tags"))

local LightingService = {}

local LOG = "[LightingService]"
local settings = Config.LightsOut

local lamps = {} -- [part] = { room, lights = { [light] = enabled when lit }, material }
local switching = {} -- [room] = a counter, so a newer switch cancels a stagger still running

local function lightsOf(part)
	local found = {}
	for _, child in ipairs(part:GetDescendants()) do
		if child:IsA("Light") then
			found[child] = child.Enabled
		end
	end
	return found
end

local function set(part, lit)
	local lamp = lamps[part]
	for light, wasEnabled in pairs(lamp.lights) do
		if light.Parent then
			light.Enabled = lit and wasEnabled
		end
	end
	if lamp.material == Enum.Material.Neon then
		part.Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
	end
end

local function switch(room, lit)
	local token = (switching[room] or 0) + 1
	switching[room] = token
	local inRoom = {}
	for part, lamp in pairs(lamps) do
		if lamp.room == room then
			table.insert(inRoom, part)
		end
	end
	-- Lamp by lamp, in a fixed order across the room, as someone would go round it.
	table.sort(inRoom, function(a, b)
		return a.Position.X + a.Position.Z < b.Position.X + b.Position.Z
	end)
	task.spawn(function()
		for _, part in ipairs(inRoom) do
			if switching[room] ~= token then
				return
			end
			if lamps[part] then
				set(part, lit)
			end
			task.wait(settings.StaggerSeconds)
		end
	end)
end

local function claim(part)
	if not part:IsA("BasePart") or lamps[part] then
		return
	end
	local room = part:GetAttribute(Attributes.LightRoom)
	lamps[part] = { room = room, lights = lightsOf(part), material = part.Material }
	if room and StaffState.darkRooms[room] then
		set(part, false)
	end
end

local function release(part)
	if lamps[part] then
		set(part, true)
	end
	lamps[part] = nil
end

function LightingService.start()
	CollectionService:GetInstanceAddedSignal(Tags.Light):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Light):Connect(release)
	for _, part in ipairs(CollectionService:GetTagged(Tags.Light)) do
		claim(part)
	end
	Bus.subscribe(Bus.Topics.RoomLightsChanged, switch)
	local rooms, count = {}, 0
	for _, lamp in pairs(lamps) do
		count = count + 1
		if lamp.room then
			rooms[lamp.room] = (rooms[lamp.room] or 0) + 1
		end
	end
	if count == 0 then
		print(LOG, "waiting for parts tagged EstateLight (studio/SetupLights.lua)")
	end
	local summary = {}
	for _, room in ipairs(settings.Rooms) do
		table.insert(summary, string.format("%s %d", room.Room, rooms[room.Room] or 0))
	end
	print(LOG, string.format("started -- %d lamps: %s", count, table.concat(summary, ", ")))
end

return LightingService
