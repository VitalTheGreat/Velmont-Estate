-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again: it
-- rebuilds Workspace.ClayRange from scratch.
--
-- Lays out the clay range (design.md 4.1, 5.6) on the slope behind the manor, below the house and
-- facing away from it: five stands in a line across the slope, the High and Low trap houses at
-- either end throwing across and a little down the hill so their birds cross well in front of the
-- middle stand, and the scoring post behind the stands, its card facing the walk down from the
-- house. Every stand is at least ~35 studs from a flight line (closer, a clay sweeps wider than
-- the pattern in a single frame), and the flights clear the oaks further down.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local STAND_Z = 665
local STAND_XS = { 500, 530, 560, 590, 620 }
-- The High house is a tower that throws from well above head height; the Low house throws
-- from near the ground (the clay leaves from the middle of the tagged body). The stands sit ~7
-- studs uphill of the houses, so both throw steeper than Config's flat-ground angles: each bird
-- crosses about 17 studs above the stands and comes down ~3.4 s later, short of the oaks.
local HIGH_HOUSE = { at = Vector3.new(470, 0, 700), throw = Vector3.new(1, 0, 0.25), height = 12, elevation = 22 }
local LOW_HOUSE = { at = Vector3.new(650, 0, 700), throw = Vector3.new(-1, 0, 0.25), height = 6, elevation = 25 }
local POST_AT = Vector3.new(560, 0, 642)

local BRICK = Color3.fromRGB(122, 74, 58)
local SLATE = Color3.fromRGB(58, 62, 68)
local OAK = Color3.fromRGB(104, 78, 52)
local IRON = Color3.fromRGB(38, 38, 40)

local old = Workspace:FindFirstChild("ClayRange")
if old then
	old:Destroy()
end
local range = Instance.new("Model")
range.Name = "ClayRange"

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.FilterDescendantsInstances = { range }

-- The ground under (x, z), cast from just above the hill so distant backdrop meshes are ignored.
local function groundAt(x, z)
	local hit = Workspace:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -200, 0), groundParams)
	assert(hit, string.format("no ground at (%d, %d)", x, z))
	return hit.Position.Y
end

-- The highest ground under a footprint, so a piece sits level on the slope without floating.
local function highestUnder(center, halfX, halfZ)
	local top = -math.huge
	for _, dx in ipairs({ -halfX, 0, halfX }) do
		for _, dz in ipairs({ -halfZ, 0, halfZ }) do
			top = math.max(top, groundAt(center.X + dx, center.Z + dz))
		end
	end
	return top
end

local function part(parent, name, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function plaque(parent, face, text, pixelsPerStud)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud
	gui.LightInfluence = 1
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Garamond
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(226, 208, 170)
	label.Text = text
	label.Parent = gui
	gui.Parent = parent
end

-- Trap houses: a brick hut with a slate roof; the tagged body's front face is the throwing window.
local function trapHouse(name, house, settings)
	local model = Instance.new("Model")
	model.Name = name .. "House"
	model.Parent = range
	local size = Vector3.new(7, settings.height, 7)
	local floor = highestUnder(settings.at, 4, 4)
	local center = Vector3.new(settings.at.X, floor + size.Y * 0.5, settings.at.Z)
	local body =
		part(model, "TrapHouse", size, CFrame.lookAt(center, center + settings.throw.Unit), BRICK, Enum.Material.Brick)
	body:SetAttribute("House", house)
	body:SetAttribute("LaunchElevation", settings.elevation)
	CollectionService:AddTag(body, "TrapHouse")
	part(
		model,
		"Footing",
		Vector3.new(7.6, 3, 7.6),
		body.CFrame * CFrame.new(0, -size.Y * 0.5 - 1.2, 0),
		SLATE,
		Enum.Material.Slate
	)
	part(
		model,
		"Roof",
		Vector3.new(8.4, 0.6, 8.4),
		body.CFrame * CFrame.new(0, size.Y * 0.5 + 0.3, 0),
		SLATE,
		Enum.Material.Slate
	)
	local window = part(
		model,
		"Window",
		Vector3.new(3, 1.2, 0.1),
		body.CFrame * CFrame.new(0, 0, -size.Z * 0.5 - 0.05),
		IRON,
		Enum.Material.Metal
	)
	window.CanCollide = false
	window.CanQuery = false
	plaque(body, Enum.NormalId.Back, string.upper(house), 30)
	model.PrimaryPart = body
end

-- Stands: an oak platform, level on the slope, with its number on a marker facing the walk down.
local function stand(number, x)
	local model = Instance.new("Model")
	model.Name = "Stand" .. number
	model.Parent = range
	local at = Vector3.new(x, 0, STAND_Z)
	local top = highestUnder(at, 2.5, 2.5) + 0.4
	local deck = part(
		model,
		"ShootingStand",
		Vector3.new(5, 0.6, 5),
		CFrame.new(x, top - 0.3, STAND_Z),
		OAK,
		Enum.Material.WoodPlanks
	)
	deck:SetAttribute("Stand", number)
	CollectionService:AddTag(deck, "ShootingStand")
	local skirt =
		part(model, "Skirt", Vector3.new(4.8, 4, 4.8), CFrame.new(x, top - 2.6, STAND_Z), OAK, Enum.Material.Wood)
	skirt.CanCollide = false
	local marker = part(
		model,
		"Marker",
		Vector3.new(1.2, 2.4, 0.3),
		CFrame.new(x, top + 1.2, STAND_Z - 2.65),
		OAK,
		Enum.Material.Wood
	)
	marker.CanCollide = false
	plaque(marker, Enum.NormalId.Front, tostring(number), 40)
	model.PrimaryPart = deck
end

-- Scoring post: an oak-framed board on two posts behind the stands, card facing up the hill.
local function scoringPost()
	local model = Instance.new("Model")
	model.Name = "ScoringPost"
	model.Parent = range
	local floor = highestUnder(POST_AT, 4, 1)
	local center = Vector3.new(POST_AT.X, floor + 5.5, POST_AT.Z)
	local facing = CFrame.lookAt(center, center + Vector3.new(0, 0, -1))
	local board = part(model, "RangePost", Vector3.new(7, 6, 0.4), facing, IRON, Enum.Material.Wood)
	CollectionService:AddTag(board, "RangePost")
	for _, side in ipairs({ -3.8, 3.8 }) do
		part(model, "Leg", Vector3.new(0.5, 9, 0.5), facing * CFrame.new(side, -1.5, 0), OAK, Enum.Material.Wood)
	end
	part(model, "Cap", Vector3.new(8.4, 0.4, 0.8), facing * CFrame.new(0, 3.2, 0), OAK, Enum.Material.Wood)
	model.PrimaryPart = board
end

trapHouse("High", "High", HIGH_HOUSE)
trapHouse("Low", "Low", LOW_HOUSE)
for number, x in ipairs(STAND_XS) do
	stand(number, x)
end
scoringPost()
range.Parent = Workspace
print("[SetupRange] clay range laid out behind the manor; save the place to keep it")
