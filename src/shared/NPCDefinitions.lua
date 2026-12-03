-- The household (design.md 5.4): who each member of staff is, where they live, and what they do
-- at each hour. Data only -- NPCService spawns and drives them, ScheduleService reads the
-- schedules, and nothing here knows about parts.
--
-- Places are not part names: they are the Place attribute on NPCWaypoint parts. A schedule entry
-- names a Task (a module in Server/NPCTasks), the Place it happens at, and optionally the
-- StaffState to show while working there and a Door to operate on arrival. Hours wrap past
-- midnight; outside every entry the Default applies. The first entry that matches wins.

local NPCDefinitions = {}

NPCDefinitions.Staff = {
	{
		Id = "Butler",
		Name = "Mr Ashworth",
		Title = "Butler",
		Home = "ButlerPantry",
		Appearance = "Butler",
		WalkSpeed = 8,
		Schedule = {
			-- At the door through the day, receiving whoever arrives.
			{ From = 7, To = 22, Task = "Greet", Place = "EntranceHall" },
		},
		Default = { Task = "Idle", Place = "ButlerPantry" },
	},
	{
		Id = "Groundskeeper",
		Name = "Mr Pell",
		Title = "Groundskeeper",
		Home = "Cottage",
		Appearance = "Groundskeeper",
		WalkSpeed = 7,
		Schedule = {
			{ From = 10, To = 12, Task = "Tend", Place = "Lawn", State = "Mow" },
			{ From = 14, To = 16, Task = "Tend", Place = "Parterre", State = "Tend" },
			-- Dusk: walk down and shut the main gate.
			{ From = 19.5, To = 20.25, Task = "Walk", Place = "MainGate", Door = { Id = "MainGate", Open = false } },
		},
		Default = { Task = "Idle", Place = "Cottage" },
	},
}

return NPCDefinitions
