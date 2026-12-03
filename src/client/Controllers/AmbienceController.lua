-- Sound beds (design.md 5.3). The design lists this as a server service, but what a player hears
-- is theirs alone and the server has nothing to decide, so it lives on the client: every
-- CheckSeconds it works out where the listener is (under a roof or out of doors, and the zone
-- AccessService has placed them in), the time of day from the one clock, the weather and the
-- season, picks one bed from Config.Ambience, and crossfades to it.
--
-- Beds with no SoundId stay silent: audio must be licensed, so the IDs are left for the owner to
-- choose (TODO(audio)).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))

local AmbienceController = {}

local LOG = "[AmbienceController]"
local settings = Config.Ambience
local localPlayer = Players.LocalPlayer

local sounds = {} -- [bed name] = Sound, made only for beds that have a SoundId
local playing -- bed name now faded in
local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Exclude
roofParams.RespectCanCollide = true

local function indoors()
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	roofParams.FilterDescendantsInstances = { localPlayer.Character, camera }
	local origin = camera.CFrame.Position
	return Workspace:Raycast(origin, Vector3.new(0, settings.RoofHeight, 0), roofParams) ~= nil
end

-- The bed for this moment: a zone's own bed wins, then the weather, then the time of day.
local function chooseBed()
	local inside = indoors()
	local zone = localPlayer:GetAttribute(Attributes.Zone)
	local zoneBeds = zone and settings.Zones[zone]
	if zoneBeds then
		local bed = inside and zoneBeds.Indoors or zoneBeds.Outdoors
		if bed then
			return bed
		end
	end
	local weather = ReplicatedStorage:GetAttribute(Attributes.Weather)
	local hour = Clock.hours() or 12
	local night = Clock.within(hour, settings.NightFrom, settings.NightTo)
	local place = inside and "Indoors" or "Outdoors"
	local byWeather = weather and settings.WeatherBeds[weather]
	if byWeather and byWeather[place] then
		return byWeather[place]
	end
	local bed = place .. (night and "Night" or "Day")
	-- A season's own bed stands in only once it has a sound, so an unfilled one is not silence.
	local season = ReplicatedStorage:GetAttribute(Attributes.Season)
	local bySeason = season and settings.SeasonBeds[season]
	local seasonal = bySeason and bySeason[bed]
	if seasonal and sounds[seasonal] then
		return seasonal
	end
	return bed
end

local function fade(bed, volume)
	local sound = sounds[bed]
	if not sound then
		return
	end
	if volume > 0 and not sound.IsPlaying then
		sound:Play()
	end
	local tween =
		TweenService:Create(sound, TweenInfo.new(settings.CrossfadeSeconds, Enum.EasingStyle.Sine), { Volume = volume })
	if volume <= 0 then
		tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and playing ~= bed then
				sound:Stop()
			end
		end)
	end
	tween:Play()
end

local function switchTo(bed)
	if bed == playing then
		return
	end
	local previous = playing
	playing = bed
	if previous then
		fade(previous, 0)
	end
	local definition = settings.Beds[bed]
	fade(bed, definition and definition.Volume or 0)
end

function AmbienceController.start()
	local folder = Instance.new("SoundGroup")
	folder.Name = "EstateAmbience"
	folder.Volume = settings.MasterVolume
	folder.Parent = SoundService
	local silent = {}
	for name, definition in pairs(settings.Beds) do
		if definition.SoundId ~= "" then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = definition.SoundId
			sound.Looped = true
			sound.Volume = 0
			sound.SoundGroup = folder
			sound.Parent = folder
			sounds[name] = sound
		else
			table.insert(silent, name)
		end
	end
	if #silent > 0 then
		table.sort(silent)
		print(LOG, "no licensed sound yet for " .. table.concat(silent, ", ") .. " (Config.Ambience) -- silent")
	end
	task.spawn(function()
		while true do
			switchTo(chooseBed())
			task.wait(settings.CheckSeconds)
		end
	end)
end

return AmbienceController
