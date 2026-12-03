-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Puts the diegetic interface into the house (design.md 5.7):
--  * the estate map: a board on an oak easel at the west side of the entrance hall, turned toward
--    the front door so it is the first thing read on the way in (tagged EstateMap);
--  * the ledger: the book already lying on the study table upstairs, tagged EstateLedger.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local HALL_FLOOR = 905.6
local EASEL_AT = Vector3.new(506, HALL_FLOOR, 380)
local EASEL_FACES = Vector3.new(525, HALL_FLOOR, 350) -- toward the front door
local STUDY_BOOK = Vector3.new(461.4, 936.4, 499.0)

local OAK = Color3.fromRGB(92, 66, 44)

-- The easel and its board.
local old = Workspace:FindFirstChild("HallMap")
if old then
	old:Destroy()
end
local easel = Instance.new("Model")
easel.Name = "HallMap"

local function part(name, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = easel
	return p
end

local base = CFrame.lookAt(EASEL_AT, EASEL_FACES)
local lean = math.rad(12)
local boardCenter = base * CFrame.new(0, 5.4, 0) * CFrame.Angles(lean, 0, 0)
local board = part("EstateMap", Vector3.new(6.4, 4.6, 0.2), boardCenter, OAK, Enum.Material.Wood)
CollectionService:AddTag(board, "EstateMap")
part("Frame", Vector3.new(6.8, 5, 0.12), boardCenter * CFrame.new(0, 0, 0.12), OAK, Enum.Material.Wood)
part("Ledge", Vector3.new(6.8, 0.25, 0.6), boardCenter * CFrame.new(0, -2.55, -0.2), OAK, Enum.Material.Wood)
for _, side in ipairs({ -3.35, 3.35 }) do
	part(
		"Leg",
		Vector3.new(0.3, 7.6, 0.3),
		base * CFrame.new(side, 3.7, 0.25) * CFrame.Angles(lean, 0, 0),
		OAK,
		Enum.Material.Wood
	)
end
part(
	"BackLeg",
	Vector3.new(0.3, 7.4, 0.3),
	base * CFrame.new(0, 3.6, 1.3) * CFrame.Angles(-math.rad(18), 0, 0),
	OAK,
	Enum.Material.Wood
)
easel.PrimaryPart = board
easel.Parent = Workspace

-- The ledger: the book on the study table.
local ledger
for _, descendant in ipairs(Workspace:GetDescendants()) do
	if
		descendant:IsA("BasePart")
		and descendant.Name == "Book"
		and (descendant.Position - STUDY_BOOK).Magnitude < 3
	then
		ledger = descendant
	end
end
assert(ledger, "the book on the study table was not found near " .. tostring(STUDY_BOOK))
CollectionService:AddTag(ledger, "EstateLedger")

print("[SetupInterface] hall map and study ledger in place; save the place to keep them")
