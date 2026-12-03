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
	-- (doorId, isOpen, staffId) -- staff asked for a door to be opened or closed.
	DoorCommand = "DoorCommand",
	-- (vehicleId, cframe, player) -- put this car at this spot (player is nil for the estate itself).
	VehicleRequested = "VehicleRequested",
	-- (seasonName) -- the season changed.
	SeasonChanged = "SeasonChanged",
	-- (hearth, isLit) -- a hearth was lit or burned out.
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
