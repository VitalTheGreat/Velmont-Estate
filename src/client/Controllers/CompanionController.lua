-- The dog, drawn and called (design.md 5.8). CompanionService moves him on the server ten times a
-- second; here each client draws its own copy of him gliding after that position every frame,
-- trotting with a little bob, and posed for what he is doing: sitting (nose up about his front
-- feet), lying (settled into the floor so his legs fold out of sight) or asleep. The mesh has no
-- rig, so he is posed whole. The call key whistles him to heel (CompanionCall).

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local CompanionController = {}

local settings = Config.Companion
local CALL_ACTION = "EstateCompanionCall"

local view -- { model, copy, offsets = { [part] = CFrame }, at, sit, lie, sleep, move, phase, frontZ }

local function approach(value, target, rate, dt)
	if value < target then
		return math.min(value + rate * dt, target)
	end
	return math.max(value - rate * dt, target)
end

local function claim(model)
	if view or not model:IsA("Model") or not model.PrimaryPart then
		return
	end
	local copy = model:Clone()
	CollectionService:RemoveTag(copy, Tags.Companion)
	local pivot = copy:GetPivot()
	local offsets = {}
	local length = 0
	for _, part in ipairs(copy:GetDescendants()) do
		if part:IsA("BasePart") then
			offsets[part] = pivot:ToObjectSpace(part.CFrame)
			length = math.max(length, part.Size.Z)
		end
	end
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
		end
	end
	copy.Name = model.Name .. "View"
	copy.Parent = Workspace
	view = {
		model = model,
		copy = copy,
		offsets = offsets,
		at = model:GetPivot(),
		sit = 0,
		lie = 1,
		sleep = 0,
		move = 0,
		phase = 0,
		-- His front feet, about which he sits: a little behind his chest.
		frontZ = length * 0.28,
	}
end

local function release(model)
	if view and view.model == model then
		view.copy:Destroy()
		view = nil
	end
end

local function render(dt)
	if not view then
		return
	end
	if not view.model.Parent then
		release(view.model)
		return
	end
	local target = view.model:GetPivot()
	view.at = view.at:Lerp(target, 1 - math.exp(-settings.Smoothing * dt))
	if (view.at.Position - target.Position).Magnitude > 40 then
		view.at = target -- a long way off (he was placed): no point gliding there
	end

	local state = view.model:GetAttribute(Attributes.CompanionState)
	local speed = view.model:GetAttribute(Attributes.CompanionSpeed) or 0
	local rate = 1 / settings.PoseSeconds
	view.sit = approach(view.sit, (state == "Sit" or state == "Wait") and 1 or 0, rate, dt)
	view.lie = approach(view.lie, (state == "Lie" or state == "Sleep") and 1 or 0, rate, dt)
	view.sleep = approach(view.sleep, state == "Sleep" and 1 or 0, rate * 0.5, dt)
	view.move = approach(view.move, speed > 0 and 1 or 0, rate * 2, dt)
	if speed > 0 then
		view.phase = (view.phase + dt * settings.GaitHz * speed / settings.TrotSpeed) % 1
	end

	local stride = math.sin(view.phase * 2 * math.pi)
	local bob = math.abs(stride) * settings.GaitBob * view.move
	local pitch = math.rad(stride * settings.GaitPitch * view.move)
	local front = Vector3.new(0, 0, -view.frontZ)
	local sit = CFrame.new(front) * CFrame.Angles(math.rad(settings.SitPitch) * view.sit, 0, 0) * CFrame.new(-front)
	-- Asleep, his head goes down a little more.
	local doze = CFrame.Angles(-math.rad(4) * view.sleep, 0, 0)
	local pose = view.at
		* CFrame.new(0, bob - settings.LieDepth * view.lie - 0.1 * view.sleep, 0)
		* sit
		* doze
		* CFrame.Angles(pitch, 0, 0)
	for part, offset in pairs(view.offsets) do
		part.CFrame = pose * offset
	end
end

local function whistle()
	local id = settings.CallSoundId
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head")
	if id ~= "" and head then
		local sound = Instance.new("Sound")
		sound.SoundId = id
		sound.Parent = head
		sound:Play()
		sound.Ended:Connect(function()
			sound:Destroy()
		end)
	end
	task.spawn(function()
		pcall(Net.call, "CompanionCall")
	end)
end

function CompanionController.start()
	CollectionService:GetInstanceAddedSignal(Tags.Companion):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Companion):Connect(release)
	for _, model in ipairs(CollectionService:GetTagged(Tags.Companion)) do
		claim(model)
	end
	RunService.RenderStepped:Connect(render)
	ContextActionService:BindAction(CALL_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			whistle()
		end
		return Enum.ContextActionResult.Pass
	end, false, settings.CallKey, settings.CallButton)
end

return CompanionController
