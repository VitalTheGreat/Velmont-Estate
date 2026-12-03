-- The shotgun: ammunition and authoritative hit resolution (design.md 5.6).
--
-- Only the shooter of the current round may fire, from their stand, with a shell in a barrel.
-- A client sends intent alone -- the ray it aimed along -- and never a hit. The server takes the
-- moment the shot left (now, less a share of the shooter's measured ping), follows the shot out at
-- ShotSpeed to where each clay in the air would meet it on its ClayFlight curve, and breaks a clay
-- whose bearing falls inside the pattern: certain in its dense core, thinning to nothing at its
-- edge, and only with nothing solid between the gun and the clay. Leading the bird matters
-- because the curve keeps moving while the shot travels.
--
-- A break-action over-under: two shells, reloaded by breaking it (ShotgunReload). If the place has
-- a Tool tagged ShotgunTemplate, the shooter is handed one for the round and must hold it to fire.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local ClayFlight = require(Shared:WaitForChild("ClayFlight"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local RangeState = require(Shared:WaitForChild("RangeState"))
local Tags = require(Shared:WaitForChild("Tags"))

local ShotgunService = {}

local LOG = "[ShotgunService]"
local settings = Config.Shotgun
local random = Random.new()
local guns = {} -- [player] = the Tool handed over for the round
local lastShot = {} -- [player] = os.clock()

local function isFiniteVector(value)
	if typeof(value) ~= "Vector3" then
		return false
	end
	for _, component in ipairs({ value.X, value.Y, value.Z }) do
		if component ~= component or math.abs(component) > 1e6 then
			return false
		end
	end
	return true
end

local function holdingGun(player)
	local gun = guns[player]
	if not RangeState.gunTemplate and not gun then
		return true -- no gun model in the place: the round is shot without one
	end
	return gun ~= nil and gun.Parent == player.Character
end

-- How likely the pattern breaks a clay `offDegrees` from the centre of the shot.
local function breakChance(offDegrees)
	if offDegrees <= settings.InnerConeDegrees then
		return 1
	end
	if offDegrees >= settings.OuterConeDegrees then
		return 0
	end
	return 1 - (offDegrees - settings.InnerConeDegrees) / (settings.OuterConeDegrees - settings.InnerConeDegrees)
end

local function clearPath(character, from, to)
	local ignore = { character }
	local clays = Workspace:FindFirstChild(Config.Clay.FolderName)
	if clays then
		table.insert(ignore, clays)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(from, to - from, params) == nil
end

local function resolve(player, origin, direction, gunPosition)
	local fired = Workspace:GetServerTimeNow()
		- math.clamp(player:GetNetworkPing() * settings.PingShare, 0, settings.MaxRewindSeconds)
	for clayId, clay in pairs(RangeState.clays) do
		if clay.state == "flying" then
			local start = fired - clay.launchTime
			if start >= 0 then
				-- Where the clay is when the shot reaches it: the shot's travel time depends on the
				-- distance, which depends on the travel time -- a few rounds settle it.
				local t = start
				local position = ClayFlight.positionAt(clay.origin, clay.velocity, t)
				for _ = 1, 3 do
					t = start + (position - origin).Magnitude / settings.ShotSpeed
					position = ClayFlight.positionAt(clay.origin, clay.velocity, t)
				end
				local offset = position - origin
				local distance = offset.Magnitude
				if distance > 0 and distance <= settings.MaxRange then
					local bearing = math.deg(math.acos(math.clamp(offset.Unit:Dot(direction), -1, 1)))
					local apparent = math.deg(math.atan(Config.Clay.Diameter * 0.5 / distance))
					local chance = breakChance(bearing - apparent)
					if chance > 0 and random:NextNumber() < chance then
						if clearPath(player.Character, gunPosition, position) then
							Bus.publish(Bus.Topics.ClayHit, clayId, player, t)
						end
					end
				end
			end
		end
	end
end

local function onFire(player, origin, direction)
	if player ~= RangeState.shooter or not isFiniteVector(origin) or not isFiniteVector(direction) then
		return
	end
	if direction.Magnitude < 0.5 then
		return
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not head or not humanoid or humanoid.Health <= 0 then
		return
	end
	if not RangeState.onStand(character, RangeState.stand) or not holdingGun(player) then
		return
	end
	if player:GetAttribute(Attributes.Reloading) then
		return
	end
	local now = os.clock()
	if lastShot[player] and now - lastShot[player] < settings.MinFireInterval then
		return
	end
	local shells = player:GetAttribute(Attributes.ShellsLoaded) or 0
	if shells <= 0 then
		return
	end
	if (origin - head.Position).Magnitude > settings.MaxOriginOffset then
		return
	end
	lastShot[player] = now
	player:SetAttribute(Attributes.ShellsLoaded, shells - 1)
	direction = direction.Unit

	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			Net.push("ShotFired", other, player, direction)
		end
	end
	resolve(player, origin, direction, head.Position)
end

local function onReload(player)
	if player ~= RangeState.shooter or player:GetAttribute(Attributes.Reloading) then
		return
	end
	if (player:GetAttribute(Attributes.ShellsLoaded) or 0) >= settings.Shells or not holdingGun(player) then
		return
	end
	player:SetAttribute(Attributes.Reloading, true)
	task.delay(settings.ReloadSeconds, function()
		if player.Parent and player:GetAttribute(Attributes.Reloading) then
			player:SetAttribute(Attributes.Reloading, nil)
			if player == RangeState.shooter then
				player:SetAttribute(Attributes.ShellsLoaded, settings.Shells)
			end
		end
	end)
end

local function takeGun(player)
	local gun = guns[player]
	guns[player] = nil
	if gun then
		gun:Destroy()
	end
end

local function onRoundChanged(player, shooting)
	takeGun(player)
	lastShot[player] = nil
	if not shooting then
		if player.Parent then
			player:SetAttribute(Attributes.ShellsLoaded, nil)
			player:SetAttribute(Attributes.Reloading, nil)
		end
		return
	end
	player:SetAttribute(Attributes.ShellsLoaded, settings.Shells)
	player:SetAttribute(Attributes.Reloading, nil)
	local template = RangeState.gunTemplate
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if template and humanoid then
		local gun = template:Clone()
		CollectionService:RemoveTag(gun, Tags.ShotgunTemplate)
		gun.CanBeDropped = false
		gun.Parent = player:FindFirstChildOfClass("Backpack")
		guns[player] = gun
		humanoid:EquipTool(gun)
	end
end

local function claimTemplate(tool)
	if not tool:IsA("Tool") then
		warn(LOG, tool:GetFullName() .. " is tagged " .. Tags.ShotgunTemplate .. " but is not a Tool")
		return
	end
	if tool:IsDescendantOf(Workspace) then
		return -- a clone handed to a shooter, not the template
	end
	RangeState.gunTemplate = tool
	print(LOG, "shotgun found: " .. tool:GetFullName())
end

function ShotgunService.start()
	Net.declarePush("ShotFired")
	Net.listen("ShotgunFire", onFire)
	Net.listen("ShotgunReload", onReload)
	Bus.subscribe(Bus.Topics.RangeRoundChanged, onRoundChanged)
	Players.PlayerRemoving:Connect(function(player)
		takeGun(player)
		lastShot[player] = nil
	end)
	CollectionService:GetInstanceAddedSignal(Tags.ShotgunTemplate):Connect(claimTemplate)
	CollectionService:GetInstanceRemovedSignal(Tags.ShotgunTemplate):Connect(function(tool)
		if RangeState.gunTemplate == tool then
			RangeState.gunTemplate = nil
		end
	end)
	local existing = CollectionService:GetTagged(Tags.ShotgunTemplate)
	for _, tool in ipairs(existing) do
		claimTemplate(tool)
	end
	if #existing == 0 then
		print(
			LOG,
			"no Tool tagged " .. Tags.ShotgunTemplate .. " in ServerStorage; rounds are shot without a gun model"
		)
	end
end

return ShotgunService
