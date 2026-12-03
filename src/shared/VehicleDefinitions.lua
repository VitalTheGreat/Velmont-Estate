-- The estate's cars (design.md 5.5). Data only: VehicleService builds a constraint chassis from
-- an entry, ChassisController drives one. The fleet grows by adding an entry here, a template
-- model tagged VehicleTemplate with the same VehicleId, and a VehiclePad -- no code changes.
--
-- Units are Roblox's: mass in its mass units, speeds in studs/s, torque in mass*studs^2/s^2.
-- TorqueCurve maps the fraction of top speed to the fraction of PeakTorque, linearly between
-- points; SteerAngle is in degrees; SuspensionTravel is the total wheel movement in studs.
--
-- Chassis = "Template" marks a car whose model brings its own drive scripts (an A-Chassis kit):
-- VehicleService only spawns, faces, parks and rank-checks it, and none of the physics fields
-- apply. This is an owner-approved exception to server authority (design.md 3, 5.5).

local VehicleDefinitions = {}

local CURVE_SMOOTH = { { 0, 0.85 }, { 0.35, 1 }, { 0.75, 0.85 }, { 1, 0.35 } }
local CURVE_TORQUEY = { { 0, 1 }, { 0.3, 1 }, { 0.7, 0.7 }, { 1, 0.3 } }

VehicleDefinitions.Vehicles = {
	{
		Id = "Vulcan",
		Name = "The Vulcan",
		RequiredRank = "Resident",
		Chassis = "Template",
	},
	{
		Id = "Saloon",
		Name = "The Saloon",
		RequiredRank = "Guest",
		Drive = "RWD",
		Mass = 380,
		WheelMass = 12,
		PeakTorque = 16000,
		TorqueCurve = CURVE_SMOOTH,
		TopSpeed = 70,
		ReverseSpeed = 14,
		BrakeTorque = 30000,
		SuspensionStiffness = 30000,
		SuspensionDamping = 1800,
		SuspensionTravel = 1.2,
		SteerAngle = 32,
		WheelFriction = 1.4,
	},
	{
		Id = "EstateWagon",
		Name = "The Estate Wagon",
		RequiredRank = "Guest",
		Drive = "AWD",
		Mass = 430,
		WheelMass = 14,
		PeakTorque = 18000,
		TorqueCurve = CURVE_TORQUEY,
		TopSpeed = 62,
		ReverseSpeed = 14,
		BrakeTorque = 32000,
		SuspensionStiffness = 30000,
		SuspensionDamping = 2100,
		SuspensionTravel = 1.6,
		SteerAngle = 30,
		WheelFriction = 1.5,
	},
	{
		Id = "Convertible",
		Name = "The Convertible",
		RequiredRank = "Resident",
		Drive = "RWD",
		Mass = 330,
		WheelMass = 11,
		PeakTorque = 17000,
		TorqueCurve = CURVE_SMOOTH,
		TopSpeed = 80,
		ReverseSpeed = 14,
		BrakeTorque = 30000,
		SuspensionStiffness = 34000,
		SuspensionDamping = 1700,
		SuspensionTravel = 1,
		SteerAngle = 34,
		WheelFriction = 1.5,
	},
	{
		Id = "Utility",
		Name = "The Utility Vehicle",
		RequiredRank = "Guest",
		Drive = "AWD",
		Mass = 300,
		WheelMass = 12,
		PeakTorque = 12000,
		TorqueCurve = CURVE_TORQUEY,
		TopSpeed = 36,
		ReverseSpeed = 12,
		BrakeTorque = 24000,
		SuspensionStiffness = 22000,
		SuspensionDamping = 1600,
		SuspensionTravel = 2,
		SteerAngle = 36,
		WheelFriction = 1.6,
	},
}

VehicleDefinitions.byId = {}
for _, definition in ipairs(VehicleDefinitions.Vehicles) do
	VehicleDefinitions.byId[definition.Id] = definition
end

-- Fraction of PeakTorque at a fraction of top speed.
function VehicleDefinitions.torqueAt(definition, speedFraction)
	local curve = definition.TorqueCurve
	if speedFraction <= curve[1][1] then
		return curve[1][2]
	end
	for i = 2, #curve do
		local a, b = curve[i - 1], curve[i]
		if speedFraction <= b[1] then
			return a[2] + (b[2] - a[2]) * (speedFraction - a[1]) / (b[1] - a[1])
		end
	end
	return curve[#curve][2]
end

-- Whether the car's own model scripts drive it rather than ChassisController.
function VehicleDefinitions.drivesItself(definition)
	return definition.Chassis == "Template"
end

-- Whether a wheel ("FL", "RR", ...) is driven under a drive layout.
function VehicleDefinitions.isDriven(definition, wheelKey)
	local front = string.sub(wheelKey, 1, 1) == "F"
	if definition.Drive == "AWD" then
		return true
	end
	if definition.Drive == "FWD" then
		return front
	end
	return not front
end

return VehicleDefinitions
