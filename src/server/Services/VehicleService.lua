-- Spawns the estate's cars and decides who may drive them (design.md 5.5).
--
-- Claims the VehicleTemplate tag: car models kept in ServerStorage, each with a VehicleId
-- attribute naming a VehicleDefinitions entry, one VehicleSeat, and wheel parts marked with a
-- Wheel attribute (FL, FR, RL, RR). A spawn clones the template and turns it into a constraint
-- chassis from the definition -- no parts are made: body parts are welded to the PrimaryPart (the
-- car's forward is its front face) and each wheel hangs on a CylindricalConstraint that slides for
-- suspension and spins as the drive motor, with a spring alongside. Front wheels steer by turning
-- their body-side attachment, which only the driver's client does.
--
-- Cars are put somewhere on request (VehicleRequested on the Bus, from GarageService). Network
-- ownership is the whole game: a driver of sufficient rank is given the car's assembly on sitting
-- down and it returns to the server, brakes on, when they stand up. A car going far faster than
-- it can is taken back from its driver.
--
-- A definition with Chassis = "Template" is a car that drives itself (an A-Chassis kit, kept as
-- downloaded by the owner's choice). For those this service only spawns the model -- still
-- anchored, faced by its driver's seat, because the kit builds its suspension where it finds the
-- car and unanchors it -- and turns away drivers below the required rank. Ownership, wheels and
-- speed are the kit's business.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared:WaitForChild("Access"))
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))
local VehicleDefinitions = require(Shared:WaitForChild("VehicleDefinitions"))
local VehicleState = require(Shared:WaitForChild("VehicleState"))

local VehicleService = {}

local LOG = "[VehicleService]"
local settings = Config.Vehicles
local WHEEL_KEYS = { FL = true, FR = true, RL = true, RR = true }

local templates = {} -- [vehicleId] = template model
local pending = {} -- [vehicleId] = cframe awaiting a template
local folder
local overSpeedSince = {} -- [vehicleId] = os.clock()

local function volumeOf(part)
	return part.Size.X * part.Size.Y * part.Size.Z
end

