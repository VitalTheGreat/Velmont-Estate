-- Relays neck angles between nearby players (design.md 5.2, 6.4; numbers in Config.HeadTracking).
--
-- Clients send one packed number (quantised yaw/pitch) at most SendHz, only when the angle moves
-- past a threshold. Each message is validated (type, integer, range) and rate-limited per sender;
-- only the latest value is kept. At RelayHz the server sends each recipient the changed angles of
-- senders within RelayRadius, batched into one message. A recipient coming into range is sent the
-- sender's current angle once, so a still head is never left stale. The server never unpacks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local HeadTrackingService = {}

local LOG = "[HeadTrackingService]"
local tuning = Config.HeadTracking
local maxPacked = tuning.Steps * tuning.PackBase + tuning.Steps

local latest = {} -- [sender] = packed
local bucket = {} -- [sender] = { tokens, last }
local delivered = {} -- [recipient] = { [sender] = packed last sent }

local function allowMessage(player)
	local now = os.clock()
	local state = bucket[player]
	if not state then
		state = { tokens = tuning.MaxMessagesPerSecond, last = now }
		bucket[player] = state
	end
	state.tokens =
		math.min(tuning.MaxMessagesPerSecond, state.tokens + (now - state.last) * tuning.MaxMessagesPerSecond)
	state.last = now
	if state.tokens < 1 then
		return false
	end
	state.tokens = state.tokens - 1
	return true
end

local function onHeadAngle(player, packed)
	if type(packed) ~= "number" or packed ~= packed or packed < 0 or packed > maxPacked then
		return
	end
	if packed ~= math.floor(packed) or player.Character == nil or not allowMessage(player) then
		return
	end
	latest[player] = packed
end

local function rootPosition(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position or nil
end

local function relay()
	local players = Players:GetPlayers()
	local positions = {}
	for _, player in ipairs(players) do
		positions[player] = rootPosition(player)
	end
	for _, recipient in ipairs(players) do
		local here = positions[recipient]
		local sent = delivered[recipient]
		if not sent then
			sent = {}
			delivered[recipient] = sent
		end
		local batch
		if here then
			for _, sender in ipairs(players) do
				local value = latest[sender]
				local there = positions[sender]
				if sender ~= recipient and value and there then
					if (there - here).Magnitude <= tuning.RelayRadius then
						if sent[sender] ~= value then
							batch = batch or {}
							table.insert(batch, sender)
							table.insert(batch, value)
							sent[sender] = value
						end
					else
						sent[sender] = nil
					end
				end
			end
		end
		if batch then
			Net.push("HeadAngles", recipient, batch)
		end
	end
end

local function forget(player)
	latest[player] = nil
	bucket[player] = nil
	delivered[player] = nil
	for _, sent in pairs(delivered) do
		sent[player] = nil
	end
end

local function watch(player)
	-- A respawned rig starts neutral: clear what everyone was sent so the next value goes out.
	player.CharacterAdded:Connect(function()
		latest[player] = nil
		for _, sent in pairs(delivered) do
			sent[player] = nil
		end
	end)
end

function HeadTrackingService.start()
	Net.listen("HeadAngle", onHeadAngle)
	Net.declarePush("HeadAngles")
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(forget)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	task.spawn(function()
		while true do
			task.wait(1 / tuning.RelayHz)
			relay()
		end
	end)
	print(LOG, string.format("started -- relaying at %dHz within %d studs", tuning.RelayHz, tuning.RelayRadius))
end

return HeadTrackingService
