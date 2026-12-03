-- Player records to and from the DataStore (design.md 5.1). The only service that touches a
-- DataStore; everything else reads and changes the record in Profiles.
--
-- OFF UNTIL THE OWNER APPROVES: while Config.Save.Enabled is false no DataStore is read or
-- written, and every record lasts for the visit only. Nothing else changes when it is turned on.
--
-- When on:
--  * each record is one key, read and written with UpdateAsync, retried with doubling backoff;
--  * a session lock (this server's JobId and a timestamp, refreshed at every save) stops two
--    servers holding the same record; a lock older than LockStaleSeconds is treated as abandoned,
--    and a record locked elsewhere is left alone for the visit rather than overwritten;
--  * records are upgraded through Profiles.upgrade before anyone sees them;
--  * records are saved every AutosaveSeconds (which also keeps the lock fresh), on leaving
--    (releasing the lock) and when the server shuts down.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Profiles = require(Shared:WaitForChild("Profiles"))

local SaveService = {}

local LOG = "[SaveService]"
local settings = Config.Save
local store
local held = {} -- [player] = true while this server holds the player's lock

local function keyFor(player)
	return settings.KeyPrefix .. player.UserId
end

-- Calls fn, retrying failures with doubling waits. Returns ok, result.
local function withRetries(what, fn)
	local wait = settings.BackoffSeconds
	local lastError
	for attempt = 1, settings.Retries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < settings.Retries then
			task.wait(wait)
			wait = wait * 2
		end
	end
	warn(LOG, string.format("%s failed after %d tries: %s", what, settings.Retries, tostring(lastError)))
	return false, nil
end

local function lockIsOurs(lock)
	return type(lock) == "table" and lock.JobId == game.JobId
end

local function lockIsLive(lock)
	return type(lock) == "table" and type(lock.Time) == "number" and os.time() - lock.Time < settings.LockStaleSeconds
end

local function load(player)
	local record
	local lockedElsewhere = false
	local ok = withRetries("loading " .. player.Name, function()
		store:UpdateAsync(keyFor(player), function(stored)
			stored = type(stored) == "table" and stored or {}
			if lockIsLive(stored.Lock) and not lockIsOurs(stored.Lock) then
				lockedElsewhere = true
				record = stored.Data
				return nil -- leave it exactly as it is
			end
			lockedElsewhere = false
			record = stored.Data
			stored.Lock = { JobId = game.JobId, Time = os.time() }
			return stored
		end)
	end)
	if not player.Parent then
		return
	end
	Profiles.install(player, Profiles.upgrade(record))
	if ok and not lockedElsewhere then
		held[player] = true
	elseif lockedElsewhere then
		warn(LOG, player.Name .. "'s record is open on another server; it will not be saved from this one")
	end
end

local function save(player, release)
	if not held[player] then
		return
	end
	local record = Profiles.get(player)
	local lostLock = false
	local ok = withRetries("saving " .. player.Name, function()
		store:UpdateAsync(keyFor(player), function(stored)
			stored = type(stored) == "table" and stored or {}
			lostLock = stored.Lock ~= nil and not lockIsOurs(stored.Lock)
			if lostLock then
				return nil
			end
			stored.Data = record
			stored.Lock = (not release) and { JobId = game.JobId, Time = os.time() } or nil
			return stored
		end)
	end)
	if lostLock then
		held[player] = nil
		warn(LOG, player.Name .. "'s record was taken by another server; this server stops saving it")
	elseif ok then
		Profiles.markSaved(player)
	end
	if release then
		held[player] = nil
	end
end

function SaveService.start()
	Players.PlayerRemoving:Connect(function(player)
		if settings.Enabled then
			save(player, true)
		end
		Profiles.release(player)
	end)
	if not settings.Enabled then
		print(LOG, "DataStore writes are off (Config.Save.Enabled) -- records last for this visit only")
		return
	end

	store = DataStoreService:GetDataStore(settings.StoreName)
	local function onJoin(player)
		task.spawn(load, player)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in ipairs(Players:GetPlayers()) do
		onJoin(player)
	end
	task.spawn(function()
		while true do
			task.wait(settings.AutosaveSeconds)
			for player in pairs(held) do
				task.spawn(save, player, false)
			end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for player in pairs(held) do
			pending = pending + 1
			task.spawn(function()
				save(player, true)
				pending = pending - 1
			end)
		end
		local deadline = os.clock() + settings.CloseWaitSeconds
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
	print(LOG, string.format("started -- saving to %s every %ds", settings.StoreName, settings.AutosaveSeconds))
end

return SaveService
