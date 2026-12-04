-- The dog (design.md 5.8). Claims EstateCompanion: a model whose PrimaryPart stands on the floor
-- facing the way he looks. The server decides where he is and what he is doing; each client
-- draws him there smoothly and poses him (CompanionController).
--
-- He follows the owner -- or whoever last called him, if they hold CallRank -- trotting to heel
-- and running when left far behind. When his person stops he sits, then lies down; if they stay
-- put long enough and a fire is lit nearby, he goes and sleeps in front of it. With nobody to
-- follow he goes to a lit fire, or home. He goes straight where the way is clear and by
-- pathfinding where it is not; where there is no way at all (a shut door) he sits and waits.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared:WaitForChild("Access"))
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local CompanionService = {}

local LOG = "[CompanionService]"
local settings = Config.Companion

local dog -- the claimed dog (one at a time); see claim
local litHearths = {} -- [hearth part] = true
local lastCall = {} -- [player] = os.clock()

local function flat(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

local function rootOf(player)
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildWhichIsA("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and humanoid and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function excluded()
	local list = { dog.model }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded()
	params.RespectCanCollide = true
	return params
end

-- The floor under a point, from a little above it (so he climbs stairs and steps).
local function floorAt(position, params)
	local hit = Workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	return hit and hit.Position
end

local function clearBetween(from, to, params)
	local lift = Vector3.new(0, 1.2, 0)
	return Workspace:Raycast(from + lift, (to + lift) - (from + lift), params) == nil
end

-- Whom he follows: whoever called him while they are still here, else the highest-ranked player
-- of FollowRank.
local function personOf()
	if dog.caller and dog.caller.Parent and rootOf(dog.caller) then
		return dog.caller
	end
	dog.caller = nil
	local best, bestLevel
	for _, player in ipairs(Players:GetPlayers()) do
		if Access.playerAllows(player, settings.FollowRank) and rootOf(player) then
			local level = Access.level(Access.rankOf(player))
			if not bestLevel or level > bestLevel then
				best, bestLevel = player, level
			end
		end
	end
	return best
end

local function hearthSpot(hearth)
	local out = flat(hearth.CFrame.LookVector)
	if out.Magnitude < 0.1 then
		out = Vector3.new(0, 0, -1)
	end
	return hearth.Position + out.Unit * settings.HearthSpot, hearth.Position
end

local function nearestLitHearth(near)
	local best, bestDistance
	for hearth in pairs(litHearths) do
		if hearth.Parent then
			local distance = (hearth.Position - near).Magnitude
			if distance <= settings.HearthRange and (not bestDistance or distance < bestDistance) then
				best, bestDistance = hearth, distance
			end
		end
	end
	return best
end

local function setState(state)
	if dog.state ~= state then
		dog.state = state
		dog.model:SetAttribute(Attributes.CompanionState, state)
	end
end

local function setSpeed(speed)
	local rounded = math.floor(speed + 0.5)
	if dog.model:GetAttribute(Attributes.CompanionSpeed) ~= rounded then
		dog.model:SetAttribute(Attributes.CompanionSpeed, rounded)
	end
end

-- Pathfinding runs on its own thread; the step uses whatever route it last found.
local function plan(goal)
	if dog.planning then
		return
	end
	dog.planning = true
	dog.plannedAt = os.clock()
	local from = dog.position
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 1,
			AgentHeight = 2.5,
			AgentCanJump = false,
			WaypointSpacing = 4,
		})
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		dog.planning = false
		if ok and path.Status == Enum.PathStatus.Success then
			local points = {}
			for _, waypoint in ipairs(path:GetWaypoints()) do
				table.insert(points, waypoint.Position)
			end
			dog.route = { points = points, index = 2, goal = goal }
			dog.stuckSince = nil
		else
			dog.route = nil
			dog.stuckSince = dog.stuckSince or os.clock()
		end
	end)
end

-- The next point to head for on the way to `goal`, or nil while there is no way yet.
local function nextPoint(goal, params)
	if clearBetween(dog.position, goal, params) then
		dog.route = nil
		dog.stuckSince = nil
		return goal
	end
	local route = dog.route
	if not route or (route.goal - goal).Magnitude > settings.FollowBeyond then
		if not dog.planning and (not dog.plannedAt or os.clock() - dog.plannedAt > settings.RepathSeconds) then
			plan(goal)
		end
		if not route then
			return nil
		end
	end
	while route.points[route.index] and flat(route.points[route.index] - dog.position).Magnitude < 1.2 do
		route.index = route.index + 1
	end
	return route.points[route.index] or goal
end

local function turnToward(direction, dt)
	if direction.Magnitude < 0.01 then
		return
	end
	local want = math.atan2(-direction.X, -direction.Z)
	local delta = (want - dog.yaw + math.pi) % (2 * math.pi) - math.pi
	local most = settings.TurnRate * dt
	dog.yaw = dog.yaw + math.clamp(delta, -most, most)
end

local function place()
	dog.model:PivotTo(CFrame.new(dog.position) * CFrame.Angles(0, dog.yaw, 0))
end

