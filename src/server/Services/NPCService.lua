-- Spawns, owns and steps every member of staff from one loop (design.md 5.4).
--
-- Each NPC is stepped round-robin at Config.NPC.StepHz. Its schedule entry comes from StaffState
-- (written by ScheduleService); the entry's Task module runs through a small context handle, and
-- this service does the walking. Near a player an NPC is a physical Humanoid, simulated by the
-- server (never a client), walking with MoveTo. Far from every player it is anchored and slid
-- along its route, so routines carry on at the same pace with no physics cost.
--
-- Staff are built from a HumanoidDescription (Config.StaffAppearance) as R15 rigs, tagged
-- EstateStaff for NPCAnimator, and spawned at their Home place once a waypoint for it exists.
-- Animation is left to every client: this side only sets the StaffState attribute.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local NPCDefinitions = require(Shared:WaitForChild("NPCDefinitions"))
local NavGraph = require(Shared:WaitForChild("NavGraph"))
local StaffState = require(Shared:WaitForChild("StaffState"))
local Tags = require(Shared:WaitForChild("Tags"))

local TaskFolder = script.Parent.Parent:WaitForChild("NPCTasks")

local NPCService = {}

local LOG = "[NPCService]"
local settings = Config.NPC
local SKIN_PARTS = { "HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor" }

local tasks = {} -- [name] = module
local order = {} -- stepping order: array of npc
local byId = {} -- [staffId] = npc
local spawnAfter = {} -- [staffId] = os.clock() before which no spawn is attempted
local folder
local reported = {} -- one-off log lines already printed
local random = Random.new()

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
floorParams.IgnoreWater = true
floorParams.RespectCanCollide = true

local function reportOnce(key, message)
	if not reported[key] then
		reported[key] = true
		print(LOG, message)
	end
end

local function loadTasks()
	for _, module in ipairs(TaskFolder:GetChildren()) do
		if module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if
				ok
				and type(result) == "table"
				and type(result.start) == "function"
				and type(result.step) == "function"
				and type(result.stop) == "function"
			then
				tasks[module.Name] = result
			else
				warn(LOG, "task " .. module.Name .. " must return start, step and stop: " .. tostring(result))
			end
		end
	end
end

-- Geometry helpers ---------------------------------------------------------------------------

local function flatDirection(vector)
	local v = Vector3.new(vector.X, 0, vector.Z)
	if v.Magnitude < 1e-3 then
		return nil
	end
	return v.Unit
end

local function flatDistance(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function standHeight(npc)
	return npc.humanoid.HipHeight + npc.root.Size.Y * 0.5
end

-- Staff and players never count as floor.
local function refreshFloorFilter()
	local exclude = { folder }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	floorParams.FilterDescendantsInstances = exclude
end

local function floorAt(position, above)
	local origin = position + Vector3.new(0, above, 0)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -(above + settings.FloorProbeDepth), 0), floorParams)
	return hit and hit.Position.Y or nil
end

-- How high the root rides above the floor. The Humanoid's own figure differs from the rig's
-- nominal hip height, so it is measured whenever the NPC is standing under physics.
local function measureHover(npc)
	if npc.humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	local floor = floorAt(npc.root.Position, 0)
	if floor then
		local hover = npc.root.Position.Y - floor
		local nominal = standHeight(npc)
		if hover > nominal * 0.5 and hover < nominal * 2 then
			npc.hover = hover
		end
	end
end

local function feet(npc)
	return npc.root.Position - Vector3.new(0, npc.hover, 0)
end

local function yawOf(direction)
	return math.atan2(-direction.X, -direction.Z)
end

-- Stands the NPC on the real floor under a point, so sliding along a route follows steps and
-- slopes and waypoints need not sit exactly on the floor.
local function placeAt(npc, feetPosition, direction)
	local floor = floorAt(feetPosition, settings.FloorProbeUp) or feetPosition.Y
	local position = Vector3.new(feetPosition.X, floor + npc.hover, feetPosition.Z)
	local facing = direction and flatDirection(direction) or flatDirection(npc.root.CFrame.LookVector)
	npc.model:PivotTo(CFrame.new(position) * CFrame.Angles(0, yawOf(facing), 0))
end

-- Movement ------------------------------------------------------------------------------------

