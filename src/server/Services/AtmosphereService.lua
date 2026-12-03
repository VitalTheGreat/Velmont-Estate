-- Applies and transitions the lighting stack (design.md 5.3).
--
-- Reads estate time from the one clock and, every Config.Atmosphere.UpdateSeconds, blends the
-- time-of-day keyframes into Lighting, Atmosphere, Clouds colour, ColorCorrection, Bloom and
-- SunRays. Objects already placed in Studio are adopted, never duplicated; missing ones are
-- created. The Sky is never created here -- the design calls for a real skybox, so this service
-- waits for one. Lighting.Technology cannot be set from a script; set it to Future in Studio.
--
-- Weather and season multiply and offset the time-of-day values through Lighting attributes
-- (written by WeatherService and SeasonService), so time, weather and season never fight over the
-- same property: every scale is applied, then every offset, then the limit. A Color3 scale
-- multiplies a colour field. Cloud cover and density have no keyframes of their own: they start
-- from Config.Atmosphere.Clouds and only the weather moves them.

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
	{ "cloudCover", "clouds", "Cover" },
	{ "cloudDensity", "clouds", "Density" },
	{ "ccTint", "colorCorrection", "TintColor" },
	{ "ccSaturation", "colorCorrection", "Saturation" },
	{ "ccContrast", "colorCorrection", "Contrast" },
	{ "bloom", "bloom", "Intensity" },
	{ "sunRays", "sunRays", "Intensity" },
}

-- Lighting attribute prefixes: { scale, offset } for each source of modifiers.
local MODIFIERS = {
	{ Attributes.WeatherScalePrefix, Attributes.WeatherOffsetPrefix },
	{ Attributes.SeasonScalePrefix, Attributes.SeasonOffsetPrefix },
}

-- Fields without keyframes, and the range each property accepts once weather has moved it.
local BASE = { cloudCover = settings.Clouds.Cover, cloudDensity = settings.Clouds.Density }
local LIMITS = {
	cloudCover = { 0, 1 },
	cloudDensity = { 0, 1 },
	atmDensity = { 0, 1 },
	atmHaze = { 0, 10 },
	atmGlare = { 0, 10 },
	brightness = { 0, 10 },
	envDiffuse = { 0, 1 },
	envSpecular = { 0, 1 },
	exposure = { -3, 3 },
	ccSaturation = { -1, 1 },
	bloom = { 0, 10 },
	sunRays = { 0, 1 },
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
			local field = binding[1]
			local from = a[field]
			local to = b[field]
			if from == nil then
				from = BASE[field]
				to = BASE[field]
			end
			local value = blend(from, to, t)
			if type(value) == "number" then
				for _, prefixes in ipairs(MODIFIERS) do
					local scale = Lighting:GetAttribute(prefixes[1] .. field)
					if type(scale) == "number" then
						value = value * scale
					end
				end
				for _, prefixes in ipairs(MODIFIERS) do
					local offset = Lighting:GetAttribute(prefixes[2] .. field)
					if type(offset) == "number" then
						value = value + offset
					end
				end
				local limit = LIMITS[field]
				if limit then
					value = math.clamp(value, limit[1], limit[2])
				end
			elseif typeof(value) == "Color3" then
				for _, prefixes in ipairs(MODIFIERS) do
					local scale = Lighting:GetAttribute(prefixes[1] .. field)
					if typeof(scale) == "Color3" then
						value = Color3.new(
							math.min(value.R * scale.R, 1),
							math.min(value.G * scale.G, 1),
							math.min(value.B * scale.B, 1)
						)
					end
				end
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
