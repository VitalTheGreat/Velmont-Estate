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
}
