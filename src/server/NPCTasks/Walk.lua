-- Walk to the entry's place and, on arrival, operate the entry's Door if it names one -- the
-- groundskeeper shutting the gate at dusk. Then stand there until the schedule moves on.

local Walk = {}

function Walk.start(ctx)
	ctx.rest(ctx.entry.State or "Idle")
	ctx.goToPlace(ctx.entry.Place)
end

function Walk.step(ctx)
	if not ctx.arrived() or ctx.memory.done then
		return
	end
	ctx.memory.done = true
	ctx.faceStation()
	local door = ctx.entry.Door
	if door then
		ctx.operateDoor(door.Id, door.Open)
	end
end

function Walk.stop() end

return Walk
