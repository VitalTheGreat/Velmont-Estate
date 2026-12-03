-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Lays the guest book open on the entrance hall's console table (the end away from the post) and
-- hangs three portrait frames on the gallery landing's west wall, between the pilasters
-- (design.md 5.8). The book's cover is tagged GuestBook; each canvas is tagged GalleryFrame with
-- its Frame number; Frame 1 (by the palm) shows the newest signatory.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local TABLE_TOP = Vector3.new(535.4, 908.46, 368.4)
local GALLERY_WALL_X = 501.93
local GALLERY_FLOOR = 933.28
local FRAME_Z = { 384.2, 380.8, 377.4 } -- the panel between the column (z ~376) and the palm

local GILT = Color3.fromRGB(176, 140, 70)
local LEATHER = Color3.fromRGB(92, 30, 28)
local PAGE = Color3.fromRGB(236, 226, 204)

local old = Workspace:FindFirstChild("GuestBook")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "GuestBook"

local function part(name, size, cframe, color, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- The book, open, its spine across the table and its pages toward the room (-x).
local book = Instance.new("Model")
book.Name = "Book"
local at = CFrame.new(TABLE_TOP) * CFrame.Angles(0, math.rad(90), 0)
local cover =
	part("Cover", Vector3.new(1.9, 0.06, 1.3), at * CFrame.new(0, 0.03, 0), LEATHER, Enum.Material.Fabric, book)
for side = -1, 1, 2 do
	part(
		"Pages",
		Vector3.new(0.88, 0.1, 1.2),
		at * CFrame.new(side * 0.46, 0.11, 0) * CFrame.Angles(0, 0, math.rad(side * -3)),
		PAGE,
		Enum.Material.SmoothPlastic,
		book
	)
end
part(
	"Pen",
	Vector3.new(0.05, 0.05, 0.7),
	at * CFrame.new(-0.46, 0.18, 0.1) * CFrame.Angles(0, math.rad(20), 0),
	Color3.fromRGB(20, 20, 22),
	Enum.Material.Metal,
	book
)
book.PrimaryPart = cover
book.Parent = folder
CollectionService:AddTag(cover, "GuestBook")

-- The portraits, gilt frames with a canvas set in each; the canvas faces the landing (+x).
for index, z in ipairs(FRAME_Z) do
	local centre = Vector3.new(GALLERY_WALL_X, GALLERY_FLOOR + 6.2, z)
	local facing = CFrame.lookAt(centre, centre + Vector3.xAxis)
	local frame = part(
		"Frame" .. index,
		Vector3.new(3, 3.8, 0.2),
		facing * CFrame.new(0, 0, -0.1),
		GILT,
		Enum.Material.Metal,
		folder
	)
	frame.CastShadow = false
	local canvas = part(
		"Portrait" .. index,
		Vector3.new(2.55, 3.35, 0.05),
		facing * CFrame.new(0, 0, -0.22),
		Color3.fromRGB(46, 38, 30),
		Enum.Material.Fabric,
		folder
	)
	canvas.CanCollide = false
	canvas:SetAttribute("Frame", index)
	CollectionService:AddTag(canvas, "GalleryFrame")
end

folder.Parent = Workspace
print("[SetupGuestBook] the book is on the hall table and three frames hang on the gallery landing")
