-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Builds the dog (design.md 5.8) from the Labrador mesh, home in front of the drawing room fire.
-- First insert the free "Black Labrador Dog 3D Model - Low Poly Game Ready" (Creator Store asset
-- 140234030346127, by RSG_Ukraine: one MeshPart, no scripts) into ServerStorage and name it
-- BlackLabrador. This wraps it in a model with an invisible Root on the floor, facing the way he
-- looks, sets his Home, and tags him EstateCompanion. His name is Config.Companion.Name.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local HOME = Vector3.new(300.8, 905.6, 357.6) -- the drawing room hearth rug
local HOME_FACING = Vector3.new(1, 0, 1) -- toward the fire

local source = ServerStorage:FindFirstChild("BlackLabrador")
assert(source, "insert the Labrador into ServerStorage as BlackLabrador first")
local mesh = source:FindFirstChildWhichIsA("MeshPart", true)
assert(mesh, "BlackLabrador has no MeshPart")
for _, item in ipairs(source:GetDescendants()) do
	assert(not item:IsA("LuaSourceContainer"), "BlackLabrador carries a script: " .. item:GetFullName())
end

local old = Workspace:FindFirstChild("Bramble")
if old then
	old:Destroy()
end

local model = Instance.new("Model")
model.Name = "Bramble"
local body = mesh:Clone()
body.Name = "Body"
body.Anchored = true
body.CanCollide = false
body.CanQuery = false
body.CanTouch = false

-- The mesh looks along its own LookVector; the Root stands under its middle, facing the same way.
local look = Vector3.new(body.CFrame.LookVector.X, 0, body.CFrame.LookVector.Z).Unit
local bottom = body.Position.Y - body.Size.Y / 2
local rootAt = CFrame.lookAt(
	Vector3.new(body.Position.X, bottom, body.Position.Z),
	Vector3.new(body.Position.X, bottom, body.Position.Z) + look
)
local offset = rootAt:ToObjectSpace(body.CFrame)

local root = Instance.new("Part")
root.Name = "Root"
root.Size = Vector3.new(0.8, 0.2, 0.8)
root.Transparency = 1
root.Anchored = true
root.CanCollide = false
root.CanQuery = false
root.CanTouch = false
root.Parent = model
body.Parent = model
model.PrimaryPart = root

local home = CFrame.lookAt(HOME, HOME + HOME_FACING)
root.CFrame = home
body.CFrame = home * offset
model:SetAttribute("Home", home)
model.Parent = Workspace
CollectionService:AddTag(model, "EstateCompanion")
print("[SetupCompanion] the dog is home at " .. tostring(HOME))
