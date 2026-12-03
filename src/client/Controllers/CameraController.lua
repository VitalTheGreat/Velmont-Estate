-- Over-shoulder default, FOV control, low-amplitude sway, interior collision handling
-- (design.md 5.2). Layers on Roblox's default camera so its occlusion handling still applies.
--
-- Humanoid.CameraOffset is in character space, so the shoulder offset is computed along the
-- camera's right each frame and converted; it stays over the camera's shoulder however it orbits.
-- The offset is shortened when a wall is nearer than the shoulder, and tightens indoors (a roof
-- overhead). Sway is removed before the default camera updates each frame so it never accumulates.
-- At the wheel of a car the shoulder offset is dropped and the camera may pull back further.
-- Other controllers ask for an aiming field of view or a recoil kick through CameraEffects; this
-- is the only controller that writes to the camera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local CameraEffects = require(Shared:WaitForChild("CameraEffects"))
local Config = require(Shared:WaitForChild("Config"))
local Settings = require(Shared:WaitForChild("Settings"))

local CameraController = {}

local settings = Config.Camera
local localPlayer = Players.LocalPlayer
local IDENTITY = CFrame.new()

local offsetX, offsetY = 0, 0
local currentMaxZoom = settings.OutdoorMaxZoom
local indoors = false
local probeTimer = 0
local lastSway = IDENTITY
local swaySeed = math.random() * 1000

local probeParams = RaycastParams.new()
probeParams.FilterType = Enum.RaycastFilterType.Exclude
probeParams.IgnoreWater = true

local function flatRight(camera)
	local right = camera.CFrame.RightVector
	local flat = Vector3.new(right.X, 0, right.Z)
	if flat.Magnitude < 1e-3 then
		return Vector3.xAxis
	end
	return flat.Unit
end

local function targetFov()
	if CameraEffects.aimFov then
		return CameraEffects.aimFov
	end
	local value = localPlayer:GetAttribute(Attributes.FieldOfView)
	if type(value) ~= "number" or value ~= value then
		return settings.DefaultFov
	end
	return math.clamp(value, settings.MinFov, settings.MaxFov)
end

local function update(dt)
	local camera = Workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local alpha = 1 - math.exp(-settings.Response * dt)
	local fovAlpha = CameraEffects.aimFov and 1 - math.exp(-settings.AimResponse * dt) or alpha
	camera.FieldOfView = camera.FieldOfView + (targetFov() - camera.FieldOfView) * fovAlpha

	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return
	end
	probeParams.FilterDescendantsInstances = { character }

	probeTimer = probeTimer - dt
	if probeTimer <= 0 then
		probeTimer = settings.InteriorProbeSeconds
		local head = character:FindFirstChild("Head")
		if head then
			indoors = Workspace:Raycast(head.Position, Vector3.yAxis * settings.CeilingProbe, probeParams) ~= nil
		end
	end

	local seat = humanoid.SeatPart
	local driving = seat ~= nil and seat:IsA("VehicleSeat")
	local targetZoom = indoors and settings.InteriorMaxZoom or settings.OutdoorMaxZoom
	if driving then
		targetZoom = settings.VehicleMaxZoom
	end
	currentMaxZoom = currentMaxZoom + (targetZoom - currentMaxZoom) * alpha
	local maxZoom = math.max(localPlayer.CameraMinZoomDistance, currentMaxZoom)
	if math.abs(localPlayer.CameraMaxZoomDistance - maxZoom) > settings.ZoomEpsilon then
		localPlayer.CameraMaxZoomDistance = maxZoom
	end

	local right = flatRight(camera)
	local wantX, wantY = 0, 0
	local firstPerson = (camera.Focus.Position - camera.CFrame.Position).Magnitude < settings.FirstPersonDistance
	if not firstPerson and not driving then
		local scale = indoors and settings.InteriorOffsetScale or 1
		wantX, wantY = settings.ShoulderOffset.X * scale, settings.ShoulderOffset.Y * scale
		local origin = root.Position + Vector3.yAxis * (settings.ShoulderProbeHeight + wantY)
		local hit = Workspace:Raycast(origin, right * (wantX + settings.WallMargin), probeParams)
		if hit then
			wantX = math.min(wantX, math.max(0, hit.Distance - settings.WallMargin))
		end
	end
	-- Ease outward, but pull in at once so a wall never shows through.
	offsetX = wantX < offsetX and wantX or offsetX + (wantX - offsetX) * alpha
	offsetY = offsetY + (wantY - offsetY) * alpha
	humanoid.CameraOffset = root.CFrame:VectorToObjectSpace(right * offsetX + Vector3.yAxis * offsetY)
end

local function unsway()
	local camera = Workspace.CurrentCamera
	if camera and lastSway ~= IDENTITY then
		camera.CFrame = camera.CFrame * lastSway:Inverse()
	end
	lastSway = IDENTITY
end

local function sway(dt)
	local camera = Workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local amplitude = settings.SwayIdle
	if root then
		local v = root.AssemblyLinearVelocity
		local walk = math.min(1, Vector3.new(v.X, 0, v.Z).Magnitude / settings.WalkSpeedReference)
		amplitude = settings.SwayIdle + (settings.SwayWalk - settings.SwayIdle) * walk
	end
	if not Settings.get("CameraSway") then
		amplitude = 0
	end
	local t = os.clock() * settings.SwayRate
	local recoilPitch, recoilYaw = CameraEffects.recoil(dt, settings.RecoilRecovery)
	lastSway = CFrame.Angles(
		math.noise(t, swaySeed, 0) * amplitude + recoilPitch,
		math.noise(swaySeed, t, 0) * amplitude + recoilYaw,
		math.noise(0, swaySeed, t) * amplitude * settings.SwayRollShare
	)
	camera.CFrame = camera.CFrame * lastSway
end

function CameraController.start()
	local cameraPriority = Enum.RenderPriority.Camera.Value
	RunService:BindToRenderStep("EstateCameraUpdate", cameraPriority - 2, update)
	RunService:BindToRenderStep("EstateCameraUnsway", cameraPriority - 1, unsway)
	RunService:BindToRenderStep("EstateCameraSway", cameraPriority + 1, sway)
end

return CameraController
