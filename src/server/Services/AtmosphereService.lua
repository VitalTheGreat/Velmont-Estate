-- Applies and transitions the lighting stack (design.md 5.3).
--
-- Reads estate time from the one clock and, every Config.Atmosphere.UpdateSeconds, blends the
-- time-of-day keyframes into Lighting, Atmosphere, Clouds colour, ColorCorrection, Bloom and
-- SunRays. Objects already placed in Studio are adopted, never duplicated; missing ones are
-- created. The Sky is never created here -- the design calls for a real skybox, so this service
-- waits for one. Lighting.Technology cannot be set from a script; set it to Future in Studio.
--
-- Weather (Slice 6) multiplies on top of the time-of-day values through Lighting attributes, so
-- time and weather never fight over the same property.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))

local AtmosphereService = {}

local LOG = "[AtmosphereService]"
local settings = Config.Atmosphere
local stack = {}

-- keyframe field -> stack entry, property
local BINDINGS = {
	{ "ambient", "lighting", "Ambient" },
	{ "outdoorAmbient", "lighting", "OutdoorAmbient" },
	{ "brightness", "lighting", "Brightness" },
	{ "exposure", "lighting", "ExposureCompensation" },
	{ "envDiffuse", "lighting", "EnvironmentDiffuseScale" },
	{ "envSpecular", "lighting", "EnvironmentSpecularScale" },
	{ "atmDensity", "atmosphere", "Density" },
	{ "atmHaze", "atmosphere", "Haze" },
	{ "atmGlare", "atmosphere", "Glare" },
	{ "atmColor", "atmosphere", "Color" },
	{ "atmDecay", "atmosphere", "Decay" },
	{ "cloudColor", "clouds", "Color" },
	{ "ccTint", "colorCorrection", "TintColor" },
	{ "ccSaturation", "colorCorrection", "Saturation" },
	{ "ccContrast", "colorCorrection", "Contrast" },
	{ "bloom", "bloom", "Intensity" },
	{ "sunRays", "sunRays", "Intensity" },
}

local function blend(a, b, t)
	if type(a) == "number" then
		return a + (b - a) * t
	end
	return a:Lerp(b, t)
end

local function smoothstep(t)
	return t * t * (3 - 2 * t)
end

local function bracket(hours)
	local frames = settings.Keyframes
	for i, current in ipairs(frames) do
		local nextFrame = frames[i + 1]
		local nextHour
		if nextFrame then
			nextHour = nextFrame.hour
		else
			nextFrame = frames[1]
			nextHour = nextFrame.hour + Clock.HoursPerDay
		end
		local h = hours < current.hour and hours + Clock.HoursPerDay or hours
		if h >= current.hour and h < nextHour then
			return current, nextFrame, (h - current.hour) / (nextHour - current.hour)
		end
	end
	return frames[1], frames[1], 0
end

local function adoptOrCreate(parent, className, configure)
	local existing = parent:FindFirstChildOfClass(className)
	if existing then
		print(LOG, "adopted " .. existing:GetFullName())
		return existing
	end
	local instance = Instance.new(className)
	instance.Name = "Estate" .. className
	for property, value in pairs(configure or {}) do
		instance[property] = value
	end
	instance.Parent = parent
	print(LOG, "created " .. className .. " (none placed in Studio)")
	return instance
end

local function buildStack()
	stack.lighting = Lighting
	stack.atmosphere = adoptOrCreate(Lighting, "Atmosphere")
	stack.colorCorrection = adoptOrCreate(Lighting, "ColorCorrectionEffect")
	stack.bloom = adoptOrCreate(Lighting, "BloomEffect", settings.Bloom)
	stack.sunRays = adoptOrCreate(Lighting, "SunRaysEffect", settings.SunRays)
	stack.depthOfField = adoptOrCreate(Lighting, "DepthOfFieldEffect", settings.DepthOfField)
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		stack.clouds = adoptOrCreate(terrain, "Clouds", settings.Clouds)
	end
end

local function watchSky()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		print(LOG, "using " .. sky:GetFullName())
		return
	end
	print(LOG, "waiting for a Sky in Lighting -- place the estate skybox there")
	local connection
	connection = Lighting.ChildAdded:Connect(function(child)
		if child:IsA("Sky") then
			print(LOG, "Sky added: " .. child:GetFullName())
			connection:Disconnect()
		end
	end)
end

local function apply(hours)
	Lighting.ClockTime = hours
	local a, b, t = bracket(hours)
	t = smoothstep(t)
	for _, binding in ipairs(BINDINGS) do
		local instance = stack[binding[2]]
		if instance and instance.Parent then
			local value = blend(a[binding[1]], b[binding[1]], t)
			-- Weather scales numbers through a Lighting attribute named after the field.
			local scale = Lighting:GetAttribute(Attributes.WeatherScalePrefix .. binding[1])
			if type(value) == "number" and type(scale) == "number" then
				value = value * scale
			end
			instance[binding[3]] = value
		end
	end
end

function AtmosphereService.start()
	buildStack()
	watchSky()
	task.spawn(function()
		local waiting = false
		while true do
			local hours = Clock.hours()
			if hours then
				apply(hours)
			elseif not waiting then
				waiting = true
				print(LOG, "waiting for TimeService to publish the estate clock")
			end
			task.wait(settings.UpdateSeconds)
		end
	end)
	print(LOG, "started -- lighting follows the estate clock")
end

return AtmosphereService
