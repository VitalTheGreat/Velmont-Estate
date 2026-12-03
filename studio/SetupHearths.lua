-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Lays the manor's three fireplaces for HearthService (design.md 5.8): an invisible part in each
-- grate, front face toward the room (tagged EstateHearth), and a chimney part on the roof straight
-- above it where the smoke rises (tagged EstateChimney, same HearthId).

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local HEARTHS = {
	-- id, name on the prompt, where the logs lie, the way the fireplace faces
	{ "DrawingRoom", "Drawing room fire", Vector3.new(304.0, 906.6, 360.8), Vector3.new(-1, 0, -1) },
	{ "Library", "Library fire", Vector3.new(259.9, 906.6, 477.2), Vector3.new(1, 0, 0) },
	{ "Cellar", "Cellar fire", Vector3.new(296.9, 794.4, 412.0), Vector3.new(0, 0, -1) },
}
local SMOKE_ABOVE_ROOF = 4

local old = Workspace:FindFirstChild("Hearths")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "Hearths"
folder.Parent = Workspace

local function marker(name, cframe, size)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = folder
	return part
end

local skyParams = RaycastParams.new()
skyParams.FilterDescendantsInstances = { folder }
for _, entry in ipairs(HEARTHS) do
	local id, name, at, faces = entry[1], entry[2], entry[3], entry[4]
	local hearth = marker(id .. "Hearth", CFrame.lookAt(at, at + faces.Unit), Vector3.new(2, 1, 2))
	hearth:SetAttribute("HearthId", id)
	hearth:SetAttribute("DisplayName", name)
	CollectionService:AddTag(hearth, "EstateHearth")

	local roof = Workspace:Raycast(Vector3.new(at.X, at.Y + 600, at.Z), Vector3.new(0, -590, 0), skyParams)
	local top = roof and roof.Position or at + Vector3.new(0, 60, 0)
	local chimney = marker(id .. "Chimney", CFrame.new(top + Vector3.new(0, SMOKE_ABOVE_ROOF, 0)), Vector3.new(2, 1, 2))
	chimney:SetAttribute("HearthId", id)
	CollectionService:AddTag(chimney, "EstateChimney")
	print(string.format("[SetupHearths] %s: grate at %s, smoke at y %.0f", id, tostring(at), top.Y + SMOKE_ABOVE_ROOF))
end
