-- Server entry point for Velmont Estate. Boots every service in Services/.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Services = script:WaitForChild("Services")
for _, module in ipairs(Services:GetChildren()) do
	if module:IsA("ModuleScript") then
		local service = require(module)
		if type(service) == "table" and type(service.start) == "function" then
			service.start()
		end
	end
end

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
