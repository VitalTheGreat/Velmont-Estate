-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Marks the spot on the hall table where PostService lays the morning post (design.md 5.8): an
-- invisible part on the console table by the front door, east side, beside the vase (tagged
-- PostTable). Its top is the table top; its front faces into the hall.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local TABLE_TOP = 908.46
local AT = Vector3.new(535.4, TABLE_TOP - 0.05, 363.6)
local FACES = Vector3.new(-1, 0, 0) -- into the hall

local old = Workspace:FindFirstChild("PostTable")
if old then
	old:Destroy()
end
local part = Instance.new("Part")
part.Name = "PostTable"
part.Anchored = true
part.CanCollide = false
part.CanQuery = false
part.CanTouch = false
part.CastShadow = false
part.Transparency = 1
part.Size = Vector3.new(1.6, 0.1, 1.6)
part.CFrame = CFrame.lookAt(AT, AT + FACES)
part.Parent = Workspace
CollectionService:AddTag(part, "PostTable")
print("[SetupPost] the post will lie at " .. tostring(AT))
