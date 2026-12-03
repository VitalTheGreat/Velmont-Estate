-- Requests other client controllers make of the camera, which only CameraController moves.
-- Client-side only. A controller sets aimFov while aiming, or kicks for recoil; CameraController
-- applies both with its own easing and sway, so nothing else ever writes to the camera.

local CameraEffects = {}

CameraEffects.aimFov = nil -- a field of view to hold while aiming, or nil

local pitch, yaw = 0, 0

-- Adds an upward/sideways jolt (radians) that eases back out over the next moments.
function CameraEffects.kick(kickPitch, kickYaw)
	pitch = pitch + kickPitch
	yaw = yaw + kickYaw
end

-- The jolt to show this frame, eased toward nothing at `recovery` per second.
function CameraEffects.recoil(dt, recovery)
	local keep = math.exp(-recovery * dt)
	pitch = pitch * keep
	yaw = yaw * keep
	return pitch, yaw
end

return CameraEffects