-- Walks toward `goal`; true once within `arrive`.
local function walk(goal, arrive, run, dt, params)
	if flat(goal - dog.position).Magnitude <= arrive then
		setSpeed(0)
		return true
	end
	local point = nextPoint(goal, params)
	if not point then
		setSpeed(0)
		if dog.stuckSince and os.clock() - dog.stuckSince > settings.StuckSeconds then
			setState("Wait")
			turnToward(flat(goal - dog.position), dt)
			place()
		end
		return false
	end
	setState("Follow")
	local speed = run and settings.RunSpeed or settings.TrotSpeed
	local direction = flat(point - dog.position)
	local step = math.min(speed * dt, direction.Magnitude)
	if direction.Magnitude > 0.01 then
		local moved = dog.position + direction.Unit * step
		local floor = floorAt(moved, params)
		dog.position = floor or moved
	end
	turnToward(direction, dt)
	setSpeed(speed)
	place()
	return false
end

local function rest(state, faceToward, dt)
	setSpeed(0)
	setState(state)
	if faceToward then
		turnToward(flat(faceToward - dog.position), dt)
	end
	place()
end

-- With nobody about he goes to the fire nearest home, or any fire at all.
local function hearthForNobody()
	return nearestLitHearth(dog.home.Position) or next(litHearths)
end

local function step(dt)
	local params = rayParams()
	local now = os.clock()
	local person = personOf()
	if person ~= dog.person then
		dog.person = person
		dog.stillSince = now
		dog.lastSeen = nil
		print(
			LOG,
			person and (settings.Name .. " is with " .. person.Name) or (settings.Name .. " has nobody to follow")
		)
	end

	if not person then
		local hearth = hearthForNobody()
		if hearth then
			local spot, fire = hearthSpot(hearth)
			if walk(spot, 0.8, false, dt, params) then
				rest("Sleep", fire, dt)
			end
		elseif walk(dog.home.Position, 0.8, false, dt, params) then
			rest("Lie", dog.home.Position + dog.home.LookVector, dt)
		end
		return
	end

	local at = rootOf(person).Position
	if not dog.lastSeen or flat(at - dog.lastSeen).Magnitude > settings.StillTolerance then
		dog.lastSeen = at
		dog.stillSince = now
	end
	local still = now - dog.stillSince
	local away = flat(at - dog.position).Magnitude

	local hearth = still >= settings.SleepSeconds and not dog.called and nearestLitHearth(at)
	if hearth then
		local spot, fire = hearthSpot(hearth)
		if walk(spot, 0.8, false, dt, params) then
			rest("Sleep", fire, dt)
		end
		return
	end

	if dog.following or away > settings.FollowBeyond then
		dog.following = true
		local run = dog.called or away > settings.RunBeyond
		local ground = floorAt(at, params) or at
		if walk(ground, settings.HeelDistance, run, dt, params) then
			dog.following = false
			dog.called = false
		end
		return
	end

	if still >= settings.LieSeconds then
		rest("Lie", at, dt)
	elseif still >= settings.SitSeconds then
		rest("Sit", at, dt)
	else
		rest("Heel", at, dt)
	end
end

local function claim(model)
	if dog or not model:IsA("Model") or not model.PrimaryPart then
		if model:IsA("Model") and not model.PrimaryPart then
			warn(LOG, model:GetFullName() .. " is tagged " .. Tags.Companion .. " but has no PrimaryPart")
		end
		return
	end
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	local pivot = model:GetPivot()
	local home = model:GetAttribute(Attributes.CompanionHome)
	if typeof(home) ~= "CFrame" then
		home = pivot
	end
	local look = flat(pivot.LookVector)
	dog = {
		model = model,
		position = pivot.Position,
		yaw = math.atan2(-look.X, -look.Z),
		home = home,
		stillSince = os.clock(),
	}
	setState("Lie")
	setSpeed(0)
	print(LOG, string.format("%s is home at %s", settings.Name, tostring(home.Position)))
end

local function release(model)
	if dog and dog.model == model then
		dog = nil
	end
end

function CompanionService.start()
	CollectionService:GetInstanceAddedSignal(Tags.Companion):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Companion):Connect(release)
	for _, model in ipairs(CollectionService:GetTagged(Tags.Companion)) do
		claim(model)
	end
	Bus.subscribe(Bus.Topics.HearthChanged, function(hearth, isLit)
		litHearths[hearth] = isLit and true or nil
	end)
	Net.handle("CompanionCall", function(player)
		if not dog or not Access.playerAllows(player, settings.CallRank) or not rootOf(player) then
			return false
		end
		local last = lastCall[player]
		if last and os.clock() - last < settings.CallCooldownSeconds then
			return false
		end
		lastCall[player] = os.clock()
		dog.caller = player
		dog.called = true
		dog.following = true
		print(LOG, player.Name .. " called " .. settings.Name)
		return true
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastCall[player] = nil
	end)
	task.spawn(function()
		local interval = 1 / settings.StepHz
		local last = os.clock()
		while true do
			task.wait(interval)
			local now = os.clock()
			if dog and dog.model.Parent then
				local ok, err = pcall(step, math.min(now - last, 0.5))
				if not ok then
					warn(LOG, err)
				end
			end
			last = now
		end
	end)
	if not dog then
		print(LOG, "waiting for a model tagged " .. Tags.Companion .. " (studio/SetupCompanion.lua)")
	end
	print(LOG, "started")
end

return CompanionService