local function findWheels(model)
	local wheels, isWheel = {}, {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local key = descendant:GetAttribute(Attributes.Wheel)
			if WHEEL_KEYS[key] then
				table.insert(wheels, { part = descendant, key = key })
				isWheel[descendant] = true
			end
		end
	end
	return wheels, isWheel
end

local function findBody(model, isWheel)
	if model.PrimaryPart and not isWheel[model.PrimaryPart] then
		return model.PrimaryPart
	end
	local best
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") and not isWheel[descendant] then
			if not best or volumeOf(descendant) > volumeOf(best) then
				best = descendant
			end
		end
	end
	return best
end

-- The seat the driver uses: the only VehicleSeat, or the one marked DriverSeat.
local function driverSeatOf(model)
	local only, count = nil, 0
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("VehicleSeat") then
			if descendant:GetAttribute(Attributes.DriverSeat) then
				return descendant
			end
			only = descendant
			count = count + 1
		end
	end
	return count == 1 and only or nil
end

-- Checks a template is drivable; returns nil or the reason it is not.
local function problemWith(model)
	if not model:IsA("Model") then
		return "it is not a Model"
	end
	local id = model:GetAttribute(Attributes.VehicleId)
	local definition = VehicleDefinitions.byId[id]
	if not definition then
		return "its VehicleId (" .. tostring(id) .. ") is not in VehicleDefinitions"
	end
	if not driverSeatOf(model) then
		return "it has no VehicleSeat, or several and none with a " .. Attributes.DriverSeat .. " attribute"
	end
	if VehicleDefinitions.drivesItself(definition) then
		return nil
	end
	local wheels, isWheel = findWheels(model)
	if #wheels < 3 then
		return "it has " .. #wheels .. " parts with a Wheel attribute (FL, FR, RL, RR); it needs at least 3"
	end
	if not findBody(model, isWheel) then
		return "it has no body part besides its wheels"
	end
	return nil
end

local function wheelRadius(wheel, axle)
	local override = wheel:GetAttribute(Attributes.WheelRadius)
	if type(override) == "number" and override > 0 then
		return override
	end
	-- The axle is the wheel's longest-aligned local axis; the radius is half the larger other side.
	local localAxle = wheel.CFrame:VectorToObjectSpace(axle)
	local size = wheel.Size
	local ax, ay, az = math.abs(localAxle.X), math.abs(localAxle.Y), math.abs(localAxle.Z)
	if ax >= ay and ax >= az then
		return math.max(size.Y, size.Z) * 0.5
	elseif ay >= az then
		return math.max(size.X, size.Z) * 0.5
	end
	return math.max(size.X, size.Y) * 0.5
end

local function setWheelMotors(model, angularVelocity, torque)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("CylindricalConstraint") and descendant:GetAttribute(Attributes.Wheel) then
			descendant.AngularVelocity = angularVelocity
			descendant.MotorMaxTorque = torque
		end
	end
end

local function buildChassis(model, definition)
	local wheels, isWheel = findWheels(model)
	local body = findBody(model, isWheel)
	model.PrimaryPart = body

	-- Wheels must hang only from the constraints built here.
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			if isWheel[descendant.Part0] or isWheel[descendant.Part1] then
				descendant:Destroy()
			end
		end
	end

	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			if not isWheel[descendant] and descendant ~= body then
				descendant.Massless = true
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = body
				weld.Part1 = descendant
				weld.Parent = descendant
			end
		end
	end
	local bodyProps = body.CurrentPhysicalProperties
	body.CustomPhysicalProperties =
		PhysicalProperties.new(definition.Mass / volumeOf(body), bodyProps.Friction, bodyProps.Elasticity)

	local up = body.CFrame.UpVector
	local right = body.CFrame.RightVector
	local sprungPerWheel = definition.Mass / #wheels
	local sag = sprungPerWheel * Workspace.Gravity / definition.SuspensionStiffness

	for _, wheel in ipairs(wheels) do
		local part = wheel.part
		local radius = wheelRadius(part, right)
		part.Massless = false
		part.CanCollide = true
		part.CustomPhysicalProperties =
			PhysicalProperties.new(definition.WheelMass / volumeOf(part), definition.WheelFriction, 0, 100, 1)

		-- The body mount's X is the slide (up) and InclinationAngle 90 puts the spin axis on its Y
		-- (the axle). The constraint lines the hub's X up with that spin axis, so the hub's X is
		-- the axle.
		local bodyMount = Instance.new("Attachment")
		bodyMount.CFrame = body.CFrame:ToObjectSpace(CFrame.fromMatrix(part.Position, up, right))
		bodyMount:SetAttribute(Attributes.Wheel, wheel.key)
		bodyMount.Parent = body
		local hub = Instance.new("Attachment")
		hub.CFrame = part.CFrame:ToObjectSpace(CFrame.fromMatrix(part.Position, right, up))
		hub.Parent = part

		local axle = Instance.new("CylindricalConstraint")
		axle.Attachment0 = bodyMount
		axle.Attachment1 = hub
		axle.InclinationAngle = 90
		axle.LimitsEnabled = true
		axle.LowerLimit = -definition.SuspensionTravel * 0.5
		axle.UpperLimit = definition.SuspensionTravel * 0.5
		axle.AngularActuatorType = Enum.ActuatorType.Motor
		axle.AngularVelocity = 0
		axle.MotorMaxTorque = settings.ParkTorque
		axle:SetAttribute(Attributes.Wheel, wheel.key)
		axle:SetAttribute(Attributes.WheelRadius, radius)
		axle.Parent = part

		local top = Instance.new("Attachment")
		top.CFrame = body.CFrame:ToObjectSpace(CFrame.new(part.Position + up * settings.SpringLength))
		top.Parent = body
		local spring = Instance.new("SpringConstraint")
		spring.Attachment0 = top
		spring.Attachment1 = hub
		spring.Stiffness = definition.SuspensionStiffness
		spring.Damping = definition.SuspensionDamping
		spring.FreeLength = settings.SpringLength + sag
		spring.Parent = part

		-- Keep the wheel from grinding against nearby bodywork (wheel arches, sills).
		for _, other in ipairs(model:GetDescendants()) do
			if other:IsA("BasePart") and not isWheel[other] then
				local reach = radius * settings.WheelClearanceRadii + other.Size.Magnitude * 0.5
				if (other.Position - part.Position).Magnitude <= reach then
					local apart = Instance.new("NoCollisionConstraint")
					apart.Part0 = part
					apart.Part1 = other
					apart.Parent = part
				end
			end
		end
	end
	return body
end

-- A level frame at the driver's seat looking the way the car does. Seats may be reclined, so
-- forward is taken square to the seat's right side rather than from its look vector.
local function seatFacing(seat)
	local forward = Vector3.new(0, 1, 0):Cross(seat.CFrame.RightVector)
	if forward.Magnitude < 1e-3 then
		forward = seat.CFrame.LookVector
	end
	return CFrame.lookAt(seat.Position, seat.Position + forward.Unit)
end

-- Turns the car so `facing` (a frame on the car) faces the way `target` faces, resting the car's
-- lowest point on target.
local function placeCar(model, facing, target)
	local wanted = CFrame.new(target.Position) * target.Rotation
	model:PivotTo(wanted * facing:Inverse() * model:GetPivot())
	local boxCFrame, boxSize = model:GetBoundingBox()
	local bottom = boxCFrame.Position.Y - boxSize.Y * 0.5
	model:PivotTo(model:GetPivot() + Vector3.new(0, target.Position.Y + settings.SpawnClearance - bottom, 0))
end

local function release(vehicleId)
	local model = VehicleState.live[vehicleId]
	VehicleState.drivers[vehicleId] = nil
	overSpeedSince[vehicleId] = nil
	if model and model.PrimaryPart and model.PrimaryPart:IsDescendantOf(Workspace) then
		pcall(function()
			model.PrimaryPart:SetNetworkOwner(nil)
		end)
		setWheelMotors(model, 0, settings.ParkTorque)
	end
end

local function eject(seat)
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
end

local function watchSeat(vehicleId, model, seat, definition)
	seat.HeadsUpDisplay = false -- no HUD on the estate
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if VehicleState.live[vehicleId] ~= model then
			return
		end
		local humanoid = seat.Occupant
		local player = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)
		if not player then
			if humanoid then
				eject(seat) -- the estate's cars are not for NPCs or loose rigs
			end
			release(vehicleId)
			return
		end
		local rank = Access.rankOf(player)
		if not rank or not Access.allows(rank, definition.RequiredRank) then
			print(LOG, string.format("%s (%s) may not drive %s", player.Name, tostring(rank), definition.Name))
			eject(seat)
			return
		end
		VehicleState.drivers[vehicleId] = player
		if VehicleDefinitions.drivesItself(definition) then
			return -- the kit hands itself to the driver
		end
		local ok, err = pcall(function()
			model.PrimaryPart:SetNetworkOwner(player)
		end)
		if not ok then
			warn(LOG, "could not hand " .. definition.Name .. " to " .. player.Name .. ": " .. tostring(err))
		end
	end)
