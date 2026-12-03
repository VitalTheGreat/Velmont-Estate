-- Work a place: go from waypoint to waypoint of the entry's place in a shuffled order, pausing at
-- each to work (the entry's State -- Mow, Tend, Dust...). Mowing the lawn and tending the
-- parterre are the same task over different waypoints.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Tend = {}

local settings = Config.NPC

local function shuffled(list, random)
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = random:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

local function nextStop(ctx)
	local memory = ctx.memory
	if not memory.order or memory.index >= #memory.order then
		local nodes = ctx.placeNodes(ctx.entry.Place)
		if #nodes == 0 then
			memory.order = nil
			return false
		end
		memory.order = shuffled(nodes, ctx.random)
		memory.index = 0
	end
	memory.index = memory.index + 1
	memory.pauseUntil = nil
	ctx.rest("Idle")
	ctx.goTo(memory.order[memory.index])
	return true
end

function Tend.start(ctx)
	if not nextStop(ctx) then
		ctx.goToPlace(ctx.entry.Place) -- reports the missing place once
	end
end

function Tend.step(ctx)
	if not ctx.arrived() then
		return
	end
	local memory = ctx.memory
	local now = ctx.now()
	if not memory.order then
		-- The place had no waypoints; look again now and then in case they have been placed.
		if now >= (memory.retryAt or 0) then
			memory.retryAt = now + settings.SpawnRetrySeconds
			nextStop(ctx)
		end
		return
	end
	if not memory.pauseUntil then
		ctx.faceStation()
		ctx.rest(ctx.entry.State or "Tend")
		memory.pauseUntil = now + ctx.random:NextNumber(settings.TendPauseMin, settings.TendPauseMax)
	elseif now >= memory.pauseUntil then
		nextStop(ctx)
	end
end

function Tend.stop() end

return Tend
