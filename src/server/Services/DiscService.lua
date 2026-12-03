-- Clays: throws them, notices them come down, breaks them when hit (design.md 5.6).
--
-- A clay is a server-made, anchored disc carrying its launch (origin, velocity, server time) as
-- attributes. Its flight is the closed form in ClayFlight, so the server never moves the part:
-- every client flies it locally from the same numbers (ClayController) and ShotgunService resolves
-- shots against the same curve. Here the curve is swept a few times a second to find where each
-- clay comes down; a hit (ClayHit, from ShotgunService) breaks it at the moment of the hit.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local ClayFlight = require(Shared:WaitForChild("ClayFlight"))
local Config = require(Shared:WaitForChild("Config"))
local RangeState = require(Shared:WaitForChild("RangeState"))
local Tags = require(Shared:WaitForChild("Tags"))

local DiscService = {}

local LOG = "[DiscService]"
local settings = Config.Clay
local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's round faces are on X; lay them flat
local random = Random.new()
local folder
local nextClayId = 0

local function retire(clayId, afterSeconds)
	task.delay(afterSeconds, function()
		local clay = RangeState.clays[clayId]
		if clay then
			RangeState.clays[clayId] = nil
			clay.part:Destroy()
		end
	end)
end

local function launch(houseName, presentationId)
	local house = RangeState.houses[houseName]
	local houseSettings = settings.Houses[houseName]
	if not house or not houseSettings then
		warn(LOG, "no " .. Tags.TrapHouse .. " with House=" .. tostring(houseName) .. " to throw from")
		return
	end
	local speed = house:GetAttribute(Attributes.LaunchSpeed)
	local elevation = house:GetAttribute(Attributes.LaunchElevation)
	speed = type(speed) == "number" and speed or houseSettings.Speed
	elevation = type(elevation) == "number" and elevation or houseSettings.Elevation

	local facing = house.CFrame.LookVector
	local origin = house.Position + facing * (house.Size.Z * 0.5 + settings.Diameter)
	local velocity = ClayFlight.launchVelocity(facing, speed, elevation, random)
	local launchTime = Workspace:GetServerTimeNow()

	nextClayId = nextClayId + 1
	local clayId = "Clay" .. nextClayId
	local part = Instance.new("Part")
	part.Name = clayId
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(settings.Thickness, settings.Diameter, settings.Diameter)
	part.CFrame = CFrame.new(origin) * FLAT
	part.Color = settings.Color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part:SetAttribute(Attributes.ClayOrigin, origin)
	part:SetAttribute(Attributes.ClayVelocity, velocity)
	part:SetAttribute(Attributes.ClayLaunchTime, launchTime)
	part.Parent = folder
	CollectionService:AddTag(part, Tags.Clay)

	RangeState.clays[clayId] = {
		part = part,
		origin = origin,
		velocity = velocity,
		launchTime = launchTime,
		checked = 0,
		state = "flying",
	}
	Bus.publish(Bus.Topics.ClayLaunched, clayId, presentationId, houseName)
end

local function onHit(clayId, player, flightTime)
	local clay = RangeState.clays[clayId]
	if not clay or clay.state ~= "flying" then
		return
	end
	clay.state = "broken"
	clay.part:SetAttribute(Attributes.ClayBrokenAt, flightTime)
	Bus.publish(Bus.Topics.ClayBroken, clayId, player)
	retire(clayId, settings.BrokenLingerSeconds + math.max(0, flightTime - clay.checked))
end

local function land(clayId, clay, flightTime, position)
	clay.state = "landed"
	clay.landTime = flightTime
	clay.part:SetAttribute(Attributes.ClayLandPosition, position)
	clay.part:SetAttribute(Attributes.ClayLandedAt, flightTime)
	Bus.publish(Bus.Topics.ClayLost, clayId)
	retire(clayId, settings.LandedLingerSeconds)
end

local function sweepParams()
	local ignore = { folder }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _, house in pairs(RangeState.houses) do
		table.insert(ignore, house)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return params
end

-- Follows each flying clay's curve from where it was last checked to now, looking for the ground.
local function sweep()
	local params
	local now = Workspace:GetServerTimeNow()
	for clayId, clay in pairs(RangeState.clays) do
		if clay.state == "flying" then
			params = params or sweepParams()
			local t = math.min(now - clay.launchTime, settings.MaxFlightSeconds)
			local from = ClayFlight.positionAt(clay.origin, clay.velocity, clay.checked)
			local to = ClayFlight.positionAt(clay.origin, clay.velocity, t)
			local step = to - from
			local hit = step.Magnitude > 1e-4 and Workspace:Raycast(from, step, params)
			if hit then
				local landed = clay.checked + (t - clay.checked) * (hit.Distance / step.Magnitude)
				land(clayId, clay, landed, hit.Position + hit.Normal * (settings.Thickness * 0.5))
			elseif t >= settings.MaxFlightSeconds then
				land(clayId, clay, t, to)
			else
				clay.checked = t
			end
		end
	end
end

function DiscService.start()
	folder = Instance.new("Folder")
	folder.Name = settings.FolderName
	folder.Parent = Workspace

	Bus.subscribe(Bus.Topics.ClayLaunchRequested, launch)
	Bus.subscribe(Bus.Topics.ClayHit, onHit)
	task.spawn(function()
		while true do
			task.wait(1 / settings.CheckHz)
			sweep()
		end
	end)
end

return DiscService
