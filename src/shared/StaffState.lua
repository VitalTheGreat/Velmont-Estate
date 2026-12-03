-- Shared state between ScheduleService (the writer) and NPCService (the reader), so neither
-- requires the other. Server-side only: a client requiring this sees an empty table.

local StaffState = {}

-- [staffId] = the schedule entry (a table from NPCDefinitions) currently in force
StaffState.assignments = {}

return StaffState
