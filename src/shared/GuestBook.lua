-- The guest book's pages (design.md 5.8), held on the server. Kept apart from GuestBookService so
-- that whatever keeps the book between visits can reach it without requiring a service. For now it
-- lasts as long as the server: keeping it in the DataStore waits on the owner's approval of saving.
--
-- An entry: { UserId, Name, Year, Month, Day } -- the real (UTC) date it was signed.

local GuestBook = {}

local entries = {} -- oldest first
local keep = 500 -- the most kept; the oldest leave the book first

local function sameSignature(a, b)
	return a.UserId == b.UserId and a.Year == b.Year and a.Month == b.Month and a.Day == b.Day
end

local function trim()
	while #entries > keep do
		table.remove(entries, 1)
	end
end

function GuestBook.setKeep(count)
	keep = count
	trim()
end

-- Whether this signature (same person, same day) is already in the book.
function GuestBook.has(entry)
	for _, existing in ipairs(entries) do
		if sameSignature(existing, entry) then
			return true
		end
	end
	return false
end

function GuestBook.add(entry)
	if GuestBook.has(entry) then
		return false
	end
	table.insert(entries, entry)
	trim()
	return true
end

-- The newest `count` entries, newest first.
function GuestBook.recent(count)
	local list = {}
	for index = #entries, math.max(#entries - count + 1, 1), -1 do
		table.insert(list, entries[index])
	end
	return list
end

-- Everything, oldest first.
function GuestBook.all()
	return entries
end

return GuestBook
