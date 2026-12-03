-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Tags the manor's lamps EstateLight so LightingService can put them out at night (design.md 5.8),
-- and sets each one's Room: its light group, which Config.LightsOut closes in order. A lamp is a
-- part carrying a light, under a ceiling, inside the manor's footprint. Until the zones have real
-- bounds the rooms are the manor's wings and floors, cut at the walls measured in Studio.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local MANOR_MIN = Vector3.new(220, 780, 230)
local MANOR_MAX = Vector3.new(720, 980, 530)
local UPSTAIRS_FLOOR = 931 -- the landing is at 933.3; the hall ceiling at 930.3
local CELLAR_BELOW = 850 -- the cellar floor is near 790, the ground floor at 905.6

local function roomAt(position)
	if position.Y < CELLAR_BELOW then
		return "Cellar"
	elseif position.Y >= UPSTAIRS_FLOOR then
		return "Upstairs"
	elseif position.X < 330 then
		return "WestWing" -- the drawing room and the library
	elseif position.X < 470 then
		return "Centre"
	elseif position.X < 540 then
		return "EntranceHall"
	end
	return "EastWing"
end

local function inside(position)
	return position.X > MANOR_MIN.X
		and position.X < MANOR_MAX.X
		and position.Y > MANOR_MIN.Y
		and position.Y < MANOR_MAX.Y
		and position.Z > MANOR_MIN.Z
		and position.Z < MANOR_MAX.Z
end

local function isVehicle(part)
	local model = part:FindFirstAncestorWhichIsA("Model")
	while model and model ~= Workspace do -- Workspace is itself a Model
		if model:FindFirstChildWhichIsA("VehicleSeat", true) then
			return true
		end
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return false
end

for _, part in ipairs(CollectionService:GetTagged("EstateLight")) do
	CollectionService:RemoveTag(part, "EstateLight")
end

local params = RaycastParams.new()
local counts = {}
local seen = {}
for _, light in ipairs(Workspace:GetDescendants()) do
	if light:IsA("Light") then
		local part = light.Parent
		if part and part:IsA("Attachment") then
			part = part.Parent
		end
		if part and part:IsA("BasePart") and not seen[part] and inside(part.Position) and not isVehicle(part) then
			seen[part] = true
			params.FilterDescendantsInstances = { part.Parent }
			local ceiling = Workspace:Raycast(part.Position + Vector3.new(0, 0.5, 0), Vector3.new(0, 30, 0), params)
			if ceiling then
				local room = roomAt(part.Position)
				part:SetAttribute("Room", room)
				CollectionService:AddTag(part, "EstateLight")
				counts[room] = (counts[room] or 0) + 1
			end
		end
	end
end

local summary = {}
for room, count in pairs(counts) do
	table.insert(summary, room .. " " .. count)
end
table.sort(summary)
print("[SetupLights] tagged " .. table.concat(summary, ", "))
