-- Go to the entry's place and stand there, facing the way the waypoint faces.
--
-- Every task module exposes start(ctx), step(ctx, dt) and stop(ctx). ctx is the staff member's
-- handle from NPCService: ctx.entry (the schedule entry), ctx.memory (cleared at each start),
-- goToPlace, goTo, arrived, rest, faceStation, faceToward, playersWithin, operateDoor, now, random.

local Idle = {}

function Idle.start(ctx)
	ctx.rest(ctx.entry.State or "Idle")
	if ctx.entry.Place then
		ctx.goToPlace(ctx.entry.Place)
	end
end

function Idle.step(ctx)
	if ctx.arrived() and not ctx.memory.settled then
		ctx.memory.settled = true
		ctx.faceStation()
	end
end

function Idle.stop() end

return Idle
