-- The staff waypoint graph (design.md 5.4). PathingService feeds it the NPCWaypoint parts it
-- claims; NPCService asks it for routes. Server-side only.
--
-- Links are found, not drawn: two waypoints within Config.Pathing.LinkRadius with a clear sight
-- line between them are linked, plus any pair named in a waypoint's Links attribute (for stairs
-- and corners the sight test misses). Doors, staff and players never block a sight line, so a
-- closed door or a passer-by cannot cut the graph. Routes run A* over the links; Roblox's
-- pathfinding is used only to reach the graph from somewhere off it.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Attributes = require(script.Parent:WaitForChild("Attributes"))
local Config = require(script.Parent:WaitForChild("Config"))
local Tags = require(script.Parent:WaitForChild("Tags"))

local NavGraph = {}

local settings = Config.Pathing
local nodes = {} -- [part] = node
local dirty = false
local building = false
local stats = { nodes = 0, links = 0, isolated = 0, places = 0 }

local function stringAttribute(part, name)
	local value = part:GetAttribute(name)
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

local function flat(vector)
	local v = Vector3.new(vector.X, 0, vector.Z)
	if v.Magnitude < 1e-3 then
		return Vector3.new(0, 0, -1)
	end
	return v.Unit
end

local function newNode(part)
	return {
		part = part,
		position = part.Position - Vector3.new(0, part.Size.Y * 0.5, 0), -- the floor it rests on
		facing = flat(part.CFrame.LookVector),
		place = stringAttribute(part, Attributes.WaypointPlace),
		id = stringAttribute(part, Attributes.WaypointId),
		links = {}, -- [node] = cost
	}
end

function NavGraph.add(part)
	nodes[part] = newNode(part)
	dirty = true
end

function NavGraph.remove(part)
	if nodes[part] then
		nodes[part] = nil
		dirty = true
	end
end

local function sightParams()
	local exclude = {}
	for _, door in ipairs(CollectionService:GetTagged(Tags.Door)) do
		table.insert(exclude, door)
	end
	for _, staff in ipairs(CollectionService:GetTagged(Tags.Staff)) do
		table.insert(exclude, staff)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return params
end

local function clearBetween(a, b, params)
	local lift = Vector3.new(0, settings.LinkProbeHeight, 0)
	local from = a + lift
	return Workspace:Raycast(from, b + lift - from, params) == nil
end

