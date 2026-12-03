-- Attribute names shared between services, controllers and the map. Like Tags, these are the
-- contract with Studio: set them on tagged instances to override per-instance behaviour.

return {
	-- Player attributes, server-set (they replicate; a client's own copy changes nothing upstream).
	Rank = "EstateRank", -- string rank name
	Zone = "EstateZone", -- string zone id, absent when outside every zone

	-- ReplicatedStorage attributes: the estate clock anchor, written only by TimeService.
	TimeAnchorHours = "EstateTimeAnchorHours",
	TimeAnchorServerTime = "EstateTimeAnchorServerTime",
	TimeRate = "EstateTimeRate", -- estate hours per real second

	-- ProximityPrompt attributes.
	RequiredRank = "RequiredRank", -- minimum rank; also valid on a tagged door
	ActionId = "ActionId", -- what the prompt does; set by the service that made the prompt

	-- Door attributes (EstateDoor).
	DoorOpen = "Open", -- server-set state
	DoorLocked = "Locked",
	DoorOpenAngle = "OpenAngleDegrees", -- per-door override; negative swings the other way
	DisplayName = "DisplayName", -- shown on the prompt
	DoorId = "DoorId", -- names a door so staff can operate it (e.g. "MainGate")

	-- Waypoint attributes (NPCWaypoint). Place the part flat on the floor; its front face is the
	-- way staff face when they stop there.
	WaypointPlace = "Place", -- the named place this waypoint belongs to, e.g. "EntranceHall"
	WaypointId = "WaypointId", -- optional; only needed to be named in another waypoint's Links
	WaypointLinks = "Links", -- optional comma-separated WaypointIds to link regardless of sight

	-- Staff model attributes, server-set.
	StaffId = "StaffId",
	StaffState = "StaffState", -- animation state read by NPCAnimator: Idle, Walk, Greet, Tend...

	-- Floor parts: overrides the material-derived footstep surface.
	FootstepSurface = "FootstepSurface",

	-- Player attribute, client-set preference read by CameraController.
	FieldOfView = "EstateFOV",

	-- Lighting attributes: WeatherService scales a time-of-day field (e.g. "Weather_brightness").
	WeatherScalePrefix = "Weather_",
}
