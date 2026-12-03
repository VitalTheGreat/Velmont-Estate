-- The shotgun in the shooter's hands (design.md 5.6): calling for the bird, aiming, firing,
-- breaking it to reload, and the shot as everyone else hears it. Only intent goes to the server
-- (SkeetPull, ShotgunFire with the aim ray, ShotgunReload); whether a clay broke is decided there.
--
-- Active only while the server names this player as the round's shooter (the RangeStand
-- attribute). The mouse is held at the centre of view, the body turns with the camera so the gun
-- points where the eye does, and a small bead marks the centre -- the only mark on screen. Aiming
-- narrows the field of view and each shot kicks the view, both through CameraEffects.
-- A lead indicator exists for practice but is off, as on a real range (Config.Shotgun).

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local CameraEffects = require(Shared:WaitForChild("CameraEffects"))
local ClayFlight = require(Shared:WaitForChild("ClayFlight"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local ShotgunController = {}

local settings = Config.Shotgun
local localPlayer = Players.LocalPlayer
local random = Random.new()
local ACTIONS = { "EstateShotgunFire", "EstateShotgunAim", "EstateShotgunReload", "EstateShotgunPull" }
local RENDER_STEP = "EstateShotgunHold"

local shooting = false
local lastFire = 0
local bead
local leadMarks = {} -- [clay part] = Attachment carrying a BillboardGui

local function playSound(id, parent)
	if id == "" or not parent then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.RollOffMaxDistance = settings.HearingDistance
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 6)
end

local function heldGun()
	local character = localPlayer.Character
	return character and character:FindFirstChildOfClass("Tool")
end

-- Where the barrels end: an Attachment marked Muzzle on the gun, else its handle, else the head.
local function muzzleOf(character)
	local gun = character and character:FindFirstChildOfClass("Tool")
	if gun then
		for _, descendant in ipairs(gun:GetDescendants()) do
			if descendant:IsA("Attachment") and descendant:GetAttribute(Attributes.Muzzle) then
				return descendant.WorldPosition, descendant.Parent
			end
		end
		local handle = gun:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return handle.Position, handle
		end
	end
	local head = character and character:FindFirstChild("Head")
	return head and head.Position, head
end

local function flash(character)
	local position, parent = muzzleOf(character)
	if not position or not parent then
		return
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 150)
	light.Brightness = 6
	light.Range = 14
	light.Parent = parent
	Debris:AddItem(light, 0.06)
end

local function ejectShells(count)
	local position = muzzleOf(localPlayer.Character)
	local gun = heldGun()
	if not gun or not position then
		return
	end
	for _ = 1, count do
		local shell = Instance.new("Part")
		shell.Size = Vector3.new(0.12, 0.12, 0.3)
		shell.Color = Color3.fromRGB(150, 28, 30)
		shell.Material = Enum.Material.SmoothPlastic
		shell.CanQuery = false
		shell.CanTouch = false
		shell.CFrame = CFrame.new(position)
		shell.AssemblyLinearVelocity = (Vector3.yAxis + random:NextUnitVector() * 0.5).Unit * settings.ShellEjectSpeed
		shell.AssemblyAngularVelocity = random:NextUnitVector() * 15
		shell.Parent = Workspace
		Debris:AddItem(shell, 8)
	end
end

local function shells()
	return localPlayer:GetAttribute(Attributes.ShellsLoaded) or 0
end

local function fire()
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	if not camera or not character or localPlayer:GetAttribute(Attributes.Reloading) then
		return
	end
	if os.clock() - lastFire < settings.MinFireInterval then
		return
	end
	if shells() <= 0 then
		playSound(settings.Sounds.Empty, character:FindFirstChild("Head"))
		return
	end
	lastFire = os.clock()
	local size = camera.ViewportSize
	local ray = camera:ViewportPointToRay(size.X * 0.5, size.Y * 0.5)
	Net.send("ShotgunFire", ray.Origin, ray.Direction)
	CameraEffects.kick(settings.RecoilPitch, (random:NextNumber() * 2 - 1) * settings.RecoilYaw)
	playSound(settings.Sounds.Fire, character:FindFirstChild("Head"))
	flash(character)
end

local function reload()
	if localPlayer:GetAttribute(Attributes.Reloading) or shells() >= settings.Shells then
		return
	end
	Net.send("ShotgunReload")
	ejectShells(settings.Shells - shells())
	playSound(settings.Sounds.Reload, localPlayer.Character and localPlayer.Character:FindFirstChild("Head"))
end

local function pull()
	Net.send("SkeetPull")
	local head = localPlayer.Character and localPlayer.Character:FindFirstChild("Head")
	if head then
		pcall(function()
			TextChatService:DisplayBubble(head, settings.PullCall)
		end)
	end