local function requestRoute(npc, node)
	npc.destination = node
	npc.pendingPlace = nil
	npc.route = nil
	npc.arrived = false
	npc.routeToken = npc.routeToken + 1
	local token = npc.routeToken
	task.spawn(function()
		local points, reason = NavGraph.route(feet(npc), node.part)
		if npc.routeToken ~= token or not npc.alive then
			return
		end
		if not points then
			warn(LOG, string.format("%s has no route to %s: %s", npc.def.Title, node.place or "?", reason))
			points = { node.position } -- walk straight there rather than stand frozen
		end
		npc.route = points
		npc.routeIndex = 1
		npc.bestDistance = math.huge
		npc.progressAt = os.clock()
	end)
end

local function finishRoute(npc)
	npc.route = nil
	npc.arrived = true
	if npc.near then
		npc.humanoid:Move(Vector3.zero)
	end
	Bus.publish(Bus.Topics.StaffArrived, npc.def.Id)
end

local function moveAlong(npc, dt)
	local route = npc.route
	if not route then
		return
	end
	local here = feet(npc)
	local target = route[npc.routeIndex]
	while target and flatDistance(here, target) <= settings.ArriveRadius do
		npc.routeIndex = npc.routeIndex + 1
		npc.bestDistance = math.huge
		npc.progressAt = os.clock()
		target = route[npc.routeIndex]
	end
	if not target then
		finishRoute(npc)
		return
	end
	local offset = target - here
	if npc.near then
		npc.humanoid:MoveTo(target)
		local distance = flatDistance(here, target)
		local now = os.clock()
		if distance < npc.bestDistance - settings.StuckProgress then
			npc.bestDistance = distance
			npc.progressAt = now
		elseif now - npc.progressAt > settings.StuckSeconds then
			-- Caught on something: step over to the point rather than walk on the spot.
			placeAt(npc, target, offset)
			npc.bestDistance = math.huge
			npc.progressAt = now
		end
	else
		local length = offset.Magnitude
		local stride = math.min(length, npc.humanoid.WalkSpeed * dt)
		placeAt(npc, here + offset / length * stride, offset)
	end
end

local function turn(npc, dt)
	local want = npc.faceDirection
	if not want or npc.route then
		return
	end
	local current = yawOf(flatDirection(npc.root.CFrame.LookVector) or want)
	local delta = (yawOf(want) - current + math.pi) % (2 * math.pi) - math.pi
	if math.abs(delta) < 0.01 then
		npc.faceDirection = nil
		return
	end
	local stepAngle = math.clamp(delta, -settings.TurnSpeed * dt, settings.TurnSpeed * dt)
	npc.model:PivotTo(CFrame.new(npc.root.Position) * CFrame.Angles(0, current + stepAngle, 0))
end

local function nearestPlayerDistance(position)
	local best = math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			best = math.min(best, (root.Position - position).Magnitude)
		end
	end
	return best
end

local function setNear(npc, near)
	if npc.near == near then
		return
	end
	npc.near = near
	npc.root.Anchored = not near
	if near then
		-- Simulated by the server: a nearby client must never own a member of staff.
		pcall(function()
			npc.root:SetNetworkOwner(nil)
		end)
	end
end

-- Task context --------------------------------------------------------------------------------

local function makeContext(npc)
	local ctx = { id = npc.def.Id, definition = npc.def, memory = {}, random = npc.random }

	function ctx.placeNodes(place)
		return NavGraph.placeNodes(place)
	end

	function ctx.goTo(node)
		requestRoute(npc, node)
	end

	-- Goes to the first waypoint of a place. If the place has none yet, keeps trying.
	function ctx.goToPlace(place)
		local node = place and NavGraph.placeNodes(place)[1]
		if node then
			requestRoute(npc, node)
			return node
		end
		npc.pendingPlace = place
		if place then
			reportOnce(
				"place:" .. place,
				string.format("waiting for an %s with Place=%s (%s)", Tags.NPCWaypoint, place, npc.def.Title)
			)
		end
		return nil
	end

	-- Stops where it stands, abandoning any route in progress.
	function ctx.halt()
		npc.routeToken = npc.routeToken + 1
		npc.route = nil
		npc.pendingPlace = nil
		npc.arrived = true
		if npc.near then
			npc.humanoid:Move(Vector3.zero)
		end
	end

	function ctx.arrived()
		return npc.arrived and npc.route == nil and npc.pendingPlace == nil
	end

	function ctx.rest(state)
		npc.restState = state
	end

	function ctx.faceStation()
		if npc.destination then
			npc.faceDirection = npc.destination.facing
		end
	end

	function ctx.faceToward(position)
		npc.faceDirection = flatDirection(position - npc.root.Position) or npc.faceDirection
	end

	function ctx.playersWithin(radius)
		local found = {}
		local here = npc.root.Position
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - here).Magnitude <= radius then
				table.insert(found, player)
			end
		end
		return found
	end

	function ctx.operateDoor(doorId, open)
		Bus.publish(Bus.Topics.DoorCommand, doorId, open, npc.def.Id)
	end

	function ctx.now()
		return os.clock()
	end

	return ctx
