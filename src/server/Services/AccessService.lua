-- Authoritative answer to "may this player do this here" (design.md 5.1).
--
-- Decides each player's rank on join and publishes it, with the zone they stand in, as server-set
-- player attributes. Other services read those through the shared Access module instead of
-- requiring this one. Private by default: a player who would only be a Visitor is turned away
-- unless Config.Access.OpenToVisitors is set.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared:WaitForChild("Access"))
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local EstateData = require(Shared:WaitForChild("EstateData"))

local AccessService = {}

local LOG = "[AccessService]"
local settings = Config.Access
local warnedOutside = {}

local function isOwner(player)
	if game.CreatorId == 0 then
		return false
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	-- Group-owned place: the group's top rank is the Owner.
	local ok, groupRank = pcall(function()
		return player:GetRankInGroup(game.CreatorId)
	end)
	return ok and groupRank == settings.GroupOwnerRank
end

local function resolveRank(player)
	if isOwner(player) then
		return "Owner"
	end
	if settings.ResidentUserIds[player.UserId] then
		return "Resident"
	end
	if settings.GuestUserIds[player.UserId] then
		return "Guest"
	end
	if RunService:IsStudio() and Access.isRank(settings.StudioFallbackRank) then
		return settings.StudioFallbackRank
	end
	return "Visitor"
end

local function onPlayerAdded(player)
	local rank = resolveRank(player)
	if rank == "Visitor" and not settings.OpenToVisitors then
		print(LOG, player.Name .. " turned away: the estate is private and they hold no rank")
		player:Kick(settings.TurnedAwayMessage)
		return
	end
	player:SetAttribute(Attributes.Rank, rank)
	print(LOG, player.Name .. " admitted as " .. rank)
end

-- Zone membership is published, not enforced: doors gate entry. A player standing somewhere above
-- their rank is logged once per entry, which also catches badly drawn bounds.
local function updateZones()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local rank = Access.rankOf(player)
		if root and rank then
			local zone = Access.zoneAt(root.Position)
			local zoneId = zone and zone.Id or nil
			if player:GetAttribute(Attributes.Zone) ~= zoneId then
				player:SetAttribute(Attributes.Zone, zoneId)
			end
			if zone and not Access.allows(rank, zone.MinRank) then
				if warnedOutside[player] ~= zoneId then
					warnedOutside[player] = zoneId
					warn(
						LOG,
						string.format("%s (%s) is in %s, which requires %s", player.Name, rank, zoneId, zone.MinRank)
					)
				end
			else
				warnedOutside[player] = nil
			end
		end
	end
end

function AccessService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		warnedOutside[player] = nil
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	local bounded = 0
	for _, zone in ipairs(EstateData.Zones) do
		if zone.Bounds then
			bounded = bounded + 1
		end
	end
	if bounded == 0 then
		print(LOG, "waiting for zone bounds in EstateData -- zone tracking is idle until they are filled")
	end

	task.spawn(function()
		while true do
			updateZones()
			task.wait(settings.ZonePollSeconds)
		end
	end)

	print(
		LOG,
		string.format(
			"started -- %d/%d zones bounded; estate is %s",
			bounded,
			#EstateData.Zones,
			settings.OpenToVisitors and "open to visitors" or "private"
		)
	)
end

return AccessService
