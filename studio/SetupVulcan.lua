-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Readies the owner's Vulcan (an A-Chassis 6C kit inserted into ServerStorage from
-- 2017_Aston_Martin_Vulcan.rbxm) as a VehicleTemplate, and marks where it parks: on the drive in
-- front of the house's front door, driver's side to the door (design.md 5.5). The kit's scripts
-- are left as downloaded, except Tune.AutoUpdate, which would load and run a newer Drive script
-- from a Roblox asset at runtime.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local TEMPLATE_NAME = "2017 Aston Martin Vulcan"
-- The front door is at about (518, 917, 317), facing -Z; the drive in front of it is concrete at
-- y 904.3 from z 232 to 287. The car sits in line with the door, near the house side of the
-- drive, facing -X along it.
local PAD_POSITION = Vector3.new(518, 904.2, 276)
local PAD_FACING = Vector3.new(-1, 0, 0)

local template = ServerStorage:FindFirstChild(TEMPLATE_NAME)
assert(template, "insert " .. TEMPLATE_NAME .. " into ServerStorage first (Insert from File)")

local seat = template:FindFirstChild("DriveSeat")
assert(seat and seat:IsA("VehicleSeat"), "the kit has no DriveSeat")
seat:SetAttribute("DriverSeat", true)
template:SetAttribute("VehicleId", "Vulcan")
CollectionService:AddTag(template, "VehicleTemplate")

local tune = template:FindFirstChild("A-Chassis Tune")
assert(tune and tune:IsA("ModuleScript"), "the kit has no A-Chassis Tune module")
local source, changes = string.gsub(tune.Source, "(Tune%.AutoUpdate%s*=%s*)true", "%1false")
tune.Source = source

local pad = nil
for _, tagged in ipairs(CollectionService:GetTagged("VehiclePad")) do
	if tagged:GetAttribute("VehicleId") == "Vulcan" then
		pad = tagged
	end
end
if not pad then
	pad = Instance.new("Part")
	pad.Name = "VulcanPad"
end
pad.Size = Vector3.new(6, 0.2, 14)
pad.CFrame = CFrame.lookAt(PAD_POSITION, PAD_POSITION + PAD_FACING)
pad.Anchored = true
pad.CanCollide = false
pad.CanTouch = false
pad.CanQuery = false
pad.Transparency = 1
pad:SetAttribute("VehicleId", "Vulcan")
pad.Parent = workspace
CollectionService:AddTag(pad, "VehiclePad")

print(string.format("Vulcan ready: AutoUpdate switched off (%d change), pad at %s", changes, tostring(pad.Position)))
