-- Server entry point for Velmont Estate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Config"))

local function onPlayerAdded(player)
	print(string.format("[%s] %s arrived at the estate", Config.PlaceName, player.Name))
end

local function onPlayerRemoving(player)
	print(string.format("[%s] %s departed", Config.PlaceName, player.Name))
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

print(string.format("%s v%s ready", Config.PlaceName, Config.Version))
