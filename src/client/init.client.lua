-- Client entry point for Velmont Estate. Boots every controller in Controllers/.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Controllers = script:WaitForChild("Controllers")
for _, module in ipairs(Controllers:GetChildren()) do
	if module:IsA("ModuleScript") then
		local controller = require(module)
		if type(controller) == "table" and type(controller.start) == "function" then
			controller.start()
		end
	end
end

print(string.format("%s client loaded", Config.PlaceName))
