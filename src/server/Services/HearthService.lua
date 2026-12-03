-- Fireplaces (design.md 5.8). Claims Hearth: a part lying in the grate. Each gets a prompt --
-- strike a match to light it, then add logs to keep it going -- and the fire burns down on the
-- one clock until it goes out.
--
-- The server keeps only when each fire goes out (BurnsUntil, an estate hour, on the hearth part)
-- and publishes HearthChanged when one is lit or burns out. Flames, light, flicker, crackle and
-- the smoke from the chimney are drawn by each client from that one attribute (HearthController),
-- so a fire burning down costs no network traffic.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local HearthService = {}

local LOG = "[HearthService]"
local ACTION_ID = "Hearth"
local settings = Config.Hearth

local prompts = {} -- [hearth] = ProximityPrompt
local lit = {} -- [hearth] = true while burning

local function nameOf(hearth)
	return hearth:GetAttribute(Attributes.DisplayName) or "Fireplace"
end

local function burnsUntil(hearth)
	return hearth:GetAttribute(Attributes.HearthBurnsUntil)
end

local function refreshPrompt(hearth)
	local prompt = prompts[hearth]
	if not prompt then
		return
	end
	if lit[hearth] then
		prompt.ActionText = settings.LogText
		prompt.HoldDuration = settings.LogHoldSeconds
	else
		prompt.ActionText = settings.LightText
		prompt.HoldDuration = settings.LightHoldSeconds
	end
end

local function setLit(hearth, isLit, player)
	if (lit[hearth] == true) == isLit then
		return
	end
	lit[hearth] = isLit or nil
	if not isLit then
		hearth:SetAttribute(Attributes.HearthBurnsUntil, nil)
	end
	refreshPrompt(hearth)
	print(LOG, string.format("%s %s", nameOf(hearth), isLit and "lit" or "has burned out"))
	Bus.publish(Bus.Topics.HearthChanged, hearth, isLit, player)
end

local function tend(player, hearth)
	local now = Clock.totalHours()
	if not now then
		return
	end
	local untilHours = burnsUntil(hearth)
	if lit[hearth] and untilHours then
		local fed = math.min(untilHours + settings.LogHours, now + settings.MaxHours)
		hearth:SetAttribute(Attributes.HearthBurnsUntil, fed)
		print(LOG, string.format("%s added a log to %s", player.Name, nameOf(hearth)))
	else
		hearth:SetAttribute(Attributes.HearthBurnsUntil, now + settings.BurnHours)
		setLit(hearth, true, player)
	end
end

local function claim(hearth)
	if not hearth:IsA("BasePart") or prompts[hearth] then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HearthPrompt"
	prompt.ObjectText = nameOf(hearth)
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(Attributes.ActionId, ACTION_ID)
	prompt:SetAttribute(Attributes.RequiredRank, settings.RequiredRank)
	prompt.Parent = hearth
	prompts[hearth] = prompt
	-- A hearth arriving already burning (a re-claim) keeps its fire if there is time left on it.
	local now = Clock.totalHours()
	local untilHours = burnsUntil(hearth)
	if now and untilHours and untilHours > now then
		lit[hearth] = true
	else
		hearth:SetAttribute(Attributes.HearthBurnsUntil, nil)
	end
	refreshPrompt(hearth)
end

local function release(hearth)
	if prompts[hearth] then
		prompts[hearth]:Destroy()
	end
	prompts[hearth] = nil
	lit[hearth] = nil
end

function HearthService.start()
	CollectionService:GetInstanceAddedSignal(Tags.Hearth):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Hearth):Connect(release)
	for _, hearth in ipairs(CollectionService:GetTagged(Tags.Hearth)) do
		claim(hearth)
	end
	Bus.subscribe(Bus.Topics.InteractionValidated, function(player, prompt, actionId)
		if actionId ~= ACTION_ID then
			return
		end
		local hearth = prompt.Parent
		if hearth and prompts[hearth] == prompt then
			tend(player, hearth)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(settings.CheckSeconds)
			local now = Clock.totalHours()
			if now then
				for hearth in pairs(lit) do
					local untilHours = burnsUntil(hearth)
					if not untilHours or now >= untilHours then
						setLit(hearth, false)
					end
				end
			end
		end
	end)
	local count = #CollectionService:GetTagged(Tags.Hearth)
	if count == 0 then
		print(LOG, "waiting for parts tagged EstateHearth")
	end
	print(LOG, string.format("started -- %d hearths laid and cold", count))
end

return HearthService
