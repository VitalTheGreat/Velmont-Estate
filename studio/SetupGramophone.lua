-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Builds a cabinet gramophone against the south wall of the drawing room, under the painting
-- between the lamp table and the chairs (design.md 5.8): a walnut
-- cabinet with the turntable under its lid, a cloth grille, and the record cupboard below. Tagged
-- EstateGramophone; the record that turns while it plays carries the Turntable attribute.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local FLOOR = 905.6
local WALL_AT = Vector3.new(287.5, FLOOR, 328.65) -- the wall's face, behind the cabinet's centre
local FACES = Vector3.new(0, 0, 1) -- into the room

local WALNUT = Color3.fromRGB(74, 46, 30)
local WALNUT_DARK = Color3.fromRGB(56, 34, 22)
local BRASS = Color3.fromRGB(181, 148, 82)
local CLOTH = Color3.fromRGB(96, 78, 56)
local FELT = Color3.fromRGB(38, 52, 40)

local old = Workspace:FindFirstChild("Gramophone")
if old then
	old:Destroy()
end
local model = Instance.new("Model")
model.Name = "Gramophone"

local DEPTH, HEIGHT, WIDTH = 2.2, 3.3, 3.0
-- Cabinet space: x forward (into the room), y up, z along the wall.
local standsAt = WALL_AT + FACES * (0.05 + DEPTH / 2)
local base = CFrame.lookAt(standsAt, standsAt + FACES) * CFrame.Angles(0, math.rad(90), 0)

local function part(name, size, offset, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = base * offset
	p.Color = color
	p.Material = material or Enum.Material.Wood
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local body = part("Cabinet", Vector3.new(DEPTH, HEIGHT, WIDTH), CFrame.new(0, HEIGHT / 2, 0), WALNUT)
part("Lid", Vector3.new(DEPTH + 0.1, 0.12, WIDTH + 0.1), CFrame.new(0, HEIGHT + 0.06, 0), WALNUT_DARK)
part("Plinth", Vector3.new(DEPTH + 0.12, 0.25, WIDTH + 0.12), CFrame.new(0, 0.125, 0), WALNUT_DARK)
-- Front: the cloth grille above, the record cupboard's doors below.
local front = DEPTH / 2 + 0.03
part("Grille", Vector3.new(0.06, 0.9, WIDTH - 0.7), CFrame.new(front, HEIGHT - 0.75, 0), CLOTH, Enum.Material.Fabric)
for side = -1, 1, 2 do
	part(
		"Door",
		Vector3.new(0.06, 1.6, WIDTH / 2 - 0.25),
		CFrame.new(front, 1.15, side * (WIDTH / 4 - 0.05)),
		WALNUT_DARK
	)
	part(
		"Knob",
		Vector3.new(0.12, 0.12, 0.12),
		CFrame.new(front + 0.06, 1.3, side * 0.22),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
end
-- The turntable, under the lid (which stands open against the wall).
local top = HEIGHT + 0.12
part(
	"Platter",
	Vector3.new(0.06, 1.7, 1.7),
	CFrame.new(0.05, top + 0.03, -0.25) * CFrame.Angles(0, 0, math.rad(90)),
	FELT,
	Enum.Material.Fabric,
	Enum.PartType.Cylinder
)
local disc = part(
	"Record",
	Vector3.new(0.03, 1.6, 1.6),
	CFrame.new(0.05, top + 0.075, -0.25) * CFrame.Angles(0, 0, math.rad(90)),
	Color3.fromRGB(14, 14, 16),
	Enum.Material.SmoothPlastic,
	Enum.PartType.Cylinder
)
disc.Transparency = 1
disc:SetAttribute("Turntable", true)
part(
	"Spindle",
	Vector3.new(0.18, 0.06, 0.06),
	CFrame.new(0.05, top + 0.1, -0.25) * CFrame.Angles(0, 0, math.rad(90)),
	BRASS,
	Enum.Material.Metal,
	Enum.PartType.Cylinder
)
part(
	"Tonearm",
	Vector3.new(0.08, 0.08, 1.15),
	CFrame.new(-0.55, top + 0.16, 0.55) * CFrame.Angles(0, math.rad(-35), 0),
	BRASS,
	Enum.Material.Metal
)
part("ArmPost", Vector3.new(0.2, 0.18, 0.2), CFrame.new(-0.75, top + 0.09, 0.95), BRASS, Enum.Material.Metal)
part(
	"OpenLid",
	Vector3.new(0.1, 1.9, WIDTH + 0.1),
	CFrame.new(-DEPTH / 2 - 0.05, top + 0.9, 0) * CFrame.Angles(0, 0, math.rad(-8)),
	WALNUT_DARK
)

model.PrimaryPart = body
model.Parent = Workspace
CollectionService:AddTag(model, "EstateGramophone")
print("[SetupGramophone] the gramophone stands at " .. tostring(body.Position))
