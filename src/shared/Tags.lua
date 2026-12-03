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
}
