-- Rain, drawn on this client (design.md 5.3). WeatherService decides the weather; this only shows
-- it: a sheet of falling streaks kept over the camera, eased in and out across the same estate
-- hours the lighting takes to change, and stopped while there is a roof overhead so the house
-- stays dry inside.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))

local WeatherController = {}

local settings = Config.Rain
local weather = Config.Weather

local sheet, emitter
local fromRain, toRain = 0, 0 -- rain intensity eased between, 0 to 1
local underRoof = false
local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Exclude
roofParams.RespectCanCollide = true

local function rainOf(name)
	local state = name and weather.States[name]
	return state and state.Rain or 0
end

-- Rain intensity now: the blend from the last state toward the current one.
local function intensity()
	local since = ReplicatedStorage:GetAttribute(Attributes.WeatherSince)
	local now = Clock.totalHours()
	if not since or not now then
		return toRain
	end
	local t = math.clamp((now - since) / weather.TransitionHours, 0, 1)
	return fromRain + (toRain - fromRain) * t
end

local function onWeatherChanged()
	fromRain = intensity()
	toRain = rainOf(ReplicatedStorage:GetAttribute(Attributes.Weather))
end

local function build()
	sheet = Instance.new("Part")
	sheet.Name = "EstateRain"
	sheet.Anchored = true
	sheet.CanCollide = false
	sheet.CanQuery = false
	sheet.CanTouch = false
	sheet.Transparency = 1
	sheet.Size = Vector3.new(settings.Area, 1, settings.Area)
	emitter = Instance.new("ParticleEmitter")
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	emitter.Speed = NumberRange.new(settings.Speed)
	emitter.Lifetime = NumberRange.new(settings.Lifetime)
	emitter.Size = NumberSequence.new(settings.Size)
	emitter.Squash = NumberSequence.new(settings.Squash)
	emitter.Color = ColorSequence.new(settings.Color)
	emitter.Transparency = NumberSequence.new(settings.Transparency)
	emitter.LightInfluence = settings.LightInfluence
	emitter.Texture = settings.Texture
	emitter.Rate = 0
	emitter.Parent = sheet
	sheet.Parent = Workspace.CurrentCamera
end

function WeatherController.start()
	build()
	toRain = rainOf(ReplicatedStorage:GetAttribute(Attributes.Weather))
	fromRain = toRain
	ReplicatedStorage:GetAttributeChangedSignal(Attributes.Weather):Connect(onWeatherChanged)

	-- The roof test is cheap but needn't run every frame.
	task.spawn(function()
		while true do
			local camera = Workspace.CurrentCamera
			if camera then
				local character = Players.LocalPlayer.Character
				roofParams.FilterDescendantsInstances = { sheet, character }
				local origin = camera.CFrame.Position
				underRoof = Workspace:Raycast(origin, Vector3.new(0, settings.RoofHeight, 0), roofParams) ~= nil
			end
			task.wait(settings.RoofCheckSeconds)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		if sheet.Parent ~= camera then
			sheet.Parent = camera
		end
		local rain = intensity()
		local rate = 0
		if rain > 0.01 and not underRoof then
			rate = math.floor(settings.Rate * rain)
		end
		if emitter.Rate ~= rate then
			emitter.Rate = rate
		end
		if rate > 0 then
			-- Rain is drawn where it falls around the camera, not where it began, so the sheet
			-- simply follows the camera.
			sheet.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, settings.Height, 0))
		end
	end)
end

return WeatherController