end

local function callTask(npc, method, dt)
	local ok, err = pcall(npc.task[method], npc.ctx, dt)
	if ok then
		return
	end
	warn(LOG, string.format("%s task %s.%s failed: %s", npc.def.Title, npc.entry.Task, method, tostring(err)))
	if npc.task ~= tasks.Idle and tasks.Idle then
		npc.task = tasks.Idle
		npc.ctx.memory = {}
		pcall(tasks.Idle.start, npc.ctx)
	end
end

local function assign(npc, entry)
	if npc.task then
		callTask(npc, "stop")
	end
	local module = tasks[entry.Task]
	if not module then
		reportOnce("task:" .. tostring(entry.Task), "no task module named " .. tostring(entry.Task) .. "; idling")
		module = tasks.Idle
	end
	npc.entry = entry
	npc.task = module
	npc.ctx.entry = entry
	npc.ctx.memory = {}
	npc.restState = "Idle"
	npc.faceDirection = nil
	npc.pendingPlace = nil
	callTask(npc, "start")
	Bus.publish(Bus.Topics.StaffTaskStarted, npc.def.Id, entry.Task)
end

-- Lifecycle -----------------------------------------------------------------------------------

local function buildRig(def)
	local look = Config.StaffAppearance[def.Appearance or def.Id] or {}
	local description = Instance.new("HumanoidDescription")
	for property, value in pairs(look.Description or {}) do
		description[property] = value
	end
	if look.SkinColor then
		for _, property in ipairs(SKIN_PARTS) do
			description[property] = look.SkinColor
		end
	end
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		return nil, model
	end
	return model
end

local function despawn(npc)
	npc.alive = false
	npc.routeToken = npc.routeToken + 1
	if npc.task then
		callTask(npc, "stop")
	end
	for i, other in ipairs(order) do
		if other == npc then
			table.remove(order, i)
			break
		end
	end
	byId[npc.def.Id] = nil
	spawnAfter[npc.def.Id] = os.clock() + settings.RespawnSeconds
	if npc.model.Parent then
		npc.model:Destroy()
	end
end

local function spawn(def, homeNode)
	local model, err = buildRig(def)
	if not model then
		return false, err
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		model:Destroy()
		return false, "the built rig has no Humanoid or HumanoidRootPart"
	end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy() -- animation is NPCAnimator's job, on every client
		end
	end
	model.Name = def.Id
	humanoid.DisplayName = def.Name
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.WalkSpeed = def.WalkSpeed or settings.WalkSpeed
	humanoid.BreakJointsOnDeath = false
	for _, state in ipairs(settings.DisabledStates) do
		humanoid:SetStateEnabled(state, false)
	end
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end
	model:SetAttribute(Attributes.StaffId, def.Id)
	model:SetAttribute(Attributes.StaffState, "Idle")
	-- Speaking to staff is DialogueService's; the prompt is made here because the model is ours.
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SpeakPrompt"
	prompt.ObjectText = def.Name
	prompt.ActionText = Config.Dialogue.ActionText
	prompt.MaxActivationDistance = Config.Dialogue.PromptDistance
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(Attributes.ActionId, "Converse")
	prompt.Parent = root
	root.Anchored = true

	local npc = {
		def = def,
		model = model,
		humanoid = humanoid,
		root = root,
		alive = true,
		near = false,
		arrived = true,
		routeToken = 0,
		restState = "Idle",
		pendingRetryAt = 0,
		lastStep = os.clock(),
		random = Random.new(random:NextInteger(1, 2 ^ 30)),
	}
	npc.hover = standHeight(npc)
	npc.ctx = makeContext(npc)
	npc.destination = homeNode
	placeAt(npc, homeNode.position, homeNode.facing)
	model.Parent = folder
	CollectionService:AddTag(model, Tags.Staff)

	byId[def.Id] = npc
	table.insert(order, npc)
	print(LOG, string.format("%s (%s) is on duty", def.Name, def.Title))
	return true
