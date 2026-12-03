-- Each player's record (design.md 5.1), held in memory on the server. Services read and change it
-- here and never require each other: SkeetService keeps range rounds in it, DialogueService what
-- each member of staff remembers, and SaveService alone moves it to and from the DataStore.
-- Server-side only; a client requiring this sees an empty module.
--
-- Change Profiles.default and bump Profiles.Version together; SaveService upgrades old records
-- with Profiles.upgrade before anyone sees them.

local Profiles = {}

Profiles.Version = 1

function Profiles.default()
	return {
		Version = Profiles.Version,
		-- [staffId] = { Times = conversations had, LastDay = estate day of the last one }
		Dialogue = {},
		-- Rounds: newest last, each { hits, shot, day, hour }; Best of Out is the best round.
		Range = { Rounds = {}, Best = 0, Out = 0 },
	}
end

-- Brings a stored record up to the current Version, filling anything it lacks from the default.
function Profiles.upgrade(record)
	local fresh = Profiles.default()
	if type(record) ~= "table" then
		return fresh
	end
	for key, value in pairs(fresh) do
		if type(record[key]) ~= type(value) then
			record[key] = value
		end
	end
	record.Version = Profiles.Version
	return record
end

local records = {} -- [player] = record
local dirty = {} -- [player] = true when changed since SaveService last saved

-- The player's record, made fresh for the visit if SaveService has not supplied one.
function Profiles.get(player)
	local record = records[player]
	if not record then
		record = Profiles.default()
		records[player] = record
	end
	return record
end

-- Marks a record changed, so SaveService writes it at its next save.
function Profiles.touch(player)
	if records[player] then
		dirty[player] = true
	end
end

-- SaveService: installs a loaded record.
function Profiles.install(player, record)
	records[player] = record
	dirty[player] = nil
end

-- SaveService: whether the record has changed since `markSaved`.
function Profiles.isDirty(player)
	return dirty[player] == true
end

function Profiles.markSaved(player)
	dirty[player] = nil
end

-- SaveService: forgets a player who has left (after their last save).
function Profiles.release(player)
	records[player] = nil
	dirty[player] = nil
end

return Profiles
