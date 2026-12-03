-- The estate map in the hall (design.md 5.7). Claims the EstateMap tag on this client. Navigation
-- is a drawn map you walk up to, not a minimap.
--
-- The drawing is a survey of the real grounds, made once on each client: one downward ray per
-- cell, inked by what it meets -- lawn, woods, water, paths, buildings -- with the names of places
-- written over. Stand close and the household appears on it: a mark for each member of staff where
-- they are now, and one for you, moving while you stay near.
--
-- The map is drawn on the tagged part's front face (or the face its MapFace attribute names),
-- with the far side of the grounds at the top: hang it facing back toward the drive.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local EstateMapController = {}

local LOG = "[EstateMapController]"
local settings = Config.Interface.Map
local colors = UITheme.Colors
local localPlayer = Players.LocalPlayer
local SURVEY_TOP = 1400
local SURVEY_DEPTH = 1600
local RAYS_PER_FRAME = 240
local MAX_BACKDROP_SKIPS = 4

local INK = {
	Lawn = colors.Paper,
	LawnLow = Color3.fromRGB(200, 188, 160),
	Woods = Color3.fromRGB(146, 146, 108),
	Water = Color3.fromRGB(148, 164, 168),
	Path = Color3.fromRGB(190, 174, 142),
	Built = Color3.fromRGB(104, 90, 74),
	Blank = Color3.fromRGB(208, 196, 170),
	Staff = Color3.fromRGB(136, 50, 38),
	You = colors.BrassDark,
}

local PATH_MATERIALS = {
	[Enum.Material.Concrete] = true,
	[Enum.Material.Pavement] = true,
	[Enum.Material.Cobblestone] = true,
	[Enum.Material.Pebble] = true,
	[Enum.Material.Asphalt] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Sand] = true,
}
local LAWN_MATERIALS = {
	[Enum.Material.Grass] = true,
	[Enum.Material.LeafyGrass] = true,
	[Enum.Material.Mud] = true,
}

local maps = {} -- [part] = { gui, ground, overlay, layout, marks = { [staff model or "you"] = dot } }

local function nameHas(instance, words)
	local name = string.lower(instance.Name)
	for _, word in ipairs(words) do
		if string.find(name, word, 1, true) then
			return true
		end
	end
	return false
end

-- What lies at (x, z) seen from above, ignoring distant backdrop scenery too tall to be ground.
local function survey(x, z, params, skipped)
	local hit = Workspace:Raycast(Vector3.new(x, SURVEY_TOP, z), Vector3.new(0, -SURVEY_DEPTH, 0), params)
	if not hit then
		return "Blank", 0
	end
	local instance = hit.Instance
	if instance ~= Workspace.Terrain and instance.Size.Y > 150 and #skipped < MAX_BACKDROP_SKIPS then
		table.insert(skipped, instance)
		params.FilterDescendantsInstances = skipped
		return survey(x, z, params, skipped)
	end
	if hit.Material == Enum.Material.Water or nameHas(instance, { "water", "lake", "pond", "river" }) then
		return "Water", hit.Position.Y
	end
	if instance ~= Workspace.Terrain and hit.Material == Enum.Material.Glass then
		return "Water", hit.Position.Y
	end
	if nameHas(instance, { "leaf", "leaves", "tree", "pine", "oak", "hedge", "bush" }) then
		return "Woods", hit.Position.Y
	end
	if LAWN_MATERIALS[hit.Material] then
		return "Lawn", hit.Position.Y
	end
	if PATH_MATERIALS[hit.Material] then
		return "Path", hit.Position.Y
	end
	return "Built", hit.Position.Y
end

-- The map's frame: which face, how big it is, and how a world (X, Z) lands on it (0..1 across,
-- 0..1 down). The far side of the grounds (+Z) is at the top and +X on the left, as seen by
-- someone facing +Z.
local function layoutOf(part)
	local faceName = part:GetAttribute(Attributes.MapFace)
	local face = Enum.NormalId.Front
	if type(faceName) == "string" then
		for _, item in ipairs(Enum.NormalId:GetEnumItems()) do
			if item.Name == faceName then
				face = item
			end
		end
	end
	local size = part.Size
	local width, height = size.X, size.Y
	if face == Enum.NormalId.Left or face == Enum.NormalId.Right then
		width = size.Z
	elseif face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then
		height = size.Z
	end
	local spanX = settings.Span
	local spanZ = spanX * height / width
	local center = settings.Center
	local layout = { face = face, across = settings.CellsAcross }
	layout.down = math.max(1, math.floor(settings.CellsAcross * height / width + 0.5))
	function layout.toMap(x, z)
		return (center.X + spanX * 0.5 - x) / spanX, (center.Y + spanZ * 0.5 - z) / spanZ
	end
	function layout.toWorld(u, v)
		return center.X + spanX * 0.5 - u * spanX, center.Y + spanZ * 0.5 - v * spanZ
	end
	return layout
end

local function inkFor(kind, y)
	if kind == "Lawn" then
		return INK.LawnLow:Lerp(INK.Lawn, math.clamp((y - 800) / 110, 0, 1))
	end
	return INK[kind]
end

