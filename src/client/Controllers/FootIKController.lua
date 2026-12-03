-- Feet that meet the ground (design.md 5.2). For each R15 character near the camera -- this
-- player, other players and the staff -- one ray per foot finds the ground under it; the hips are
-- lowered to the lower of the two, and an IKControl per leg sets each foot on its own ground. On
-- a stair or a slope the body stands as a person would, one leg bent, instead of one foot in the
-- air. It fades out as a character speeds up, so walks and runs play exactly as animated.
--
-- Purely visual and purely local: the hip offset and IK only change how this client draws the
-- characters, never where the server has them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local FootIKController = {}

local settings = Config.FootIK
local SIDES = { "Left", "Right" }

local rigs = {} -- [model] = rig state, for characters inside the range
local unsuitable = setmetatable({}, { __mode = "k" }) -- models that are not R15 rigs; never retried
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-- The hip joint is a Motor6D on older rigs and an AnimationConstraint on newer ones; either way
-- the body is lowered by offsetting the joint where it meets the root part, and restored on release.
local function hipJoint(root)
	if root:IsA("Motor6D") then
		return {
			base = root.C0,
			set = function(offset)
				root.C0 = offset
			end,
		}
	end
	local attachment = root:IsA("AnimationConstraint") and root.Attachment0
	if attachment then
		return {
			base = attachment.CFrame,
			set = function(offset)
				attachment.CFrame = offset
			end,
		}
	end
	return nil
end

local function release(model)
	local rig = rigs[model]
	if not rig then
		return
	end
	rigs[model] = nil
	if rig.root.Parent then
		rig.hip.set(rig.hip.base)
	end
	for _, leg in pairs(rig.legs) do
		leg.ik:Destroy()
		leg.target:Destroy()
	end
end

local function adopt(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local rootPart = model:FindFirstChild("HumanoidRootPart")
	local lowerTorso = model:FindFirstChild("LowerTorso")
	local root = lowerTorso and lowerTorso:FindFirstChild("Root")
	if humanoid and humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		unsuitable[model] = true
		return nil
	end
	-- A character just spawned may not have its Animator or joints yet: tried again next frame.
	local hip = root and hipJoint(root)
	if not (animator and rootPart and hip) then
		return nil
	end
	local rig = {
		humanoid = humanoid,
		rootPart = rootPart,
		root = root,
		hip = hip,
		drop = 0,
		weight = 0,
		lastPosition = rootPart.Position,
		rest = nil, -- how high a foot rests above its ground; measured on the first step
		legs = {},
	}
	for _, side in ipairs(SIDES) do
		local upper = model:FindFirstChild(side .. "UpperLeg")
		local foot = model:FindFirstChild(side .. "Foot")
		if not (upper and foot) then
			for _, leg in pairs(rig.legs) do
				leg.ik:Destroy()
				leg.target:Destroy()
			end
			return nil
		end
		local target = Instance.new("Attachment")
		target.Name = "EstateFootTarget"
		target.Parent = Workspace.Terrain
		local ik = Instance.new("IKControl")
		ik.Name = "EstateFootIK"
		ik.Type = Enum.IKControlType.Position
		ik.ChainRoot = upper
		ik.EndEffector = foot
		ik.Target = target
		ik.Weight = 0
		ik.SmoothTime = settings.SmoothTime
		ik.Parent = humanoid
		rig.legs[side] = { foot = foot, target = target, ik = ik }
	end
	rigs[model] = rig
	return rig
end

-- Characters near the camera, nearest first, up to the cap.
local function candidates(cameraPosition)
	local found = {}
	local function consider(model)
		local rootPart = model and model:FindFirstChild("HumanoidRootPart")
		if rootPart then
			local distance = (rootPart.Position - cameraPosition).Magnitude
			if distance <= settings.Range then
				table.insert(found, { model = model, distance = distance })
			end
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		consider(player.Character)
	end
	for _, staff in ipairs(CollectionService:GetTagged(Tags.Staff)) do
		consider(staff)
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)
	local chosen = {}
	for i = 1, math.min(#found, settings.MaxCharacters) do
		chosen[found[i].model] = true
	end
	return chosen
end

local function step(rig, model, dt)
	local humanoid, rootPart = rig.humanoid, rig.rootPart
	local state = humanoid:GetState()
	local grounded = state == Enum.HumanoidStateType.Running
		or state == Enum.HumanoidStateType.RunningNoPhysics
		or state == Enum.HumanoidStateType.Landed
	-- Measured from movement, not physics: staff far from players slide while anchored, and an
	-- anchored part reports no velocity.
	local moved = rootPart.Position - rig.lastPosition
	rig.lastPosition = rootPart.Position
	local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / math.max(dt, 1e-3)
	local wanted = 0
	if grounded and not humanoid.Sit then
		wanted = math.clamp(1 - speed / settings.FadeSpeed, 0, 1)
	end
	local blend = math.min(1, dt * settings.BlendRate)
	rig.weight = rig.weight + (wanted - rig.weight) * blend

	-- The ground under the body (what the humanoid stands on) and under each foot. Foot positions
	-- are read after last frame's IK, so only their X and Z are used -- a height read back from a
	-- solved foot would feed the IK its own answer.
	rayParams.FilterDescendantsInstances = { model, Workspace.CurrentCamera }
	local floorY = rootPart.Position.Y - rootPart.Size.Y * 0.5 - humanoid.HipHeight
	local reach = Vector3.new(0, -(settings.ReachUp + settings.ReachDown), 0)
	local function groundAt(position)
		local hit = Workspace:Raycast(Vector3.new(position.X, floorY + settings.ReachUp, position.Z), reach, rayParams)
		return hit and hit.Position.Y or floorY
	end
	local support = groundAt(rootPart.Position)
	local grounds = {}
	local lowest = 0
	for side, leg in pairs(rig.legs) do
		grounds[side] = groundAt(leg.foot.Position)
		lowest = math.min(lowest, grounds[side] - support)
	end
	if not rig.rest then
		-- Weight is still zero here, so the feet stand where the animation put them.
		local rest = math.huge
		for side, leg in pairs(rig.legs) do
			rest = math.min(rest, leg.foot.Position.Y - grounds[side])
		end
		rig.rest = math.clamp(rest, 0, settings.MaxRest)
	end

	-- Lower the hips to the lower foot's ground; the higher foot bends to reach its own.
	local drop = math.max(lowest, -settings.MaxDrop) * rig.weight
	rig.drop = rig.drop + (drop - rig.drop) * blend
	rig.hip.set(rig.hip.base * CFrame.new(0, rig.drop, 0))

	for side, leg in pairs(rig.legs) do
		local foot = leg.foot.Position
		leg.target.WorldPosition = Vector3.new(foot.X, grounds[side] + rig.rest, foot.Z)
		leg.ik.Weight = rig.weight
	end
end

function FootIKController.start()
	local accumulator = 0
	local chosen = {}
	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		accumulator = accumulator + dt
		if accumulator >= settings.ChooseSeconds then
			accumulator = 0
			chosen = candidates(camera.CFrame.Position)
			for model in pairs(rigs) do
				if not chosen[model] or not model.Parent then
					release(model)
				end
			end
		end
		for model in pairs(chosen) do
			if model.Parent then
				local rig = rigs[model] or (not unsuitable[model] and adopt(model))
				if rig then
					step(rig, model, dt)
				end
			end
		end
	end)
end

return FootIKController
