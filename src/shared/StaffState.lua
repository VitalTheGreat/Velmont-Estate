-- Shared state between ScheduleService (the writer) and NPCService (the reader), so neither
-- requires the other. Server-side only: a client requiring this sees an empty table.

local StaffState = {}

-- [staffId] = the schedule entry (a table from NPCDefinitions) currently in force
StaffState.assignments = {}

-- [staffId] = { Task = "Converse", Partner = player } while DialogueService holds a conversation
-- with them; it outranks the schedule until it is cleared.
StaffState.conversations = {}

-- [room] = true while the staff have put that room's lights out for the night (ScheduleService
-- writes, LightingService reads).
StaffState.darkRooms = {}

return StaffState
