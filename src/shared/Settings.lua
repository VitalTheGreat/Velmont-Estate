-- The local player's personal settings (Config.Settings), held on their own client: chosen in the
-- ledger, read by the controllers they affect. Client-side only. They last for the session; keeping
-- them between visits waits on SaveService.

local Players = game:GetService("Players")

local Attributes = require(script.Parent:WaitForChild("Attributes"))
local Config = require(script.Parent:WaitForChild("Config"))

local Settings = {}

local values = {}
local definitions = {}
local listeners = {}

for _, definition in ipairs(Config.Settings) do
	definitions[definition.Id] = definition
	values[definition.Id] = definition.Default
end

-- Settings that CameraController already reads from a player attribute.
local PLAYER_ATTRIBUTES = {
	FieldOfView = Attributes.FieldOfView,
}

function Settings.get(id)
	return values[id]
end

function Settings.set(id, value)
	local definition = definitions[id]
	assert(definition, "unknown setting " .. tostring(id))
	local allowed = false
	for _, option in ipairs(definition.Options) do
		if option.Value == value then
			allowed = true
		end
	end
	if not allowed or values[id] == value then
		return
	end
	values[id] = value
	local attribute = PLAYER_ATTRIBUTES[id]
	if attribute and Players.LocalPlayer then
		Players.LocalPlayer:SetAttribute(attribute, value)
	end
	for _, callback in ipairs(listeners) do
		task.spawn(callback, id, value)
	end
end

-- Calls `callback(id, value)` whenever a setting changes.
function Settings.onChanged(callback)
	table.insert(listeners, callback)
end

return Settings
