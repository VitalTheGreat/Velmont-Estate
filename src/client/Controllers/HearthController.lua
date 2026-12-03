-- Fires, drawn (design.md 5.8). HearthService says only when each fire goes out (BurnsUntil on
-- the hearth part); this draws it from that and the one clock -- flames that shrink as it burns
-- down, a warm light that flickers while the camera is near, a crackle, and smoke from the
-- chimney with the same HearthId so the house reads as lived in from the drive.
--
-- Everything here is local to this client and changes nothing on the server.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local HearthController = {}

local settings = Config.Hearth
local fires = {} -- [hearth] = { fire, light, sound, seed }
local chimneys = {} -- [chimney] = Smoke

-- 0 when cold, 1 for a full fire, from how long it has left.
local function strength(hearth, now)
	local untilHours = hearth:GetAttribute(Attributes.HearthBurnsUntil)
	if not untilHours or not now or now >= untilHours then
		return 0
	end
	return math.min((untilHours - now) / settings.FullHours, 1)
end

local function hearthFor(chimney)
	local id = chimney:GetAttribute(Attributes.HearthId)
	for hearth in pairs(fires) do
		if hearth:GetAttribute(Attributes.HearthId) == id then
			return hearth
		end
	end
	return nil
end

local function claimHearth(hearth)
	if not hearth:IsA("BasePart") or fires[hearth] then
		return
	end
	local fire = Instance.new("Fire")
	fire.Enabled = false
	fire.Color = settings.Flame.Color
	fire.SecondaryColor = settings.Flame.SecondaryColor
	fire.Parent = hearth
	local light = Instance.new("PointLight")
	light.Color = settings.Light.Color
	light.Range = settings.Light.Range
	light.Shadows = true
	light.Enabled = false
	light.Parent = hearth
	local sound
	if settings.CrackleSoundId ~= "" then
		sound = Instance.new("Sound")
		sound.SoundId = settings.CrackleSoundId
		sound.Looped = true
		sound.Volume = 0
		sound.RollOffMaxDistance = 40
		sound.Parent = hearth
	end
	fires[hearth] = { fire = fire, light = light, sound = sound, seed = math.random() * 100 }
end

local function releaseHearth(hearth)
	local entry = fires[hearth]
	if entry then
		entry.fire:Destroy()
		entry.light:Destroy()
		if entry.sound then
			entry.sound:Destroy()
		end
	end
	fires[hearth] = nil
end

local function claimChimney(chimney)
	if not chimney:IsA("BasePart") or chimneys[chimney] then
		return
	end
	local smoke = Instance.new("Smoke")
	smoke.Color = settings.Smoke.Color
	smoke.Size = settings.Smoke.Size
	smoke.RiseVelocity = settings.Smoke.RiseVelocity
	smoke.Opacity = settings.Smoke.Opacity
	smoke.Enabled = false
	smoke.Parent = chimney
	chimneys[chimney] = smoke
end

local function releaseChimney(chimney)
	if chimneys[chimney] then
		chimneys[chimney]:Destroy()
	end
	chimneys[chimney] = nil
end

local function watch(tag, claim, release)
	CollectionService:GetInstanceAddedSignal(tag):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(release)
	for _, instance in ipairs(CollectionService:GetTagged(tag)) do
		claim(instance)
	end
end

-- Flame size, smoke and sound: a few times a second is plenty for something burning for hours.
local function drawSlow()
	local now = Clock.totalHours()
	for hearth, entry in pairs(fires) do
		local s = strength(hearth, now)
		local burning = s > settings.EmberStrength
		entry.fire.Enabled = burning
		if burning then
			entry.fire.Size = math.max(settings.Flame.Size * s, 1.5)
			entry.fire.Heat = settings.Flame.Heat * s
		end
		entry.strength = s
		if entry.sound then
			if s > 0 and not entry.sound.IsPlaying then
				entry.sound:Play()
			elseif s <= 0 and entry.sound.IsPlaying then
				entry.sound:Stop()
			end
			entry.sound.Volume = settings.CrackleVolume * math.min(s * 2, 1)
		end
	end
	for chimney, smoke in pairs(chimneys) do
		local hearth = hearthFor(chimney)
		local s = hearth and strength(hearth, now) or 0
		smoke.Enabled = s > 0
		smoke.Opacity = settings.Smoke.Opacity * math.max(s, 0.3)
	end
end

-- The light's flicker, every frame, only for fires near the camera.
local function drawFlicker()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local t = os.clock() * settings.Light.FlickerSpeed
	for hearth, entry in pairs(fires) do
		local s = entry.strength or 0
		local light = entry.light
		if s <= 0 then
			light.Enabled = false
		else
			light.Enabled = true
			local near = (hearth.Position - eye).Magnitude < settings.FlickerRange
			local flicker = 1
			if near then
				local seed = entry.seed
				flicker = 0.82 + 0.12 * math.noise(t, seed) + 0.06 * math.sin(t * 2.3 + seed)
			end
			-- Embers still glow, low, once the flames are gone.
			light.Brightness = settings.Light.Brightness * math.max(s, 0.25) * flicker
		end
	end
end

function HearthController.start()
	watch(Tags.Hearth, claimHearth, releaseHearth)
	watch(Tags.Chimney, claimChimney, releaseChimney)
	task.spawn(function()
		while true do
			drawSlow()
			task.wait(0.25)
		end
	end)
	RunService.RenderStepped:Connect(drawFlicker)
end

return HearthController
