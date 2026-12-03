-- Animates the staff on this client (design.md 5.4). Claims the EstateStaff tag NPCService puts
-- on each member of staff, and plays the animation for their replicated StaffState attribute --
-- the server never plays NPC animations, so it sends one attribute change instead of a stream of
-- animation state. Idle plays underneath everything; other states play over it and stop when the
-- state changes. A state with no animation configured falls back to idle and is logged once.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local NPCAnimator = {}

local LOG = "[NPCAnimator]"
local IDLE = "Idle"
local settings = Config.StaffAnimations
local animated = {} -- [model] = entry
local reportedMissing = {}

local function loadTracks(animator)
	local tracks = {}
	for state, spec in pairs(settings.States) do
		if spec.Id ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = spec.Id
			local ok, track = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			if ok then
				track.Priority = Enum.AnimationPriority[spec.Priority]
				track.Looped = spec.Looped
				tracks[state] = track
			else
				warn(LOG, "could not load the " .. state .. " animation: " .. tostring(track))
			end
		end
	end
	return tracks
end

local function apply(entry)
	local state = entry.model:GetAttribute(Attributes.StaffState)
	if state == entry.current then
		return
	end
	local previous = entry.current and entry.tracks[entry.current]
	if previous and entry.current ~= IDLE then
		previous:Stop(settings.FadeSeconds)
	end
	entry.current = state
	local track = state and entry.tracks[state]
	if track and state ~= IDLE then
		track:Play(settings.FadeSeconds)
		if state == "Walk" then
			track:AdjustSpeed(entry.humanoid.WalkSpeed / settings.WalkReferenceSpeed)
		end
	elseif state and not track and not reportedMissing[state] then
		reportedMissing[state] = true
		print(LOG, "no animation for staff state " .. state .. " (Config.StaffAnimations) -- idling instead")
	end
end

local function release(model)
	local entry = animated[model]
	if not entry then
		return
	end
	animated[model] = nil
	entry.connection:Disconnect()
	for _, track in pairs(entry.tracks) do
		track:Stop(0)
	end
end

local function claim(model)
	if animated[model] or not model:IsA("Model") then
		return
	end
	animated[model] = false -- claimed; loading
	task.spawn(function()
		local humanoid = model:WaitForChild("Humanoid", settings.CharacterWaitSeconds)
		local animator = humanoid and humanoid:WaitForChild("Animator", settings.CharacterWaitSeconds)
		if not animator or animated[model] ~= false then
			if animated[model] == false then
				animated[model] = nil
			end
			return
		end
		local entry = { model = model, humanoid = humanoid, tracks = loadTracks(animator) }
		if entry.tracks[IDLE] then
			entry.tracks[IDLE]:Play(0)
		end
		entry.connection = model:GetAttributeChangedSignal(Attributes.StaffState):Connect(function()
			apply(entry)
		end)
		animated[model] = entry
		apply(entry)
	end)
end

function NPCAnimator.start()
	CollectionService:GetInstanceAddedSignal(Tags.Staff):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Staff):Connect(function(model)
		if animated[model] == false then
			animated[model] = nil -- still loading; the loader sees this and gives up
		else
			release(model)
		end
	end)
	for _, model in ipairs(CollectionService:GetTagged(Tags.Staff)) do
		claim(model)
	end
end

return NPCAnimator
