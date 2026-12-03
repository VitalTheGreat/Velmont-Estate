-- Pure rank and zone rules over EstateData. No state and no services, so any service may use it
-- without depending on AccessService; AccessService is the only writer of each player's rank.
--
-- EstateData zone bounds, once filled from Studio, are { CFrame = CFrame, Size = Vector3 }.

local Shared = script.Parent
local EstateData = require(Shared:WaitForChild("EstateData"))
local Attributes = require(Shared:WaitForChild("Attributes"))

local Access = {}

-- EstateData.Ranks is ordered highest first; level counts up from the lowest.
local LEVEL = {}
for index, rank in ipairs(EstateData.Ranks) do
	LEVEL[rank] = #EstateData.Ranks - index + 1
end

function Access.isRank(rank)
	return LEVEL[rank] ~= nil
end

function Access.level(rank)
	return LEVEL[rank] or 0
end

-- True when `rank` meets `required`. An unknown requirement fails closed (Owner only).
function Access.allows(rank, required)
	local needed = LEVEL[required] or LEVEL[EstateData.Ranks[1]]
	return Access.level(rank) >= needed
end

-- The rank AccessService published for a player, or nil before it has.
function Access.rankOf(player)
	local rank = player:GetAttribute(Attributes.Rank)
	if LEVEL[rank] then
		return rank
	end
	return nil
end

function Access.playerAllows(player, required)
	local rank = Access.rankOf(player)
	return rank ~= nil and Access.allows(rank, required)
end

local function contains(bounds, position)
	local p = bounds.CFrame:PointToObjectSpace(position)
	local half = bounds.Size * 0.5
	return math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z
end

-- First zone (in EstateData order) whose bounds contain the position; zones without bounds yet
-- are skipped.
function Access.zoneAt(position)
	for _, zone in ipairs(EstateData.Zones) do
		if zone.Bounds and contains(zone.Bounds, position) then
			return zone
		end
	end
	return nil
end

function Access.zoneById(zoneId)
	for _, zone in ipairs(EstateData.Zones) do
		if zone.Id == zoneId then
			return zone
		end
	end
	return nil
end

return Access