-- Surveys the grounds row by row and lays each row down as runs of one ink, so a row of sixty
-- cells is a handful of frames.
local function draw(part, entry)
	local layout = entry.layout
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skipped = {}
	local rays = 0
	for row = 0, layout.down - 1 do
		local runStart, runInk = 0, nil
		local function closeRun(stop)
			if runInk then
				local cell = Instance.new("Frame")
				cell.BorderSizePixel = 0
				cell.BackgroundColor3 = runInk
				cell.Position = UDim2.fromScale(runStart / layout.across, row / layout.down)
				cell.Size = UDim2.fromScale((stop - runStart) / layout.across, 1 / layout.down + 0.002)
				cell.Parent = entry.ground
			end
		end
		for column = 0, layout.across - 1 do
			local x, z = layout.toWorld((column + 0.5) / layout.across, (row + 0.5) / layout.down)
			local kind, y = survey(x, z, params, skipped)
			local ink = inkFor(kind, y)
			if ink ~= runInk then
				closeRun(column)
				runStart, runInk = column, ink
			end
			rays = rays + 1
			if rays % RAYS_PER_FRAME == 0 then
				task.wait()
			end
		end
		closeRun(layout.across)
		if not part.Parent then
			return
		end
	end
end

local function writeLabel(parent, text, u, v, size, color)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(u, v)
	label.Size = UDim2.fromScale(0.4, 0.06)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Font
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeColor3 = colors.Paper
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.ZIndex = 3
	label.Parent = parent
	return label
end

local function claim(part)
	if not part:IsA("BasePart") or maps[part] then
		return
	end
	local layout = layoutOf(part)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "EstateMap"
	gui.Face = layout.face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = settings.PixelsPerStud
	gui.LightInfluence = 0.8
	gui.Parent = part

	local sheet = Instance.new("Frame")
	sheet.Name = "Sheet"
	sheet.Size = UDim2.fromScale(1, 1)
	sheet.BackgroundColor3 = INK.Blank
	sheet.BorderSizePixel = 0
	sheet.ClipsDescendants = true
	sheet.Parent = gui
	local border = Instance.new("UIStroke")
	border.Color = colors.Ink
	border.Thickness = 3
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = sheet
	local ground = Instance.new("Frame")
	ground.Name = "Ground"
	ground.Size = UDim2.fromScale(1, 1)
	ground.BackgroundTransparency = 1
	ground.Parent = sheet
	local overlay = Instance.new("Frame")
	overlay.Name = "Marks"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.ZIndex = 4
	overlay.Parent = sheet

	for _, place in ipairs(settings.Labels) do
		local u, v = layout.toMap(place.Position.X, place.Position.Z)
		if u > 0 and u < 1 and v > 0 and v < 1 then
			writeLabel(sheet, place.Text, u, v, 28, colors.Ink)
		end
	end
	writeLabel(sheet, "VELMONT ESTATE", 0.22, 0.95, 30, colors.Ink)

	local entry = { gui = gui, ground = ground, overlay = overlay, layout = layout, marks = {} }
	maps[part] = entry
	task.spawn(draw, part, entry)
end

local function release(part)
	local entry = maps[part]
	if entry then
		maps[part] = nil
		entry.gui:Destroy()
	end
end

local function mark(entry, key, text, color)
	local existing = entry.marks[key]
	if existing then
		return existing
	end
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(16, 16)
	dot.BackgroundColor3 = color
	dot.BorderSizePixel = 0
	dot.ZIndex = 5
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = dot
	local label = Instance.new("TextLabel")
	label.Position = UDim2.new(1, 4, 0.5, -14)
	label.Size = UDim2.fromOffset(160, 28)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Font
	label.TextSize = 26
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = color
	label.TextStrokeColor3 = colors.Paper
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.ZIndex = 5
	label.Parent = dot
	dot.Parent = entry.overlay
	entry.marks[key] = dot
	return dot
end

local function place(entry, dot, position)
	local u, v = entry.layout.toMap(position.X, position.Z)
	dot.Visible = u >= 0 and u <= 1 and v >= 0 and v <= 1
	dot.Position = UDim2.fromScale(u, v)
end

local function clearMarks(entry)
	for key, dot in pairs(entry.marks) do
		dot:Destroy()
		entry.marks[key] = nil
	end
end

local function refresh()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for part, entry in pairs(maps) do
		local near = root ~= nil and (root.Position - part.Position).Magnitude <= settings.ActiveDistance
		if not near then
			clearMarks(entry)
		else
			local seen = {}
			for _, staff in ipairs(CollectionService:GetTagged(Tags.Staff)) do
				if staff:IsA("Model") and staff.Parent then
					local name = staff:GetAttribute(Attributes.StaffId) or staff.Name
					place(entry, mark(entry, staff, tostring(name), INK.Staff), staff:GetPivot().Position)
					seen[staff] = true
				end
			end
			place(entry, mark(entry, "you", "You", INK.You), root.Position)
			seen.you = true
			for key, dot in pairs(entry.marks) do
				if not seen[key] then
					dot:Destroy()
					entry.marks[key] = nil
				end
			end
		end
	end
end

function EstateMapController.start()
	CollectionService:GetInstanceAddedSignal(Tags.EstateMap):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.EstateMap):Connect(release)
	local existing = CollectionService:GetTagged(Tags.EstateMap)
	for _, part in ipairs(existing) do
		claim(part)
	end
	if #existing == 0 then
		print(LOG, "waiting for a part tagged " .. Tags.EstateMap)
	end
	task.spawn(function()
		while true do
			task.wait(settings.UpdateSeconds)
			if next(maps) then
				refresh()
			end
		end
	end)
end

return EstateMapController
