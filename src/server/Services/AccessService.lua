-- Authoritative answer to "may this player do this here". Every zone, door and interaction checks
-- in with this service rather than deciding rank on its own. See docs/design.md section 5.1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EstateData = require(Shared:WaitForChild("EstateData"))

local AccessService = {}

-- userId -> rank name. Owner is set from game.CreatorId; residents are a small fixed allowlist
-- for now. TODO: move the resident list to a DataStore-backed whitelist once guests are invited.
local RESIDENT_USER_IDS = {}

local RANK_ORDER = {}
for index, rank in ipairs(EstateData.Ranks) do
	RANK_ORDER[rank] = index
end

local function isOwner(player)
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	-- Group-owned place: treat the group's Owner role as Owner rank.
	local success, role = pcall(function()
		return player:GetRoleInGroup(game.CreatorId)
	end)
	return success and role == "Owner"
end

function AccessService.getRank(player)
	if isOwner(player) then
		return "Owner"
	end
	if RESIDENT_USER_IDS[player.UserId] then
		return "Resident"
	end
	return "Guest"
end

-- True if the player's rank is at least as high as `minRank` (lower index = higher rank).
function AccessService.atLeast(player, minRank)
	local playerRank = AccessService.getRank(player)
	local playerIndex = RANK_ORDER[playerRank]
	local requiredIndex = RANK_ORDER[minRank]
	if not playerIndex or not requiredIndex then
		return false
	end
	return playerIndex <= requiredIndex
end

function AccessService.canEnterZone(player, zoneId)
	for _, zone in ipairs(EstateData.Zones) do
		if zone.Id == zoneId then
			return AccessService.atLeast(player, zone.MinRank)
		end
	end
	return false
end

function AccessService.start()
	print("[AccessService] ready")
end

return AccessService
