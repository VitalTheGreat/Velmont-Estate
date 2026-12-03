-- Garage pads and car selection (design.md 5.5). Claims the VehiclePad tag: a part where one car
-- is kept, named by its VehicleId attribute; the car faces the way the pad's front face does.
--
-- Every car is brought out onto its pad when the server starts (or when its pad or template
-- appears). While a car is away from its pad and nobody is driving it, the pad offers to have it
-- brought round -- the car is returned to the pad. A pad's optional DoorId attribute names the
-- garage door to open when that happens. GarageService only asks: VehicleService does the
-- spawning, over the Bus.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))
local VehicleDefinitions = require(Shared:WaitForChild("VehicleDefinitions"))
local VehicleState = require(Shared:WaitForChild("VehicleState"))

local GarageService = {}

local LOG = "[GarageService]"
local ACTION_ID = "GaragePad"
local settings = Config.Garage
local pads = {} -- [pad] = { id, prompt }

local function parkingSpot(pad)
	return pad.CFrame + pad.CFrame.UpVector * (pad.Size.Y * 0.5)
end

local function isParked(pad, id)
	local car = VehicleState.live[id]
	local body = car and car.PrimaryPart
	return body ~= nil and (body.Position - pad.Position).Magnitude <= settings.ParkedRadius
end

local function bringRound(pad, id, player)
	local doorId = pad:GetAttribute(Attributes.DoorId)
	if type(doorId) == "string" then
		Bus.publish(Bus.Topics.DoorCommand, doorId, true, "Garage")
	end
	Bus.publish(Bus.Topics.VehicleRequested, id, parkingSpot(pad), player)
end

local function claim(pad)
	if pads[pad] then
		return
	end
	local id = pad:GetAttribute(Attributes.VehicleId)
	local definition = VehicleDefinitions.byId[id]
	if not pad:IsA("BasePart") or not definition then
		warn(LOG, pad:GetFullName() .. " is tagged " .. Tags.VehiclePad .. " but is not a part with a known VehicleId")
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GaragePrompt"
	prompt.ObjectText = definition.Name
	prompt.ActionText = settings.ActionText
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.HoldDuration = settings.PromptHoldSeconds
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt:SetAttribute(Attributes.ActionId, ACTION_ID)
	prompt:SetAttribute(Attributes.RequiredRank, definition.RequiredRank)
	prompt.Parent = pad
	pads[pad] = { id = id, prompt = prompt }
	bringRound(pad, id, nil)
end

local function release(pad)
	local state = pads[pad]
	if state then
		pads[pad] = nil
		state.prompt:Destroy()
	end
end

local function onInteraction(player, prompt, actionId)
	if actionId ~= ACTION_ID then
		return
	end
	for pad, state in pairs(pads) do
		if state.prompt == prompt then
			if VehicleState.drivers[state.id] then
				print(
					LOG,
					string.format("%s asked for %s, but it is out", player.Name, VehicleDefinitions.byId[state.id].Name)
				)
			elseif not isParked(pad, state.id) then
				bringRound(pad, state.id, player)
			end
			return
		end
	end
end

function GarageService.start()
	Bus.subscribe(Bus.Topics.InteractionValidated, onInteraction)
	CollectionService:GetInstanceAddedSignal(Tags.VehiclePad):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.VehiclePad):Connect(release)
	local existing = CollectionService:GetTagged(Tags.VehiclePad)
	for _, pad in ipairs(existing) do
		claim(pad)
	end
	if #existing == 0 then
		print(LOG, "waiting for parts tagged " .. Tags.VehiclePad)
	end
	task.spawn(function()
		while true do
			task.wait(settings.RefreshSeconds)
			for pad, state in pairs(pads) do
				-- Offered only when the car is away from its pad and nobody is at its wheel.
				state.prompt.Enabled = not isParked(pad, state.id) and VehicleState.drivers[state.id] == nil
			end
		end
	end)
end

return GarageService