end

local function onAction(name, state)
	if name == "EstateShotgunAim" then
		CameraEffects.aimFov = state == Enum.UserInputState.Begin and settings.AimFov or nil
		return Enum.ContextActionResult.Sink
	end
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end
	if name == "EstateShotgunFire" then
		fire()
	elseif name == "EstateShotgunReload" then
		reload()
	elseif name == "EstateShotgunPull" then
		pull()
	end
	return Enum.ContextActionResult.Sink
end

-- Each frame while shooting: mouse at the centre, body turned with the view, lead marks placed.
local function hold()
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if camera and humanoid and root and not humanoid.SeatPart then
		humanoid.AutoRotate = false
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 1e-3 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
		end
	end
	if settings.LeadIndicator and camera then
		local now = Workspace:GetServerTimeNow()
		for _, part in ipairs(CollectionService:GetTagged(Tags.Clay)) do
			local origin = part:GetAttribute(Attributes.ClayOrigin)
			local velocity = part:GetAttribute(Attributes.ClayVelocity)
			local launchTime = part:GetAttribute(Attributes.ClayLaunchTime)
			local mark = leadMarks[part]
			if typeof(origin) == "Vector3" and typeof(velocity) == "Vector3" and type(launchTime) == "number" then
				if not mark then
					mark = Instance.new("Attachment")
					local gui = Instance.new("BillboardGui")
					gui.Size = UDim2.fromOffset(8, 8)
					gui.AlwaysOnTop = true
					local dot = Instance.new("Frame")
					dot.Size = UDim2.fromScale(1, 1)
					dot.BackgroundColor3 = Config.Palette.Champagne
					dot.BorderSizePixel = 0
					dot.Parent = gui
					gui.Parent = mark
					mark.Parent = Workspace.Terrain
					leadMarks[part] = mark
				end
				local t = now - launchTime
				local distance = (ClayFlight.positionAt(origin, velocity, t) - camera.CFrame.Position).Magnitude
				mark.WorldPosition = ClayFlight.positionAt(origin, velocity, t + distance / settings.ShotSpeed)
			end
		end
		for part, mark in pairs(leadMarks) do
			if
				not part.Parent
				or part:GetAttribute(Attributes.ClayBrokenAt)
				or part:GetAttribute(Attributes.ClayLandedAt)
			then
				mark:Destroy()
				leadMarks[part] = nil
			end
		end
	end
end

local function makeBead()
	local gui = Instance.new("ScreenGui")
	gui.Name = "EstateShotgunBead"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(settings.BeadSize, settings.BeadSize)
	dot.BackgroundColor3 = Config.Palette.ChampagneSoft
	dot.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot
	dot.Parent = gui
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	return gui
end

local function setShooting(active)
	if active == shooting then
		return
	end
	shooting = active
	local keys = settings.Keys
	if active then
		local priority = Enum.ContextActionPriority.High.Value
		ContextActionService:BindActionAtPriority(ACTIONS[1], onAction, false, priority, unpack(keys.Fire))
		ContextActionService:BindActionAtPriority(ACTIONS[2], onAction, false, priority, unpack(keys.Aim))
		ContextActionService:BindActionAtPriority(ACTIONS[3], onAction, false, priority, unpack(keys.Reload))
		ContextActionService:BindActionAtPriority(ACTIONS[4], onAction, false, priority, unpack(keys.Pull))
		RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 2, hold)
		bead.Enabled = true
	else
		for _, action in ipairs(ACTIONS) do
			ContextActionService:UnbindAction(action)
		end
		RunService:UnbindFromRenderStep(RENDER_STEP)
		bead.Enabled = false
		CameraEffects.aimFov = nil
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.AutoRotate = true
		end
		for part, mark in pairs(leadMarks) do
			mark:Destroy()
			leadMarks[part] = nil
		end
	end
end

local function onShotFired(shooter)
	local character = shooter and shooter.Character
	if character then
		playSound(settings.Sounds.Fire, character:FindFirstChild("Head"))
		flash(character)
	end
end

function ShotgunController.start()
	Net.prepare("SkeetPull")
	Net.prepare("ShotgunFire")
	Net.prepare("ShotgunReload")
	bead = makeBead()
	local function refresh()
		setShooting(localPlayer:GetAttribute(Attributes.RangeStand) ~= nil)
	end
	localPlayer:GetAttributeChangedSignal(Attributes.RangeStand):Connect(refresh)
	refresh()
	Net.on("ShotFired", onShotFired)
end

return ShotgunController
