-- In-process publish/subscribe between services on the same side (server with server, client
-- with client). Services never require each other; they publish facts here and subscribe to the
-- facts they care about. Every topic is declared in Bus.Topics so a typo fails loudly.
--
-- Subscribers run in their own thread, so one failing subscriber cannot break the publisher or
-- the others.

local Bus = {}

Bus.Topics = {
	-- (player, prompt, actionId) -- a ProximityPrompt passed server-side validation.
	InteractionValidated = "InteractionValidated",
	-- (door, isOpen, player) -- a door finished changing state.
	DoorChanged = "DoorChanged",
	-- (staffId, taskName) -- a staff member started a scheduled task.
	StaffTaskStarted = "StaffTaskStarted",
	-- (staffId) -- a staff member arrived at the end of a path.
	StaffArrived = "StaffArrived",
	-- (staffId, entry) -- the schedule moved a staff member to a new entry (see StaffState).
	StaffAssignmentChanged = "StaffAssignmentChanged",
	-- (room, isLit) -- the staff lit a room or put its lights out (Config.LightsOut).
	RoomLightsChanged = "RoomLightsChanged",
	-- (doorId, isOpen, staffId) -- staff asked for a door to be opened or closed.
	DoorCommand = "DoorCommand",
	-- (vehicleId, cframe, player) -- put this car at this spot (player is nil for the estate itself).
	VehicleRequested = "VehicleRequested",
	-- (player, isShooting) -- a round at the clay range started or ended for this player.
	RangeRoundChanged = "RangeRoundChanged",
	-- (houseName, presentationId) -- throw one clay from this trap house.
	ClayLaunchRequested = "ClayLaunchRequested",
	-- (clayId, presentationId, houseName) -- a clay left its house.
	ClayLaunched = "ClayLaunched",
	-- (clayId, player, flightTime) -- a shot resolved against this clay at that point in its flight.
	ClayHit = "ClayHit",
	-- (clayId, player) -- a clay broke in the air.
	ClayBroken = "ClayBroken",
	-- (clayId) -- a clay came down whole.
	ClayLost = "ClayLost",
	-- (player, score, card) -- a full round was shot; card[stand] lists true (hit) / false per clay.
	RangeRoundFinished = "RangeRoundFinished",
	-- (weatherName, previousName) -- the weather began to change.
	WeatherChanged = "WeatherChanged",
	-- (seasonName) -- the season changed.
	SeasonChanged = "SeasonChanged",
	-- (hearth, isLit, player) -- a hearth was lit (by player) or burned out (player nil).
	HearthChanged = "HearthChanged",
	-- (player, kind, amount) -- something satisfied one of a player's needs.
	NeedSatisfied = "NeedSatisfied",
	-- (player, staffId, amount) -- a player raised a staff member's rapport.
	RapportRaised = "RapportRaised",
	-- (player, staffId, catalogueId) -- a request was delivered.
	RequestDelivered = "RequestDelivered",
	-- (player) -- a player signed the guest book.
	GuestBookSigned = "GuestBookSigned",
}

local subscribers = {}

local function checkTopic(topic)
	for _, name in pairs(Bus.Topics) do
		if name == topic then
			return
		end
	end
	error("[Bus] unknown topic " .. tostring(topic), 3)
end

function Bus.subscribe(topic, handler)
	checkTopic(topic)
	local list = subscribers[topic]
	if not list then
		list = {}
		subscribers[topic] = list
	end
	table.insert(list, handler)
end

function Bus.publish(topic, ...)
	checkTopic(topic)
	local list = subscribers[topic]
	if not list then
		return
	end
	for _, handler in ipairs(list) do
		task.spawn(handler, ...)
	end
end

return Bus
