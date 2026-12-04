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

	-- Vehicle attributes. VehicleId names a VehicleDefinitions entry: set it on a VehicleTemplate
	-- model and on the VehiclePad where that car parks. Wheel marks a template's wheel parts.
	VehicleId = "VehicleId",
	Wheel = "Wheel", -- "FL", "FR", "RL" or "RR"
	WheelRadius = "WheelRadius", -- optional override on a wheel part; set by VehicleService on its constraint
	-- On the VehicleSeat the driver uses, when a template has more than one VehicleSeat.
	DriverSeat = "DriverSeat",

	-- Clay range. House ("High" or "Low") on a TrapHouse part, whose front face is the window the
	-- clays leave by; LaunchSpeed (studs/s) and LaunchElevation (degrees) override Config per house.
	-- Stand (1, 2, ...) on a ShootingStand part.
	House = "House",
	LaunchSpeed = "LaunchSpeed",
	LaunchElevation = "LaunchElevation",
	Stand = "Stand",
	-- On a Tool's Attachment: where the shotgun's muzzle is (effects only; hits are server-side).
	Muzzle = "Muzzle",

	-- Player attributes, server-set while shooting a round.
	RangeStand = "RangeStand", -- the stand to shoot from; absent when not shooting
	ShellsLoaded = "ShellsLoaded", -- 0 to 2
	Reloading = "Reloading",

	-- Clay attributes, server-set; clients fly the clay from these (see ClayFlight).
	ClayOrigin = "ClayOrigin",
	ClayVelocity = "ClayVelocity",
	ClayLaunchTime = "ClayLaunchTime", -- Workspace:GetServerTimeNow() at launch
	ClayBrokenAt = "ClayBrokenAt", -- flight time at which it broke
	ClayLandedAt = "ClayLandedAt", -- flight time at which it came down
	ClayLandPosition = "ClayLandPosition",

	-- Staff model attributes, server-set.
	StaffId = "StaffId",
	StaffState = "StaffState", -- animation state read by NPCAnimator: Idle, Walk, Greet, Tend...

	-- Floor parts: overrides the material-derived footstep surface.
	FootstepSurface = "FootstepSurface",

	-- Player attribute, client-set preference read by CameraController.
	FieldOfView = "EstateFOV",

	-- ReplicatedStorage attributes, server-set: the weather and season now in force, by name.
	Weather = "EstateWeather",
	Season = "EstateSeason",

	-- Map parts: which face carries the drawing (a NormalId name); Front when absent.
	MapFace = "MapFace",

	-- Lighting attributes written by WeatherService and read by AtmosphereService: a time-of-day
	-- field is multiplied by the scale, then the offset is added (e.g. "Weather_brightness").
	WeatherScalePrefix = "Weather_",
	WeatherOffsetPrefix = "WeatherAdd_",
	-- ReplicatedStorage attributes, server-set: the weather being moved toward, and the estate
	-- hour (Clock.totalHours) at which the move began. Clients ease their own effects over the
	-- same span (Config.Weather.TransitionHours).
	WeatherSince = "EstateWeatherSince",

	-- ReplicatedStorage attribute, written only by TimeService: whole real (UTC) days since 1970.
	-- The estate's hours restart with each server; the calendar does not, so the long cycles
	-- (the season) read this through Clock.calendarDay.
	CalendarDay = "EstateCalendarDay",
	-- Lighting attributes written by SeasonService, applied by AtmosphereService exactly as the
	-- weather's are. A Color3 scale multiplies a colour field (e.g. "Season_ccTint").
	SeasonScalePrefix = "Season_",
	SeasonOffsetPrefix = "SeasonAdd_",
	-- On a SeasonalFoliage instance: its kind, a key of Config.Season.Looks (Canopy, Orchard,
	-- Shrub, Flower, Lawn).
	Foliage = "Foliage",

	-- Hearth and Chimney attributes. HearthId pairs a chimney with its hearth; BurnsUntil is
	-- server-set, the estate hour (Clock.totalHours) the fire goes out, absent when cold. Clients
	-- draw the fire's size from it, so a fire burning down costs no traffic.
	HearthId = "HearthId",
	HearthBurnsUntil = "BurnsUntil",

	-- Gramophone attributes, server-set: the Records id on the turntable (absent when silent) and
	-- the server time (Workspace:GetServerTimeNow) it started, so every client plays the same
	-- moment of it. Turntable marks the record part inside the model.
	GramophoneRecord = "Record",
	GramophoneStartedAt = "RecordStartedAt",
	Turntable = "Turntable",

	-- GalleryFrame attributes. Frame orders the frames (set in Studio); the signatory it shows is
	-- server-set (absent while the frame is empty).
	GalleryFrame = "Frame",
	GalleryUserId = "SitterUserId",
	GalleryName = "SitterName",

	-- EstateLight attribute, set in Studio: the room (light group) a lit part belongs to, which
	-- Config.LightsOut closes in order.
	LightRoom = "Room",

	-- EstateCompanion attributes. Home (a CFrame) is set in Studio: where he lies when nobody is
	-- about. State and Speed are server-set, for the client to pose him by.
	CompanionHome = "Home",
	CompanionState = "State",
	CompanionSpeed = "Speed",
}
