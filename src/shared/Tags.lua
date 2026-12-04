-- CollectionService tags. One service claims each tag (see docs/design.md section 6.1).
-- Map connections go through tags here, never through part name or position lookups.

return {
	Door = "EstateDoor",
	Light = "EstateLight",
	Seat = "EstateSeat",
	Zone = "EstateZone",
	VehiclePad = "VehiclePad",
	TrapHouse = "TrapHouse",
	NPCWaypoint = "NPCWaypoint",
	-- Set by NPCService on the staff it spawns; NPCAnimator claims it on each client.
	Staff = "EstateStaff",
	-- A car model kept in ServerStorage, cloned by VehicleService for each spawn.
	VehicleTemplate = "VehicleTemplate",
	-- Set by VehicleService on every live car; ChassisController recognises the car it sits in.
	Vehicle = "EstateVehicle",
	-- The clay range (SkeetService): numbered stands and the scoring post. TrapHouse is above.
	ShootingStand = "ShootingStand",
	RangePost = "RangePost",
	-- A shotgun Tool kept in ServerStorage, handed to whoever is shooting a round (ShotgunService).
	ShotgunTemplate = "ShotgunTemplate",
	-- Set by DiscService on every clay in flight; ClayController claims it on each client.
	Clay = "EstateClay",
	-- The estate map in the entrance hall (EstateMapController draws it, on each client).
	EstateMap = "EstateMap",
	-- The ledger on the study desk (LedgerController opens it, on each client).
	Ledger = "EstateLedger",
	-- Planting that changes with the season (SeasonService); its Foliage attribute names the kind.
	SeasonalFoliage = "SeasonalFoliage",
	-- Surfaces that take snow in winter: roofs, terraces, the drive (SeasonService).
	SnowSurface = "SnowSurface",
	-- A fireplace: a part lying in the grate, front face toward the room (HearthService). A
	-- Chimney part with the same HearthId is where its smoke rises.
	Hearth = "EstateHearth",
	Chimney = "EstateChimney",
	-- Where the post is laid each morning: a part lying on the hall table (PostService).
	PostTable = "PostTable",
	-- A gramophone model (GramophoneService). Inside it, the part with a Turntable attribute is
	-- the record that turns while it plays.
	Gramophone = "EstateGramophone",
	-- The guest book in the entrance hall, and the portrait frames on the gallery landing
	-- (GuestBookService). A frame's Frame attribute (1, 2, ...) orders it, newest signatory first.
	GuestBook = "GuestBook",
	GalleryFrame = "GalleryFrame",
	-- The dog (CompanionService; CompanionController draws him on each client).
	Companion = "EstateCompanion",
}
