-- The single validator for every ProximityPrompt (design.md 5.1).
--
-- A client only reports that a prompt fired. Before anything acts on it the server re-checks:
-- a living character, the prompt enabled and in Workspace, distance (MaxActivationDistance plus a
-- small latency tolerance), line of sight when the prompt asks for it, rank (the prompt's
-- RequiredRank attribute), and a per-player cooldown. Prompts that pass are published on the Bus
-- as InteractionValidated; feature services subscribe there and never to prompts directly.
--
-- Covers every prompt in the place, including ones added later, through ProximityPromptService.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared:WaitForChild("Access"))
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))

local InteractionService = {}

local LOG = "[InteractionService]"
local settings = Config.Interaction
local lastTrigger = {} -- [player] = { [prompt] = os.clock() }

local function promptWorldPosition(prompt)
	local parent = prompt.Parent
	if parent == nil then
		return nil, nil
	end
	if parent:IsA("Attachment") then
		return parent.WorldPosition, parent.Parent
	end
	if parent:IsA("BasePart") then
		return parent.Position, parent
	end
	if parent:IsA("Model") then
		return parent:GetPivot().Position, parent
	end
	return nil, nil
end

local function hasLineOfSight(character, from, to, target)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(from, to - from, params)
	if result == nil or target == nil then
		return result == nil
	end
	local targetModel = target:IsA("Model") and target or target:FindFirstAncestorOfClass("Model")
	return result.Instance == target or (targetModel ~= nil and result.Instance:IsDescendantOf(targetModel))
end

local function validate(player, prompt)
	if not prompt.Enabled or not prompt:IsDescendantOf(Workspace) then
		return false, "prompt disabled or outside Workspace"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return false, "no living character"
	end

	local position, target = promptWorldPosition(prompt)
	if not position then
		return false, "prompt has no world position"
	end
	local distance = (root.Position - position).Magnitude
	if distance > prompt.MaxActivationDistance + settings.DistanceTolerance then
		return false, string.format("too far (%.1f studs)", distance)
	end

	if prompt.RequiresLineOfSight then
		local head = character:FindFirstChild("Head")
		if not hasLineOfSight(character, head and head.Position or root.Position, position, target) then
			return false, "no line of sight"
		end
	end

	local rank = Access.rankOf(player)
	if rank == nil then
		return false, "no rank yet"
	end
	local required = prompt:GetAttribute(Attributes.RequiredRank)
	if required ~= nil and not Access.allows(rank, required) then
		return false, string.format("rank %s below %s", rank, tostring(required))
	end

	local history = lastTrigger[player]
	if not history then
		history = setmetatable({}, { __mode = "k" })
		lastTrigger[player] = history
	end
	local now = os.clock()
	if history[prompt] and now - history[prompt] < settings.CooldownSeconds then
		return false, nil -- cooldown; silent
	end
	history[prompt] = now
	return true, nil
end

local function onPromptTriggered(prompt, player)
	local ok, reason = validate(player, prompt)
	if not ok then
		if reason then
			print(LOG, string.format("denied %s at %s: %s", player.Name, prompt:GetFullName(), reason))
		end
		return
	end
	local actionId = prompt:GetAttribute(Attributes.ActionId)
	if type(actionId) ~= "string" or actionId == "" then
		actionId = prompt.Name
	end
	Bus.publish(Bus.Topics.InteractionValidated, player, prompt, actionId)
end

function InteractionService.start()
	ProximityPromptService.PromptTriggered:Connect(onPromptTriggered)
	Players.PlayerRemoving:Connect(function(player)
		lastTrigger[player] = nil
	end)
	print(LOG, "started -- validating every ProximityPrompt, including ones added later")
end

return InteractionService
