-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again: it
-- rebuilds Workspace.Household from scratch.
--
-- Gives the staff somewhere to be (design.md 5.4): NPCWaypoint parts carrying a Place, and chains
-- of plain waypoints joining them, laid along routes PathfindingService finds through the real
-- house and grounds -- so every place is reachable on the graph and nothing is guessed.
--
-- Only places a walker can reach from the entrance hall today are used: the west wing and the
-- sunken bar sit behind doors that are not yet tagged EstateDoor, and the gardens below the east
-- terrace and the clay range have no walkable way down. Places there can be added the same way
-- once they connect.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")

-- Each place: one or more spots (X, Z); a place with several is worked spot by spot (Tend).
local PLACES = {
	EntranceHall = { { 520, 372 }, { 528, 384 } },
	ButlerPantry = { { 650, 480 } },
	Kitchen = { { 680, 400 }, { 672, 412 } },
	EastWing = { { 660, 470 }, { 688, 424 }, { 668, 446 } },
	Lawn = { { 540, -60 }, { 600, -60 }, { 600, -160 }, { 540, -160 } },
	Parterre = { { 650, -200 }, { 640, -240 } }, -- the beds along the lawn's east side, for now
	Cottage = { { 430, -600 } },
	Gatehouse = { { 420, -660 } },
	MainGate = { { 400, -690 } },
}
-- Routes walked between places; each is laid with waypoints along the path found.
local ROUTES = {
	{ "EntranceHall", "ButlerPantry" },
	{ "EntranceHall", "Kitchen" },
	{ "ButlerPantry", "EastWing" },
	{ "EntranceHall", "Lawn" },
	{ "Lawn", "Parterre" },
	{ "Lawn", "Cottage" },
	{ "Cottage", "Gatehouse" },
	{ "Gatehouse", "MainGate" },
}
local SPACING = 28 -- studs between waypoints along a route; well inside Config.Pathing.LinkRadius
local AGENT = { AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false } -- Config.Pathing.OffGraphAgent

local old = Workspace:FindFirstChild("Household")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "Household"
folder.Parent = Workspace

local nodes = {}

local function floorAt(x, z)
	local hit = Workspace:Raycast(Vector3.new(x, 915, z), Vector3.new(0, -40, 0))
	assert(hit, string.format("no floor at (%d, %d)", x, z))
	return hit.Position
end

-- Whether a walker's line at waist height runs clear between a and b, tested both ways: a ray
-- that starts inside a part does not hit it, and NavGraph tests each pair in only one direction.
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.FilterDescendantsInstances = { folder }
sightParams.RespectCanCollide = true -- as NavGraph sees it: a walker passes through what does not collide
local function clear(a, b)
	local lift = Vector3.new(0, 3, 0)
	return Workspace:Raycast(a + lift, b - a, sightParams) == nil
		and Workspace:Raycast(b + lift, a - b, sightParams) == nil
end

local function floorOf(part)
	return part.Position - Vector3.new(0, 0.5, 0)
end

-- Routes never share waypoints: one reused from another route can sit where the next point along
-- this route is out of sight, which breaks the chain. Where routes overlap, the graph links them.
local function waypoint(position, place)
	local part = Instance.new("Part")
	part.Name = place or "Waypoint"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = position + Vector3.new(0, 0.5, 0)
	if place then
		part:SetAttribute("Place", place)
	end
	part.Parent = folder
	CollectionService:AddTag(part, "NPCWaypoint")
	table.insert(nodes, part)
	return part
end

local spots = {}
for place, list in pairs(PLACES) do
	spots[place] = {}
	for _, spot in ipairs(list) do
		local position = floorAt(spot[1], spot[2])
		waypoint(position, place)
		table.insert(spots[place], position)
	end
end

-- Path corners hug obstacles to within the agent's radius, and a waypoint pressed against a column
-- cannot see past it. So a corner waypoint goes at the first spot near the corner that sees both
-- the waypoint before it and the next point along the path.
local NUDGES = { Vector3.zero }
for _, reach in ipairs({ 1.5, 3 }) do
	for step = 0, 7 do
		local angle = step * math.pi / 4
		table.insert(NUDGES, Vector3.new(math.cos(angle) * reach, 0, math.sin(angle) * reach))
	end
end
local function cornerSpot(here, last, nextPoint)
	for _, nudge in ipairs(NUDGES) do
		local hit = Workspace:Raycast(here + nudge + Vector3.new(0, 2, 0), Vector3.new(0, -4, 0), sightParams)
		local spot = hit and hit.Position
		if spot and clear(last, spot) and clear(spot, nextPoint) then
			return spot
		end
	end
	return here
end

-- A waypoint every SPACING studs, and one wherever the path turns out of sight of the last, so
-- each waypoint along a route sees the one before it and the graph links them.
local laid, failed = 0, {}
for _, route in ipairs(ROUTES) do
	local from, to = spots[route[1]][1], spots[route[2]][1]
	local path = PathfindingService:CreatePath(AGENT)
	path:ComputeAsync(from + Vector3.new(0, 3, 0), to + Vector3.new(0, 3, 0))
	if path.Status == Enum.PathStatus.Success then
		local points = path:GetWaypoints()
		local last, travelled = from, 0
		for i = 2, #points do
			local here = points[i].Position
			travelled = travelled + (here - points[i - 1].Position).Magnitude
			local nextPoint = points[i + 1] and points[i + 1].Position or to
			if i < #points and (travelled >= SPACING or not clear(last, nextPoint)) then
				last = floorOf(waypoint(cornerSpot(here, last, nextPoint)))
				travelled = 0
				laid = laid + 1
			end
		end
	else
		table.insert(failed, route[1] .. " -> " .. route[2] .. " (" .. path.Status.Name .. ")")
	end
	task.wait()
end

-- Check the result the way NavGraph will link it: every waypoint reachable from every other.
local reached = { [nodes[1]] = true }
local frontier = { nodes[1] }
while #frontier > 0 do
	local a = table.remove(frontier)
	for _, b in ipairs(nodes) do
		if not reached[b] and (a.Position - b.Position).Magnitude <= 60 and clear(floorOf(a), floorOf(b)) then
			reached[b] = true
			table.insert(frontier, b)
		end
	end
end
local cutOff = {}
for _, node in ipairs(nodes) do
	if not reached[node] then
		table.insert(cutOff, string.format("%s (%.0f, %.0f)", node.Name, node.Position.X, node.Position.Z))
	end
end

print(string.format("[SetupHousehold] %d waypoints (%d along routes)", #nodes, laid))
if #failed > 0 then
	warn("[SetupHousehold] no path for: " .. table.concat(failed, ", "))
end
if #cutOff > 0 then
	warn("[SetupHousehold] cut off from the graph: " .. table.concat(cutOff, ", "))
end