end

local function despawn(vehicleId)
	local model = VehicleState.live[vehicleId]
	VehicleState.live[vehicleId] = nil
	VehicleState.drivers[vehicleId] = nil
	overSpeedSince[vehicleId] = nil
	if model then
		model:Destroy()
	end
end

local function spawn(vehicleId, target)
	local definition = VehicleDefinitions.byId[vehicleId]
	local model = templates[vehicleId]:Clone()
	-- A clone carries the template's tag; drop it before the clone enters the DataModel.
	CollectionService:RemoveTag(model, Tags.VehicleTemplate)
	local seat = driverSeatOf(model)
	local selfDriven = VehicleDefinitions.drivesItself(definition)
	if selfDriven then
		placeCar(model, seatFacing(seat), target)
		if not model.PrimaryPart then
			model.PrimaryPart = seat -- GarageService measures parking from it
		end
	else
		local _, isWheel = findWheels(model)
		placeCar(model, findBody(model, isWheel).CFrame, target)
		buildChassis(model, definition)
	end
	seat:SetAttribute(Attributes.DriverSeat, true) -- lets ChassisController tell it from passenger seats
	model.Name = definition.Id
	model:SetAttribute(Attributes.VehicleId, vehicleId)
	despawn(vehicleId)
	model.Parent = folder
	CollectionService:AddTag(model, Tags.Vehicle)
	if not selfDriven then
		pcall(function()
			model.PrimaryPart:SetNetworkOwner(nil)
		end)
	end
	VehicleState.live[vehicleId] = model
	watchSeat(vehicleId, model, seat, definition)
	print(LOG, definition.Name .. " is ready")
