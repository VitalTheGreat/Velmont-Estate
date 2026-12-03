-- Declarative estate data: zones, ranks, schedules. Services read this; they do not hold their
-- own copies. See docs/design.md section 4 for the full zone list and section 5.1 for ranks.
--
-- Bounds below are placeholders (TODO) until geometry exists in Studio. Fill in real CFrame/Size
-- pairs there; nothing here should need a code change when that happens.

local EstateData = {}

EstateData.Ranks = { "Owner", "Resident", "Guest", "Visitor" }

EstateData.Zones = {
	{
		Id = "ManorGroundFloor",
		Name = "Manor — Ground Floor",
		MinRank = "Visitor",
		Bounds = nil, -- TODO: set from Studio once the manor is placed
	},
	{
		Id = "ManorUpperFloor",
		Name = "Manor — Upper Floor",
		MinRank = "Resident", -- owner's suite is gated separately, see AccessService
		Bounds = nil, -- TODO
	},
	{
		Id = "ManorCellar",
		Name = "Manor — Cellar",
		MinRank = "Resident",
		Bounds = nil, -- TODO
	},
	{
		Id = "FrontDrive",
		Name = "Front Drive",
		MinRank = "Visitor",
		Bounds = nil, -- TODO
	},
	{
		Id = "Gardens",
		Name = "Gardens",
		MinRank = "Visitor",
		Bounds = nil, -- TODO
	},
	{
		Id = "Outbuildings",
		Name = "Outbuildings",
		MinRank = "Guest",
		Bounds = nil, -- TODO
	},
	{
		Id = "ClayRange",
		Name = "Clay Range",
		MinRank = "Guest",
		Bounds = nil, -- TODO
	},
	{
		Id = "Lakeside",
		Name = "Lakeside",
		MinRank = "Guest",
		Bounds = nil, -- TODO
	},
}

return EstateData
