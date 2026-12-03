-- Where a clay is, from its launch alone (design.md 5.6). DiscService, ShotgunService and every
-- client's ClayController use these same functions, so a clay is in the same place for the server
-- resolving a shot and for everyone watching -- no part position is ever streamed.
--
-- The model is gravity plus linear drag: dv/dt = G - k v. Its closed form needs no stepping, so any
-- moment of a flight (past, for a shot fired a moment ago) costs the same.

local Config = require(script.Parent:WaitForChild("Config"))

local ClayFlight = {}

local settings = Config.Clay

local function gravity()
	return Vector3.new(0, -settings.Gravity, 0)
end

-- Position `t` seconds after leaving `origin` at `velocity`.
function ClayFlight.positionAt(origin, velocity, t)
	local k = settings.Drag
	local g = gravity()
	if k <= 0 then
		return origin + velocity * t + g * (0.5 * t * t)
	end
	local terminal = g / k
	return origin + terminal * t + (velocity - terminal) * ((1 - math.exp(-k * t)) / k)
end

-- Velocity `t` seconds into the flight.
function ClayFlight.velocityAt(velocity, t)
	local k = settings.Drag
	local g = gravity()
	if k <= 0 then
		return velocity + g * t
	end
	local terminal = g / k
	return terminal + (velocity - terminal) * math.exp(-k * t)
end

-- Launch velocity from a trap house window: along `facing` (flattened), raised by `elevation`
-- degrees, with a jitter in yaw and pitch drawn from `random` (a Random).
function ClayFlight.launchVelocity(facing, speed, elevation, random)
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	local jitter = settings.JitterDegrees
	local yaw = math.rad((random:NextNumber() * 2 - 1) * jitter)
	local pitch = math.rad(elevation + (random:NextNumber() * 2 - 1) * jitter)
	local heading = CFrame.lookAt(Vector3.zero, flat.Unit) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	return heading.LookVector * speed
end

return ClayFlight
