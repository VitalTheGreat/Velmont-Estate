-- The gramophone, heard and browsed (design.md 5.8). For each gramophone it keeps a Sound playing
-- whatever record the server says is on, sought to the moment it started (so everyone hears the
-- same groove), and turns the record while it plays.
--
-- Its prompt opens the record cupboard: one sleeve at a time, as you would leaf through them, with
-- the choice of playing it. Only the choice goes to the server (GramophonePlay, GramophoneStop).

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Records = require(Shared:WaitForChild("Records"))
local Tags = require(Shared:WaitForChild("Tags"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local GramophoneController = {}

local settings = Config.Gramophone
local CLOSE_ACTION = "EstateGramophoneClose"
local gramophones = {} -- [model] = { sound, disc, rest (the disc's CFrame at rest), connections }

-- Playback ----------------------------------------------------------------------------------------

local function turntableOf(model)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") and part:GetAttribute(Attributes.Turntable) then
			return part
		end
	end
	return nil
end

local function sync(model)
	local entry = gramophones[model]
	local record = Records.find(model:GetAttribute(Attributes.GramophoneRecord) or "")
	local started = model:GetAttribute(Attributes.GramophoneStartedAt)
	if not record or record.SoundId == "" or not started then
		entry.sound:Stop()
		return
	end
	if entry.sound.SoundId ~= record.SoundId then
		entry.sound.SoundId = record.SoundId
	end
	entry.sound.TimePosition = math.max(Workspace:GetServerTimeNow() - started, 0)
	entry.sound:Play()
end

local function claim(model)
	if not model:IsA("Model") or gramophones[model] then
		return
	end
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	local sound = Instance.new("Sound")
	sound.Name = "Record"
	sound.Volume = settings.Volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = settings.RollOffMinDistance
	sound.RollOffMaxDistance = settings.RollOffMaxDistance
	sound.Parent = body
	local disc = turntableOf(model)
	local entry = { sound = sound, disc = disc, rest = disc and disc.CFrame, connections = {} }
	gramophones[model] = entry
	for _, attribute in ipairs({ Attributes.GramophoneRecord, Attributes.GramophoneStartedAt }) do
		table.insert(
			entry.connections,
			model:GetAttributeChangedSignal(attribute):Connect(function()
				sync(model)
			end)
		)
	end
	sync(model)
end

local function release(model)
	local entry = gramophones[model]
	if entry then
		entry.sound:Destroy()
		for _, connection in ipairs(entry.connections) do
			connection:Disconnect()
		end
	end
	gramophones[model] = nil
end

local function spin()
	local now = Workspace:GetServerTimeNow()
	for model, entry in pairs(gramophones) do
		local started = model:GetAttribute(Attributes.GramophoneStartedAt)
		if entry.disc and entry.rest and started then
			local turns = (now - started) * settings.TurnsPerSecond
			-- The disc is a cylinder stood on end: its own X axis is the spindle.
			entry.disc.CFrame = entry.rest * CFrame.Angles(turns * 2 * math.pi, 0, 0)
		end
	end
end

-- The record cupboard ------------------------------------------------------------------------------

local panel
local showing = false
local openModel
local index = 1

local function clear()
	for _, child in ipairs(panel:GetChildren()) do
		if not child:IsA("UIComponent") then
			child:Destroy()
		end
	end
end

local function close()
	if not showing then
		return
	end
	showing = false
	openModel = nil
	ContextActionService:UnbindAction(CLOSE_ACTION)
	UIComponents.fade(panel, false)
end

local show -- forward declaration

local function sleeve(record, order)
	local frame = Instance.new("Frame")
	frame.Name = "Sleeve"
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, 0, 0, settings.BrowserWidth - 2 * UITheme.Margin)
	frame.BackgroundColor3 = record.Sleeve
	frame.BorderSizePixel = 0
	local corner = Instance.new("UIStroke")
	corner.Color = UITheme.Colors.Accent
	corner.Transparency = 0.6
	corner.Parent = frame
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -24, 0, 60)
	title.Position = UDim2.fromOffset(12, 12)
	title.Font = UITheme.Font
	title.TextSize = UITheme.TextLarge
	title.TextWrapped = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Top
	title.TextColor3 = Color3.fromRGB(240, 232, 214)
	title.Text = record.Title
	title.Parent = frame
	local label = Instance.new("Frame")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.62)
	label.Size = UDim2.fromScale(0.36, 0.36)
	label.SizeConstraint = Enum.SizeConstraint.RelativeXX
	label.BackgroundColor3 = Color3.fromRGB(16, 16, 18)
	label.Parent = frame
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = label
	frame.Parent = panel
	return frame
end

function show(newIndex, note)
	clear()
	index = (newIndex - 1) % #Records.All + 1
	local record = Records.All[index]
	local playing = openModel and openModel:GetAttribute(Attributes.GramophoneRecord)
	local heading = UIComponents.text(panel, string.upper(string.format("%d of %d", index, #Records.All)), "small", 1)
	heading.TextColor3 = UITheme.Colors.Accent
	sleeve(record, 2)
	UIComponents.text(panel, string.format("%s, %d", record.Artist, record.Year), "small", 3)
	if note then
		UIComponents.text(panel, note, "small", 4)
	end
	UIComponents.rule(panel, 5)
	local function add(text, onActivated, order)
		local handle = UIComponents.button(panel, text, onActivated, order)
		handle.instance.TextXAlignment = Enum.TextXAlignment.Left
	end
	if playing == record.Id then
		add("Lift the needle", function()
			task.spawn(function()
				pcall(Net.call, "GramophoneStop")
				if showing then
					show(index)
				end
			end)
		end, 10)
	else
		add("Put this one on", function()
			task.spawn(function()
				local ok, played, why = pcall(Net.call, "GramophonePlay", record.Id)
				if showing then
					show(index, (ok and not played) and why or nil)
				end
			end)
		end, 10)
	end
	add("The next sleeve", function()
		show(index + 1)
	end, 11)
	add("Close the cupboard", close, 12)
end

function GramophoneController.start()
	CollectionService:GetInstanceAddedSignal(Tags.Gramophone):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Gramophone):Connect(release)
	for _, model in ipairs(CollectionService:GetTagged(Tags.Gramophone)) do
		claim(model)
	end
	RunService.RenderStepped:Connect(spin)

	local screen = UIComponents.screen("EstateGramophone", 8)
	panel = UIComponents.panel(screen, Vector2.new(settings.BrowserWidth, 0), UDim2.fromScale(0.5, 0.5))
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	UIComponents.list(panel, UITheme.Gap)
	Net.on("GramophoneOpen", function(model)
		if typeof(model) ~= "Instance" or not gramophones[model] then
			return
		end
		openModel = model
		local playing = model:GetAttribute(Attributes.GramophoneRecord)
		local start = 1
		for i, record in ipairs(Records.All) do
			if record.Id == playing then
				start = i
			end
		end
		show(start)
		if not showing then
			showing = true
			UIComponents.fade(panel, true)
			ContextActionService:BindAction(CLOSE_ACTION, function(_, state)
				if state == Enum.UserInputState.Begin then
					close()
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.KeyCode.ButtonB)
		end
	end)
	-- Walking away from the cupboard closes it.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if showing and openModel then
				local character = Players.LocalPlayer.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if not root or (root.Position - openModel:GetPivot().Position).Magnitude > settings.ReachDistance then
					close()
				end
			end
		end
	end)
end

return GramophoneController
