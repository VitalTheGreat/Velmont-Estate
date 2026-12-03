-- Client entry point for Velmont Estate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Config"))

Lighting.ClockTime = Config.Estate.EveningClockTime

print(string.format("%s client loaded", Config.PlaceName))
