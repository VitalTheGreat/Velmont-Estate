-- Claims the EstateDoor tag. Each tagged door -- a Model or a single BasePart -- swings about its
-- own pivot, so set the pivot on the hinge in Studio. No part is found by name: the prompt sits on
-- the door's PrimaryPart, or its first BasePart, or the door itself.
--
-- Door attributes (all optional): RequiredRank, Locked, OpenAngleDegrees, DisplayName, DoorId.
-- Opening is a request like any other: the prompt is validated by InteractionService and arrives
-- here over the Bus. Staff ask by DoorId over the Bus too (DoorCommand); they carry keys, so a
-- locked door still opens for them.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local DoorService = {}

local LOG = "[DoorService]"
local ACTION_ID = "EstateDoor"
local settings = Config.Doors
local doors = {} -- [door] = state
local byPrompt = {} -- [prompt] = door

local function promptHost(door)
	if door:IsA("BasePart") then
		return door
	end
	return door.PrimaryPart or door:FindFirstChildWhichIsA("BasePart", true)
end

local function openAngle(door)
	local degrees = door:GetAttribute(Attributes.DoorOpenAngle)
	if type(degrees) == "number" then
		return math.rad(degrees)
	end
	return settings.OpenAngle
end

local function refreshPrompt(state)
	local door = state.door
	local prompt = state.prompt
	local locked = door:GetAttribute(Attributes.DoorLocked) == true
	local rank = door:GetAttribute(Attributes.RequiredRank)
	prompt:SetAttribute(Attributes.RequiredRank, type(rank) == "string" and rank or settings.DefaultRequiredRank)
	local name = door:GetAttribute(Attributes.DisplayName)
	prompt.ObjectText = type(name) == "string" and name or settings.ObjectText
	if locked then
		prompt.ActionText = settings.LockedText
	elseif state.open then
		prompt.ActionText = settings.CloseText
	else
		prompt.ActionText = settings.OpenText
	end
end

local function swing(state, open, player)
	state.open = open
	state.door:SetAttribute(Attributes.DoorOpen, open)
	refreshPrompt(state)
	local target = open and state.closed * CFrame.Angles(0, openAngle(state.door), 0) or state.closed
	local driver = Instance.new("CFrameValue")
	driver.Value = state.door:GetPivot()
	driver.Changed:Connect(function(value)
		state.door:PivotTo(value)
	end)
	if state.tween then
		state.tween:Cancel()
	end
	local tween = TweenService:Create(
		driver,
		TweenInfo.new(settings.SwingSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ Value = target }
	)
	state.tween = tween
	tween.Completed:Connect(function()
		driver:Destroy()
		if state.tween == tween then
			state.tween = nil
			Bus.publish(Bus.Topics.DoorChanged, state.door, open, player)
		end
	end)
	tween:Play()
end

local function claim(door)
	if doors[door] or not (door:IsA("Model") or door:IsA("BasePart")) then
		return
	end
	local host = promptHost(door)
	if not host then
		warn(LOG, door:GetFullName() .. " is tagged but has no BasePart to hold a prompt")
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.HoldDuration = settings.PromptHoldSeconds
	prompt.RequiresLineOfSight = false -- the door itself is in the way of its own centre
	prompt:SetAttribute(Attributes.ActionId, ACTION_ID)
	prompt.Parent = host

	local state = { door = door, prompt = prompt, closed = door:GetPivot(), open = false }
	doors[door] = state
	byPrompt[prompt] = door
	refreshPrompt(state)
	state.attributeConnection = door.AttributeChanged:Connect(function()
		refreshPrompt(state)
	end)
end

local function release(door)
	local state = doors[door]
	if not state then
		return
	end
	doors[door] = nil
	byPrompt[state.prompt] = nil
	state.attributeConnection:Disconnect()
	state.prompt:Destroy()
end

local function onInteraction(player, prompt, actionId)
	if actionId ~= ACTION_ID then
		return
	end
	local door = byPrompt[prompt]
	local state = door and doors[door]
	if not state or door:GetAttribute(Attributes.DoorLocked) == true then
		return
	end
	swing(state, not state.open, player)
end

local function onCommand(doorId, open, staffId)
	local matched = false
	for door, state in pairs(doors) do
		if door:GetAttribute(Attributes.DoorId) == doorId then
			matched = true
			if state.open ~= open then
				swing(state, open, nil)
			end
		end
	end
	if not matched then
		print(LOG, string.format("%s asked for door %s, but no EstateDoor has DoorId=%s", staffId, doorId, doorId))
	end
end

function DoorService.start()
	Bus.subscribe(Bus.Topics.InteractionValidated, onInteraction)
	Bus.subscribe(Bus.Topics.DoorCommand, onCommand)
	CollectionService:GetInstanceAddedSignal(Tags.Door):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Door):Connect(release)
	local existing = CollectionService:GetTagged(Tags.Door)
	for _, door in ipairs(existing) do
		claim(door)
	end
	if #existing == 0 then
		print(LOG, "waiting for instances tagged " .. Tags.Door)
	else
		print(LOG, string.format("started -- %d door(s)", #existing))
	end
end

return DoorService
