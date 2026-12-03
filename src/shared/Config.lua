-- Shared configuration for Velmont Estate.
-- Lua 5.1-compatible Luau only.

local Config = {}

Config.PlaceName = "Velmont Estate"
Config.Version = "0.1.0"

-- Charcoal and champagne-gold palette, as Color3 values.
Config.Palette = {
	Charcoal = Color3.fromRGB(40, 42, 46),
	CharcoalDeep = Color3.fromRGB(26, 27, 30),
	Champagne = Color3.fromRGB(198, 170, 118),
	ChampagneSoft = Color3.fromRGB(224, 205, 168),
	Parchment = Color3.fromRGB(236, 231, 221),
}

-- Estate-wide tuning values.
Config.Estate = {
	EveningClockTime = 18.5,
	GateOpenSeconds = 2.5,
	MaxGuests = 24,
}

return Config