local function rebuild()
	dirty = false
	local list = {}
	local byId = {}
	for _, node in pairs(nodes) do
		node.links = {}
		table.insert(list, node)
		if node.id then
			byId[node.id] = node
		end
	end
	local function link(a, b)
		local cost = (a.position - b.position).Magnitude
		a.links[b] = cost
		b.links[a] = cost
	end
	local params = sightParams()
	local tests = 0
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			if (a.position - b.position).Magnitude <= settings.LinkRadius then
				tests = tests + 1
				if clearBetween(a.position, b.position, params) then
					link(a, b)
				end
				if tests % settings.RebuildYieldEvery == 0 then
					task.wait()
				end
			end
		end
		local named = a.part:GetAttribute(Attributes.WaypointLinks)
		if type(named) == "string" then
			for id in string.gmatch(named, "[^,%s]+") do
				local b = byId[id]
				if b and b ~= a then
					link(a, b)
				end
			end
		end
	end

	local links, isolated, places = 0, 0, {}
	local placeCount = 0
	for _, node in ipairs(list) do
		local degree = 0
		for _ in pairs(node.links) do
			degree = degree + 1
		end
		links = links + degree
		if degree == 0 then
			isolated = isolated + 1
		end
		if node.place and not places[node.place] then
			places[node.place] = true
			placeCount = placeCount + 1
		end
	end
	stats = { nodes = #list, links = links / 2, isolated = isolated, places = placeCount }
end

-- Rebuilds the links if waypoints changed since the last build. May yield.
function NavGraph.build()
	while dirty or building do
		if building then
			task.wait()
		else
			building = true
			local ok, err = pcall(rebuild)
			building = false
			if not ok then
				warn("[NavGraph] rebuild failed: " .. tostring(err))
			end
		end
	end
	return stats
end

-- Every waypoint of a place, in a stable order (by WaypointId, then position).
function NavGraph.placeNodes(place)
	local found = {}
	for _, node in pairs(nodes) do
		if node.place == place then
			table.insert(found, node)
		end
	end
	table.sort(found, function(a, b)
		if a.id ~= b.id then
			return (a.id or "") < (b.id or "")
		end
		if a.position.X ~= b.position.X then
			return a.position.X < b.position.X
		end
		return a.position.Z < b.position.Z
	end)
	return found
end

function NavGraph.placeNames()
	local names, seen = {}, {}
	for _, node in pairs(nodes) do
		if node.place and not seen[node.place] then
			seen[node.place] = true
			table.insert(names, node.place)
		end
	end
	table.sort(names)
	return names
end

local function byDistance(position)
	local list = {}
	for _, node in pairs(nodes) do
		table.insert(list, node)
	end
	table.sort(list, function(a, b)
		return (a.position - position).Magnitude < (b.position - position).Magnitude
	end)
	return list
end

local function astar(start, goal)
	local open = { start }
	local inOpen = { [start] = true }
	local cameFrom = {}
	local g = { [start] = 0 }
	local f = { [start] = (start.position - goal.position).Magnitude }
	while #open > 0 do
		local best = 1
		for i = 2, #open do
			if f[open[i]] < f[open[best]] then
				best = i
			end
		end
		local current = table.remove(open, best)
		inOpen[current] = nil
		if current == goal then
			local path = { current }
			while cameFrom[current] do
				current = cameFrom[current]
				table.insert(path, 1, current)
			end
			return path
		end
		for neighbour, cost in pairs(current.links) do
			local tentative = g[current] + cost
			if g[neighbour] == nil or tentative < g[neighbour] then
				cameFrom[neighbour] = current
				g[neighbour] = tentative
				f[neighbour] = tentative + (neighbour.position - goal.position).Magnitude
				if not inOpen[neighbour] then
					inOpen[neighbour] = true
					table.insert(open, neighbour)
				end
			end
		end
	end
	return nil
end

local function offGraph(from, to)
	local path = PathfindingService:CreatePath(settings.OffGraphAgent)
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return nil
	end
	local points = {}
	for _, waypoint in ipairs(path:GetWaypoints()) do
		table.insert(points, waypoint.Position)
	end
	return points
end

local function describe(node)
	return node.id or node.place or node.part:GetFullName()
end

-- Floor points from `from` (a floor position) to the waypoint part `goalPart`, or nil and a
-- reason. Yields.
function NavGraph.route(from, goalPart)
	NavGraph.build()
	local goal = nodes[goalPart]
	if not goal then
		return nil, "the destination waypoint was removed"
	end
	local params = sightParams()
	if (goal.position - from).Magnitude <= settings.LinkRadius and clearBetween(from, goal.position, params) then
		return { goal.position }
	end

	local points = {}
	local ordered = byDistance(from)
	local start
	for i = 1, math.min(settings.StartCandidates, #ordered) do
		if clearBetween(from, ordered[i].position, params) then
			start = ordered[i]
			break
		end
	end
	if not start then
		start = ordered[1]
		local leg = start and offGraph(from, start.position)
		if not leg then
			return nil, "off the graph, with no path back to it"
		end
		for _, point in ipairs(leg) do
			table.insert(points, point)
		end
	end

	local path = astar(start, goal)
	if not path then
		return nil, string.format("no linked route from %s to %s", describe(start), describe(goal))
	end
	for _, node in ipairs(path) do
		table.insert(points, node.position)
	end
	return points
end

return NavGraph
