-- Neck tracking toward the camera, torso counter-lean, breathing idle (design.md 5.2). R15 only.
--
-- The local rig is posed from the camera every frame, so the owner sees no latency. At SendHz the
-- local angle is quantised to one packed number and sent only when it has moved ThresholdSteps on
-- either axis -- never per frame. Other players' angles arrive batched from HeadTrackingService and
-- their rigs interpolate toward them. Motor6D.C0 changes made on a client do not replicate, which
-- is what makes posing every nearby rig locally safe.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local CharacterController = {}

local tuning = Config.HeadTracking
local pose = Config.Character
local localPlayer = Players.LocalPlayer
local rigs = {} -- [character] = rig
local remoteTargets = {} -- [player] = { yaw, pitch }

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function quantise(value, range)
	return clamp(math.floor((value + range) / (2 * range) * tuning.Steps + 0.5), 0, tuning.Steps)
end

local function dequantise(step, range)
	return step / tuning.Steps * 2 * range - range
end

local function unpackAngles(packed)
	local yawStep = math.floor(packed / tuning.PackBase)
	local pitchStep = packed - yawStep * tuning.PackBase
	if yawStep > tuning.Steps or pitchStep > tuning.Steps or yawStep < 0 or pitchStep < 0 then
		return nil, nil
	end
	return dequantise(yawStep, tuning.YawRange), dequantise(pitchStep, tuning.PitchRange)
end

local function bindMotors(rig)
	local head = rig.character:FindFirstChild("Head")
	local torso = rig.character:FindFirstChild("UpperTorso")
	local neck = head and head:FindFirstChild("Neck")
	local waist = torso and torso:FindFirstChild("Waist")
	if not (neck and neck:IsA("Motor6D") and waist and waist:IsA("Motor6D")) then
		return
	end
	if neck ~= rig.neck or waist ~= rig.waist then
		rig.neck, rig.waist = neck, waist
		rig.neckC0, rig.waistC0 = neck.C0, waist.C0
	end
end

local function addRig(player, character)
	local rig = { player = player, character = character, yaw = 0, pitch = 0, phase = math.random() * math.pi * 2 }
	rigs[character] = rig
	bindMotors(rig)
	-- With streaming, joints can arrive late or be replaced.
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Motor6D") then
			bindMotors(rig)
		end
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			rigs[character] = nil
		end
	end)
end

local function watchPlayer(player)
	player.CharacterAdded:Connect(function(character)
		remoteTargets[player] = nil
		addRig(player, character)
	end)
	if player.Character then
		addRig(player, player.Character)
	end
end

local function localTarget(rig)
	local camera = Workspace.CurrentCamera
	local root = rig.character:FindFirstChild("HumanoidRootPart")
	local humanoid = rig.character:FindFirstChildOfClass("Humanoid")
	if not camera or not root or not humanoid or humanoid.Health <= 0 then
		return 0, 0
	end
	local direction = root.CFrame:VectorToObjectSpace(camera.CFrame.LookVector)
	local rawYaw = math.atan2(-direction.X, -direction.Z)
	local rawPitch = math.asin(clamp(direction.Y, -1, 1))
	local absYaw = math.abs(rawYaw)
	local fade = 1
	if absYaw >= pose.BehindFadeEnd then
		fade = 0
	elseif absYaw > pose.BehindFadeStart then
		fade = 1 - (absYaw - pose.BehindFadeStart) / (pose.BehindFadeEnd - pose.BehindFadeStart)
	end
	return clamp(rawYaw, -tuning.YawRange, tuning.YawRange) * fade,
		clamp(rawPitch, -tuning.PitchRange, tuning.PitchRange) * fade
end

local function applyPose(rig, now)
	local breath = math.sin(now * pose.BreathHz * 2 * math.pi + rig.phase)
	local breathPitch = breath * pose.BreathPitch
	rig.waist.C0 = rig.waistC0
		* CFrame.new(0, breath * pose.BreathLift, 0)
		* CFrame.fromEulerAnglesYXZ(rig.pitch * pose.WaistPitchShare + breathPitch, rig.yaw * pose.WaistYawShare, 0)
	-- The neck takes the rest of the look and cancels the breath, so the head stays level.
	rig.neck.C0 = rig.neckC0
		* CFrame.fromEulerAnglesYXZ(rig.pitch * pose.NeckPitchShare - breathPitch, rig.yaw * pose.NeckYawShare, 0)
end

local function step(dt)
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	local cameraPosition = camera and camera.CFrame.Position
	local localAlpha = 1 - math.exp(-pose.LocalResponse * dt)
	local remoteAlpha = 1 - math.exp(-pose.RemoteResponse * dt)
	local cull = tuning.RelayRadius + tuning.CullMargin
	for character, rig in pairs(rigs) do
		if rig.neck and rig.waist and rig.neck.Parent and rig.waist.Parent then
			local isLocal = rig.player == localPlayer
			local root = character:FindFirstChild("HumanoidRootPart")
			local near = isLocal or (root and cameraPosition and (root.Position - cameraPosition).Magnitude <= cull)
			if near then
				local targetYaw, targetPitch, alpha
				if isLocal then
					targetYaw, targetPitch = localTarget(rig)
					alpha = localAlpha
				else
					local target = remoteTargets[rig.player]
					targetYaw = target and target.yaw or 0
					targetPitch = target and target.pitch or 0
					alpha = remoteAlpha
				end
				rig.yaw = rig.yaw + (targetYaw - rig.yaw) * alpha
				rig.pitch = rig.pitch + (targetPitch - rig.pitch) * alpha
				applyPose(rig, now)
			end
		end
	end
end

local lastYawStep, lastPitchStep
local sendAccumulator = 0

local function trySend(dt)
	sendAccumulator = sendAccumulator + dt
	local interval = 1 / tuning.SendHz
	if sendAccumulator < interval then
		return
	end
	sendAccumulator = sendAccumulator % interval
	local character = localPlayer.Character
	local rig = character and rigs[character]
	if not rig or not rig.neck then
		return
	end
	local yawStep = quantise(rig.yaw, tuning.YawRange)
	local pitchStep = quantise(rig.pitch, tuning.PitchRange)
	if
		lastYawStep == nil
		or math.abs(yawStep - lastYawStep) >= tuning.ThresholdSteps
		or math.abs(pitchStep - lastPitchStep) >= tuning.ThresholdSteps
	then
		lastYawStep, lastPitchStep = yawStep, pitchStep
		Net.send("HeadAngle", yawStep * tuning.PackBase + pitchStep)
	end
end

local function onHeadAngles(batch)
	if type(batch) ~= "table" then
		return
	end
	for i = 1, #batch - 1, 2 do
		local player, packed = batch[i], batch[i + 1]
		if typeof(player) == "Instance" and player:IsA("Player") and type(packed) == "number" then
			local yaw, pitch = unpackAngles(packed)
			if yaw then
				remoteTargets[player] = { yaw = yaw, pitch = pitch }
			end
		end
	end
end

function CharacterController.start()
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player)
		remoteTargets[player] = nil
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
	localPlayer.CharacterAdded:Connect(function()
		lastYawStep, lastPitchStep = nil, nil
	end)
	Net.on("HeadAngles", onHeadAngles)
	-- After the camera, so the look is this frame's; Animator writes Transform, not C0.
	RunService:BindToRenderStep("EstateCharacterPose", Enum.RenderPriority.Character.Value + 1, step)
	RunService.Heartbeat:Connect(trySend)
end

return CharacterController
