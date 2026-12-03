-- Shared state of the clay range between SkeetService, DiscService and ShotgunService, so none
-- requires another. Server-side only.

local Config = require(script.Parent:WaitForChild("Config"))

local RangeState = {}

RangeState.houses = {} -- [houseName] = TrapHouse part (written by SkeetService)
RangeState.clays = {} -- [clayId] = { part, origin, velocity, launchTime, state } (DiscService)
RangeState.shooter = nil -- the Player shooting the current round (SkeetService)
RangeState.stand = nil -- the ShootingStand part they shoot from now (SkeetService)
RangeState.gunTemplate = nil -- a Tool tagged ShotgunTemplate, if the place has one (ShotgunService)

-- Whether `character` is standing on `stand`: within StandRadius of its centre on the flat and
-- StandHeight of it vertically.
function RangeState.onStand(character, stand)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not stand then
		return false
	end
	local offset = root.Position - stand.Position
	local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
	return flat <= Config.Range.StandRadius and math.abs(offset.Y) <= Config.Range.StandHeight
end

return RangeState