end

local function onRequested(vehicleId, target, player)
	local definition = VehicleDefinitions.byId[vehicleId]
	if not definition then
		warn(LOG, "no VehicleDefinitions entry " .. tostring(vehicleId))
		return
	end
	if VehicleState.drivers[vehicleId] then
		print(LOG, definition.Name .. " is being driven; it stays where it is")
		return
	end
	if not templates[vehicleId] then
		pending[vehicleId] = target
		print(
			LOG,
			string.format(
				"waiting for a %s model with VehicleId=%s to bring out %s",
				Tags.VehicleTemplate,
				vehicleId,
				definition.Name
			)
		)
		return
	end
	local ok, err = pcall(spawn, vehicleId, target)
	if not ok then
		warn(LOG, "could not bring out " .. definition.Name .. ": " .. tostring(err))
		return
	end
	if player then
		print(LOG, string.format("%s had %s brought round", player.Name, definition.Name))
	end
end

local function claimTemplate(model)
	local problem = problemWith(model)
	if problem then
		warn(LOG, model:GetFullName() .. " is tagged " .. Tags.VehicleTemplate .. " but " .. problem)
		return
	end
	if model:IsDescendantOf(Workspace) then
		warn(LOG, model:GetFullName() .. " is a template in Workspace -- keep templates in ServerStorage")
	end
	local id = model:GetAttribute(Attributes.VehicleId)
	templates[id] = model
	print(LOG, "template for " .. VehicleDefinitions.byId[id].Name .. " found")
	local target = pending[id]
	if target then
		pending[id] = nil
		onRequested(id, target, nil)
	end
end

local function check()
	for vehicleId, model in pairs(VehicleState.live) do
		local body = model.PrimaryPart
		if not body or not body:IsDescendantOf(Workspace) then
			despawn(vehicleId)
		elseif body.Position.Y < Workspace.FallenPartsDestroyHeight + settings.FellBelowMargin then
			print(LOG, model.Name .. " fell out of the world; it will be missing from its pad")
			despawn(vehicleId)
		else
			local driver = VehicleState.drivers[vehicleId]
			local definition = VehicleDefinitions.byId[vehicleId]
			local now = os.clock()
			local tooFast = not VehicleDefinitions.drivesItself(definition)
				and body.AssemblyLinearVelocity.Magnitude > definition.TopSpeed * settings.SpeedTolerance
			if driver and tooFast then
				overSpeedSince[vehicleId] = overSpeedSince[vehicleId] or now
				if now - overSpeedSince[vehicleId] > settings.SpeedGraceSeconds then
					warn(LOG, string.format("%s drove the %s impossibly fast; taking it back", driver.Name, model.Name))
					local seat = driverSeatOf(model)
					if seat then
						eject(seat)
					end
					release(vehicleId)
					body.AssemblyLinearVelocity = Vector3.zero
				end
			else
				overSpeedSince[vehicleId] = nil
			end
		end
	end
end

function VehicleService.start()
	folder = Instance.new("Folder")
	folder.Name = settings.FolderName
	folder.Parent = Workspace

	Bus.subscribe(Bus.Topics.VehicleRequested, onRequested)
	CollectionService:GetInstanceAddedSignal(Tags.VehicleTemplate):Connect(claimTemplate)
	CollectionService:GetInstanceRemovedSignal(Tags.VehicleTemplate):Connect(function(model)
		for id, template in pairs(templates) do
			if template == model then
				templates[id] = nil
			end
		end
	end)
	local existing = CollectionService:GetTagged(Tags.VehicleTemplate)
	for _, model in ipairs(existing) do
		claimTemplate(model)
	end
	if #existing == 0 then
		print(LOG, "waiting for models tagged " .. Tags.VehicleTemplate .. " in ServerStorage")
	end
	Players.PlayerRemoving:Connect(function(player)
		for id, driver in pairs(VehicleState.drivers) do
			if driver == player then
				release(id)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(settings.CheckSeconds)
			check()
		end
	end)
end

return VehicleService
