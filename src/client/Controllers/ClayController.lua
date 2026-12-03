-- Flies every clay on this client (design.md 5.6). Claims the EstateClay tag.
--
-- The server never moves a clay: each carries its launch, and here it is placed every frame on
-- its ClayFlight curve against the server clock, so everyone sees it in the same place the server
-- resolves shots against. When the server marks it broken it flies on to the moment of the break
-- (a shot takes a little time to arrive) and bursts into fragments and dust; when it comes down
-- whole it lies where it fell.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local ClayFlight = require(Shared:WaitForChild("ClayFlight"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local ClayController = {}

local settings = Config.Clay
local FLAT = CFrame.Angles(0, 0, math.pi / 2)
local DUST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local random = Random.new()
local clays = {} -- [part] = { origin, velocity, launchTime, done }

local function burst(position, velocity)
	for _ = 1, settings.Fragments do
		local piece = Instance.new("Part")
		piece.Size = Vector3.new(settings.FragmentSize, settings.Thickness, settings.FragmentSize * 0.7)
		piece.Color = random:NextNumber() < 0.7 and settings.Color or Color3.new(0.1, 0.1, 0.1)
		piece.Material = Enum.Material.SmoothPlastic
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CFrame = CFrame.new(position)
			* CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
		piece.AssemblyLinearVelocity = velocity * 0.6 + random:NextUnitVector() * settings.FragmentSpeed
		piece.AssemblyAngularVelocity = random:NextUnitVector() * 20
		piece.Parent = Workspace
		Debris:AddItem(piece, settings.FragmentLifeSeconds)
	end

	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(position)
	holder.Parent = Workspace
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = DUST_TEXTURE
	dust.Color = ColorSequence.new(settings.Color:Lerp(Color3.new(0.45, 0.4, 0.35), 0.5))
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 2.2) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	dust.Lifetime = NumberRange.new(0.5, 1.1)
	dust.Speed = NumberRange.new(3, 9)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Drag = 3
	dust.Rate = 0
	dust.Parent = holder
	dust:Emit(settings.DustCount)
	Debris:AddItem(holder, 2)
end

local function track(part)
	if not part:IsA("BasePart") then
		return
	end
	local origin = part:GetAttribute(Attributes.ClayOrigin)
	local velocity = part:GetAttribute(Attributes.ClayVelocity)
	local launchTime = part:GetAttribute(Attributes.ClayLaunchTime)
	if typeof(origin) ~= "Vector3" or typeof(velocity) ~= "Vector3" or type(launchTime) ~= "number" then
		return
	end
	clays[part] = { origin = origin, velocity = velocity, launchTime = launchTime }
end

local function step()
	local now = Workspace:GetServerTimeNow()
	for part, clay in pairs(clays) do
		if not part.Parent then
			clays[part] = nil
		elseif not clay.done then
			local t = math.clamp(now - clay.launchTime, 0, settings.MaxFlightSeconds)
			local brokenAt = part:GetAttribute(Attributes.ClayBrokenAt)
			local landedAt = part:GetAttribute(Attributes.ClayLandedAt)
			if type(brokenAt) == "number" and t >= brokenAt then
				clay.done = true
				part.LocalTransparencyModifier = 1
				burst(
					ClayFlight.positionAt(clay.origin, clay.velocity, brokenAt),
					ClayFlight.velocityAt(clay.velocity, brokenAt)
				)
			elseif type(landedAt) == "number" and t >= landedAt then
				clay.done = true
				local resting = part:GetAttribute(Attributes.ClayLandPosition)
				if typeof(resting) == "Vector3" then
					part.CFrame = CFrame.new(resting) * CFrame.Angles(0, t * settings.SpinRate, 0) * FLAT
				end
			else
				local position = ClayFlight.positionAt(clay.origin, clay.velocity, t)
				part.CFrame = CFrame.new(position) * CFrame.Angles(0, t * settings.SpinRate, 0) * FLAT
			end
		end
	end
end

function ClayController.start()
	CollectionService:GetInstanceAddedSignal(Tags.Clay):Connect(track)
	CollectionService:GetInstanceRemovedSignal(Tags.Clay):Connect(function(part)
		clays[part] = nil
	end)
	for _, part in ipairs(CollectionService:GetTagged(Tags.Clay)) do
		track(part)
	end
	RunService.RenderStepped:Connect(step)
end

return ClayController
