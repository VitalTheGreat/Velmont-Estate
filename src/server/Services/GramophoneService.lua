-- The gramophone (design.md 5.8). Claims Gramophone: a model in the drawing room. Its prompt opens
-- the record cupboard on the client; the client may then ask to play a record or lift the needle
-- (GramophonePlay, GramophoneStop), and the server checks the player is at the gramophone, of
-- rank, and that the record has a pressing before it changes anything.
--
-- What is playing is two attributes on the model -- the record and the server time it started --
-- so every client hears the same groove at the same moment, including anyone who walks in halfway
-- through. The record part (Turntable attribute) shows only while there is one on.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared:WaitForChild("Access"))
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Records = require(Shared:WaitForChild("Records"))
local Tags = require(Shared:WaitForChild("Tags"))

local GramophoneService = {}

local LOG = "[GramophoneService]"
local ACTION_ID = "Gramophone"
local settings = Config.Gramophone

local gramophones = {} -- [model] = { prompt, disc, length }

local function turntableOf(model)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") and part:GetAttribute(Attributes.Turntable) then
			return part
		end
	end
	return nil
end

local function nearest(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bestDistance
	for model in pairs(gramophones) do
		local distance = (model:GetPivot().Position - root.Position).Magnitude
		if distance <= settings.ReachDistance and (not bestDistance or distance < bestDistance) then
			best, bestDistance = model, distance
		end
	end
	return best
end

local function setPlaying(model, record)
	local entry = gramophones[model]
	model:SetAttribute(Attributes.GramophoneRecord, record and record.Id or nil)
	model:SetAttribute(Attributes.GramophoneStartedAt, record and Workspace:GetServerTimeNow() or nil)
	entry.length = nil
	if entry.disc then
		entry.disc.Transparency = record and 0 or 1
	end
	if record then
		-- The length is known only once the sound has loaded; until then the record plays on.
		local probe = Instance.new("Sound")
		probe.SoundId = record.SoundId
		probe.Volume = 0
		probe.Parent = model
		task.spawn(function()
			if not probe.IsLoaded then
				probe.Loaded:Wait()
			end
			if model:GetAttribute(Attributes.GramophoneRecord) == record.Id then
				entry.length = probe.TimeLength
			end
			probe:Destroy()
		end)
		task.delay(10, function()
			if probe.Parent then
				probe:Destroy()
			end
		end)
	end
end

local function play(player, id)
	local model = nearest(player)
	if not model or not Access.playerAllows(player, settings.RequiredRank) then
		return false, "Not from here."
	end
	local record = type(id) == "string" and Records.find(id)
	if not record then
		return false, "There is no such record."
	end
	if record.SoundId == "" then
		return false, "That one has no pressing yet."
	end
	setPlaying(model, record)
	print(LOG, string.format("%s put on %s", player.Name, record.Title))
	return true
end

local function stop(player)
	local model = nearest(player)
	if not model or not Access.playerAllows(player, settings.RequiredRank) then
		return false
	end
	if model:GetAttribute(Attributes.GramophoneRecord) then
		setPlaying(model, nil)
		print(LOG, player.Name .. " lifted the needle")
	end
	return true
end

local function claim(model)
	if not model:IsA("Model") or gramophones[model] then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GramophonePrompt"
	prompt.ObjectText = settings.ObjectText
	prompt.ActionText = settings.ActionText
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(Attributes.ActionId, ACTION_ID)
	prompt:SetAttribute(Attributes.RequiredRank, settings.RequiredRank)
	prompt.Parent = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	gramophones[model] = { prompt = prompt, disc = turntableOf(model) }
	setPlaying(model, nil)
end

local function release(model)
	local entry = gramophones[model]
	if entry then
		entry.prompt:Destroy()
	end
	gramophones[model] = nil
end

function GramophoneService.start()
	CollectionService:GetInstanceAddedSignal(Tags.Gramophone):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Gramophone):Connect(release)
	for _, model in ipairs(CollectionService:GetTagged(Tags.Gramophone)) do
		claim(model)
	end
	Net.declarePush("GramophoneOpen")
	Net.handle("GramophonePlay", play)
	Net.handle("GramophoneStop", stop)
	Bus.subscribe(Bus.Topics.InteractionValidated, function(player, prompt, actionId)
		if actionId ~= ACTION_ID then
			return
		end
		for model, entry in pairs(gramophones) do
			if entry.prompt == prompt then
				Net.push("GramophoneOpen", player, model)
			end
		end
	end)
	-- The needle lifts itself at the end of the record.
	task.spawn(function()
		while true do
			task.wait(settings.CheckSeconds)
			local now = Workspace:GetServerTimeNow()
			for model, entry in pairs(gramophones) do
				local started = model:GetAttribute(Attributes.GramophoneStartedAt)
				if entry.length and entry.length > 0 and started and now - started >= entry.length then
					setPlaying(model, nil)
				end
			end
		end
	end)
	local count = 0
	for _, record in ipairs(Records.All) do
		if record.SoundId ~= "" then
			count = count + 1
		end
	end
	if count == 0 then
		print(LOG, "no record has a SoundId yet (Records.lua) -- the sleeves can be browsed but not played")
	end
	if next(gramophones) == nil then
		print(LOG, "waiting for a model tagged EstateGramophone")
	end
	print(LOG, string.format("started -- %d of %d records can be played", count, #Records.All))
end

return GramophoneService
