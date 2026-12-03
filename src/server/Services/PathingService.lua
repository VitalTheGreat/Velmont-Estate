-- Claims the NPCWaypoint tag (design.md 5.4, 6.1) and feeds the shared NavGraph, which
-- NPCService routes over. Waypoints are markers, not furniture: on the server they are made
-- invisible and taken out of collision and queries, so they never block a sight line or a guest.
--
-- A waypoint is a small part resting flat on the floor, its front face the direction staff face
-- when they stop there. Attributes: Place (required to be a destination), WaypointId and Links
-- (optional; see Attributes). After waypoints change the graph is rebuilt once things go quiet,
-- and its shape is logged so badly placed markers show up in the output.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local NavGraph = require(Shared:WaitForChild("NavGraph"))
local Tags = require(Shared:WaitForChild("Tags"))

local PathingService = {}

local LOG = "[PathingService]"
local settings = Config.Pathing
local watched = {} -- [part] = attribute connection
local reportToken = 0

local function scheduleReport()
	reportToken = reportToken + 1
	local token = reportToken
	task.delay(settings.ReportDelaySeconds, function()
		if token ~= reportToken then
			return
		end
		local stats = NavGraph.build()
		print(
			LOG,
			string.format(
				"graph: %d waypoints, %d links, %d places (%s)",
				stats.nodes,
				stats.links,
				stats.places,
				table.concat(NavGraph.placeNames(), ", ")
			)
		)
		if stats.isolated > 0 then
			warn(LOG, string.format("%d waypoint(s) have no links -- move them into sight of another", stats.isolated))
		end
	end)
end

local function claim(instance)
	if watched[instance] then
		return
	end
	if not instance:IsA("BasePart") then
		warn(LOG, instance:GetFullName() .. " is tagged " .. Tags.NPCWaypoint .. " but is not a part")
		return
	end
	instance.Anchored = true
	instance.CanCollide = false
	instance.CanTouch = false
	instance.CanQuery = false
	instance.Transparency = 1
	NavGraph.add(instance)
	watched[instance] = instance.AttributeChanged:Connect(function()
		NavGraph.add(instance)
		scheduleReport()
	end)
	scheduleReport()
end

local function release(instance)
	local connection = watched[instance]
	if not connection then
		return
	end
	connection:Disconnect()
	watched[instance] = nil
	NavGraph.remove(instance)
	scheduleReport()
end

function PathingService.start()
	CollectionService:GetInstanceAddedSignal(Tags.NPCWaypoint):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.NPCWaypoint):Connect(release)
	local existing = CollectionService:GetTagged(Tags.NPCWaypoint)
	for _, instance in ipairs(existing) do
		claim(instance)
	end
	if #existing == 0 then
		print(
			LOG,
			"waiting for parts tagged " .. Tags.NPCWaypoint .. " -- staff stay unspawned until their home exists"
		)
	end
end

return PathingService
