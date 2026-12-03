-- No HUD (design.md 5.7): Roblox's own screen furniture -- health bar, backpack, player list,
-- emote wheel -- is put away, so nothing on screen says "Roblox place". Chat stays. Tools the
-- estate hands over (the shotgun at the range) are equipped by the server, not from a backpack.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local InterfaceController = {}

function InterfaceController.start()
	for _, coreGui in ipairs(Config.Interface.HiddenCoreGui) do
		local ok, problem = pcall(function()
			StarterGui:SetCoreGuiEnabled(coreGui, false)
		end)
		if not ok then
			warn("[InterfaceController] could not hide " .. coreGui.Name .. ": " .. tostring(problem))
		end
	end
end

return InterfaceController
