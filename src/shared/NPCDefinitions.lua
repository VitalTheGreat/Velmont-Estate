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
			-- Then the last round of the house as the lights go out (Config.LightsOut), the hall
			-- last, before he retires to the pantry.
			{ From = 22, To = 22.6, Task = "Walk", Place = "EastWing" },
			{ From = 22.6, To = 23.35, Task = "Walk", Place = "EntranceHall" },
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
	{
		Id = "Housekeeper",
		Name = "Mrs Hale",
		Title = "Housekeeper",
		Home = "EastWing",
		Appearance = "Housekeeper",
		WalkSpeed = 7,
		Schedule = {
			-- Rooms in rotation through the day.
			{ From = 8, To = 10, Task = "Tend", Place = "EntranceHall", State = "Dust" },
			{ From = 10, To = 12, Task = "Tend", Place = "EastWing", State = "Dust" },
			{ From = 14, To = 15.5, Task = "Tend", Place = "ButlerPantry", State = "Dust" },
			{ From = 15.5, To = 17, Task = "Tend", Place = "EntranceHall", State = "Sweep" },
		},
		Default = { Task = "Idle", Place = "EastWing" },
	},
	{
		Id = "Cook",
		Name = "Mrs Briggs",
		Title = "Cook",
		Home = "Kitchen",
		Appearance = "Cook",
		WalkSpeed = 6.5,
		Schedule = {
			-- Breakfast, luncheon and dinner; otherwise about the kitchen.
			{ From = 6.5, To = 8, Task = "Tend", Place = "Kitchen", State = "Cook" },
			{ From = 11.5, To = 13, Task = "Tend", Place = "Kitchen", State = "Cook" },
			{ From = 17.5, To = 19.5, Task = "Tend", Place = "Kitchen", State = "Cook" },
		},
		Default = { Task = "Idle", Place = "Kitchen" },
	},
	{
		Id = "Gatekeeper",
		Name = "Mr Dunne",
		Title = "Gatekeeper",
		Home = "Gatehouse",
		Appearance = "Gatekeeper",
		WalkSpeed = 7,
		Schedule = {
			-- At the gate by day, receiving whoever comes up the drive.
			{ From = 7, To = 21, Task = "Greet", Place = "MainGate" },
		},
		Default = { Task = "Idle", Place = "Gatehouse" },
	},
	-- The Stablehand waits for stables on the grounds (design.md 9, question 2).
}

return NPCDefinitions
