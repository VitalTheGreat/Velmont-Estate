-- Material-aware footsteps -- marble, gravel, hardwood, carpet, grass (design.md 5.2) -- for every
-- character near the listener.
--
-- Each nearby character is probed with a short downward ray. The surface comes from the floor's
-- FootstepSurface attribute, else a MaterialVariant named after a surface, else the material map
-- in Config.Footsteps. Cadence follows horizontal speed. Roblox's default running sound is muted
-- only while the surface underfoot has sounds configured, so nothing goes silent before the
-- estate's own sounds are added.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Settings = require(Shared:WaitForChild("Settings"))

local FootstepController = {}

local LOG = "[FootstepController]"
local settings = Config.Footsteps
local DEFAULT_RUNNING_SOUND = "Running" -- created by Roblox's own character sounds script
local walkers = {} -- [character] = state
local reportedSilent = {}
local random = Random.new()

local probeParams = RaycastParams.new()
probeParams.FilterType = Enum.RaycastFilterType.Exclude
probeParams.IgnoreWater = true

local function surfaceFor(result)
	local instance = result.Instance
	local override = instance:GetAttribute(Attributes.FootstepSurface)
	if type(override) == "string" and settings.Surfaces[override] then
		return override
	end
	if instance:IsA("BasePart") and settings.Surfaces[instance.MaterialVariant] then
		return instance.MaterialVariant
	end
	return settings.MaterialSurfaces[result.Material]
end

local function hasSounds(surfaceName)
	local surface = surfaceName and settings.Surfaces[surfaceName]
	return surface ~= nil and #surface.soundIds > 0
end

local function setDefaultMuted(state, muted)
	if state.defaultMuted == muted then
		return
	end
	local running = state.root:FindFirstChild(DEFAULT_RUNNING_SOUND)
	if running and running:IsA("Sound") then
		if muted then
			state.defaultVolume = running.Volume
			running.Volume = 0
		elseif state.defaultVolume then
			running.Volume = state.defaultVolume
		end
		state.defaultMuted = muted
	end
end

local function playStep(state, surfaceName)
	local surface = settings.Surfaces[surfaceName]
	state.voice = state.voice % #state.voices + 1
	local sound = state.voices[state.voice]
	sound.SoundId = surface.soundIds[random:NextInteger(1, #surface.soundIds)]
	sound.Volume = surface.volume
		* Settings.get("FootstepVolume")
		* (1 + random:NextNumber(-settings.VolumeVariation, settings.VolumeVariation))
	sound.PlaybackSpeed = 1 + random:NextNumber(-settings.PitchVariation, settings.PitchVariation)
	sound:Play()
end

local function track(character)
	local root = character:WaitForChild("HumanoidRootPart", settings.CharacterWaitSeconds)
	local humanoid = character:WaitForChild("Humanoid", settings.CharacterWaitSeconds)
	if not root or not humanoid or walkers[character] then
		return
	end
	local voices = {}
	for i = 1, settings.VoicesPerCharacter do
		local sound = Instance.new("Sound")
		sound.Name = "EstateFootstep"
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = settings.RollOffMinDistance
		sound.RollOffMaxDistance = settings.HearingDistance
		sound.Parent = root
		voices[i] = sound
	end
	walkers[character] = { root = root, humanoid = humanoid, voices = voices, voice = 0, phase = 0 }
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			walkers[character] = nil
		end
	end)
end

local function watchPlayer(player)
	player.CharacterAdded:Connect(function(character)
		task.spawn(track, character)
	end)
	if player.Character then
		task.spawn(track, player.Character)
	end
end

local function step(dt)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local listener = camera.CFrame.Position
	for character, state in pairs(walkers) do
		local root = state.root
		if
			root.Parent
			and state.humanoid.Health > 0
			and (root.Position - listener).Magnitude <= settings.HearingDistance
		then
			probeParams.FilterDescendantsInstances = { character }
			local reach = state.humanoid.HipHeight + root.Size.Y * 0.5 + settings.GroundProbe
			local result = Workspace:Raycast(root.Position, Vector3.yAxis * -reach, probeParams)
			local v = root.AssemblyLinearVelocity
			local speed = Vector3.new(v.X, 0, v.Z).Magnitude
			if result and speed >= settings.MinSpeed then
				local surfaceName = surfaceFor(result)
				local custom = hasSounds(surfaceName)
				setDefaultMuted(state, custom or Settings.get("FootstepVolume") <= 0)
				if custom then
					state.phase = state.phase + dt * (settings.BaseStepsPerSecond + speed * settings.StepsPerStud)
					if state.phase >= 1 then
						state.phase = state.phase - 1
						playStep(state, surfaceName)
					end
				elseif surfaceName and not reportedSilent[surfaceName] then
					reportedSilent[surfaceName] = true
					print(LOG, "no sounds yet for " .. surfaceName .. " (Config.Footsteps) -- default footsteps play")
				end
			else
				state.phase = settings.LandingPhase
			end
		end
	end
end

function FootstepController.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
	RunService.Heartbeat:Connect(step)
end

return FootstepController