end

local function needsRespawn(npc)
	if not npc.model.Parent or not npc.root.Parent or npc.humanoid.Health <= 0 then
		return true
	end
	return npc.root.Position.Y < Workspace.FallenPartsDestroyHeight + settings.FellBelowMargin
end

local function step(npc)
	local now = os.clock()
	local dt = now - npc.lastStep
	npc.lastStep = now

	if needsRespawn(npc) then
		warn(LOG, npc.def.Title .. " was lost (removed, killed or fell); respawning at home")
		despawn(npc)
		return
	end

	local entry = StaffState.conversations[npc.def.Id] or StaffState.assignments[npc.def.Id] or npc.def.Default
	if entry ~= npc.entry then
		assign(npc, entry)
	end
	if npc.pendingPlace and now >= npc.pendingRetryAt then
		npc.pendingRetryAt = now + settings.SpawnRetrySeconds
		npc.ctx.goToPlace(npc.pendingPlace)
	end

	setNear(npc, nearestPlayerDistance(npc.root.Position) <= settings.PhysicsRadius)
	if npc.near then
		measureHover(npc)
	end
	callTask(npc, "step", dt)
	moveAlong(npc, dt)
	turn(npc, dt)

	local state = npc.route and "Walk" or npc.restState
	if npc.model:GetAttribute(Attributes.StaffState) ~= state then
		npc.model:SetAttribute(Attributes.StaffState, state)
	end
end

local function spawnLoop()
	local roster = {}
	for i, def in ipairs(NPCDefinitions.Staff) do
		if i <= settings.MaxStaff then
			table.insert(roster, def)
		else
			warn(LOG, def.Title .. " is over the cap of " .. settings.MaxStaff .. " staff and will not be spawned")
		end
	end
	while true do
		for _, def in ipairs(roster) do
			if not byId[def.Id] and os.clock() >= (spawnAfter[def.Id] or 0) then
				local home = NavGraph.placeNodes(def.Home)[1]
				if not home then
					reportOnce(
						"home:" .. def.Id,
						string.format(
							"waiting for an %s with Place=%s to spawn the %s",
							Tags.NPCWaypoint,
							def.Home,
							def.Title
						)
					)
				else
					local ok, err = spawn(def, home)
					if not ok then
						warn(LOG, string.format("could not build the %s: %s", def.Title, tostring(err)))
						spawnAfter[def.Id] = os.clock() + settings.CharacterBuildRetrySeconds
					end
				end
			end
		end
		task.wait(settings.SpawnRetrySeconds)
	end
end

function NPCService.start()
	loadTasks()
	if not tasks.Idle then
		warn(LOG, "no Idle task module -- staff cannot fall back when a task fails")
	end
	folder = Instance.new("Folder")
	folder.Name = settings.FolderName
	folder.Parent = Workspace

	local cursor = 0
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		local count = #order
		if count == 0 then
			accumulator = 0
			return
		end
		accumulator = accumulator + dt
		refreshFloorFilter()
		local interval = 1 / (settings.StepHz * count)
		local budget = count -- at most one pass over the household per frame
		while accumulator >= interval and budget > 0 do
			accumulator = accumulator - interval
			budget = budget - 1
			if #order == 0 then
				break -- the last NPC was despawned this frame
			end
			cursor = cursor % #order + 1
			step(order[cursor])
		end
		accumulator = math.min(accumulator, interval)
	end)

	task.spawn(spawnLoop)
	print(
		LOG,
		string.format("started -- %d task modules, stepping at %dHz each", #TaskFolder:GetChildren(), settings.StepHz)
	)
end

return NPCService
