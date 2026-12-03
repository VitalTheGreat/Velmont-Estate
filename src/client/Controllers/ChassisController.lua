-- Drives the car the local player is sitting in (design.md 5.5). Runs only for the driver, who
-- owns the car's physics while seated; VehicleService takes it back when they stand up.
--
-- Reads the VehicleSeat's throttle and steer, which Roblox fills from keyboard, gamepad and touch.
-- Gear logic is an automatic's: pressing against the direction of travel brakes, and once the car
-- has stopped the same pedal selects reverse (or drive again). Drive torque follows the
-- definition's torque curve against road speed and goes only to the driven wheels; brakes act on
-- every wheel. Steering turns the front axles, with less lock at speed. Cars that bring their own
-- drive scripts (Chassis = "Template") are left to them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))
local VehicleDefinitions = require(Shared:WaitForChild("VehicleDefinitions"))

local ChassisController = {}

local settings = Config.Chassis
local localPlayer = Players.LocalPlayer
local current -- the car being driven: { model, seat, body, definition, wheels, gear, steer }

local function carOf(seat)
	local model = seat:FindFirstAncestorWhichIsA("Model")
	while model and not CollectionService:HasTag(model, Tags.Vehicle) do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return model
end

local function bind(seat, model)
	local definition = VehicleDefinitions.byId[model:GetAttribute(Attributes.VehicleId)]
	if not definition or not model.PrimaryPart or VehicleDefinitions.drivesItself(definition) then
		return nil -- a car with its own drive scripts is left to them
	end
	local wheels, driven = {}, 0
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("CylindricalConstraint") then
			local key = descendant:GetAttribute(Attributes.Wheel)
			if key then
				local wheel = {
					constraint = descendant,
					key = key,
					front = string.sub(key, 1, 1) == "F",
					driven = VehicleDefinitions.isDriven(definition, key),
					radius = descendant:GetAttribute(Attributes.WheelRadius) or 1,
					mount = descendant.Attachment0,
				}
				wheel.base = wheel.mount.CFrame
				if wheel.driven then
					driven = driven + 1
				end
				table.insert(wheels, wheel)
			end
		end
	end
	return {
		model = model,
		seat = seat,
		body = model.PrimaryPart,
		definition = definition,
		wheels = wheels,
		driven = math.max(driven, 1),
		gear = "D",
		steer = 0,
	}
end

local function unbind()
	for _, wheel in ipairs(current.wheels) do
		if wheel.mount.Parent then
			wheel.mount.CFrame = wheel.base
		end
	end
	current = nil
end

local function drive(dt)
	local car = current
	local definition = car.definition
	local throttle = car.seat.ThrottleFloat
	local steerInput = car.seat.SteerFloat
	local forwardSpeed = car.body.AssemblyLinearVelocity:Dot(car.body.CFrame.LookVector)
	local speed = math.abs(forwardSpeed)

	if speed < settings.StopSpeed then
		if throttle < 0 then
			car.gear = "R"
		elseif throttle > 0 then
			car.gear = "D"
		end
	end
	local braking = (car.gear == "D" and throttle < 0) or (car.gear == "R" and throttle > 0)
	local holding = throttle == 0 and speed < settings.StopSpeed
	local topSpeed = car.gear == "D" and definition.TopSpeed or definition.ReverseSpeed
	local direction = car.gear == "D" and 1 or -1
	local pull = VehicleDefinitions.torqueAt(definition, math.min(1, speed / topSpeed))
		* definition.PeakTorque
		* math.abs(throttle)
		/ car.driven

	for _, wheel in ipairs(car.wheels) do
		local constraint = wheel.constraint
		if braking or holding then
			constraint.AngularVelocity = 0
			constraint.MotorMaxTorque = definition.BrakeTorque
		elseif throttle == 0 or not wheel.driven then
			constraint.AngularVelocity = 0
			constraint.MotorMaxTorque = settings.CoastTorque
		else
			constraint.AngularVelocity = settings.MotorSign * direction * topSpeed / wheel.radius
			constraint.MotorMaxTorque = pull
		end
	end

	local lock = math.rad(definition.SteerAngle)
		* (1 - math.min(1, speed / definition.TopSpeed) * settings.SteerSpeedFalloff)
	local target = steerInput * lock
	local maxStep = settings.SteerRate * lock * dt
	car.steer = car.steer + math.clamp(target - car.steer, -maxStep, maxStep)
	for _, wheel in ipairs(car.wheels) do
		if wheel.front then
			-- The mount's X axis is vertical, so turning about X steers the axle.
			wheel.mount.CFrame = wheel.base * CFrame.Angles(-car.steer * settings.SteerSign, 0, 0)
		end
	end
end

local function step(dt)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local model = seat and seat:IsA("VehicleSeat") and seat:GetAttribute(Attributes.DriverSeat) and carOf(seat)
	if current and (not model or current.model ~= model or not current.body.Parent) then
		unbind()
	end
	if model and not current then
		current = bind(seat, model)
	end
	if current then
		drive(dt)
	end
end

function ChassisController.start()
	RunService.Heartbeat:Connect(step)
end

return ChassisController
