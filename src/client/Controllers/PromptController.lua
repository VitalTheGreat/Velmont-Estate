-- Interaction prompts in the estate's own hand (design.md 5.7). Every ProximityPrompt is switched
-- to the Custom style on this client and drawn here instead: a charcoal plate with a champagne
-- rule, the key in a small frame, what it is above what you can do, and a hairline that fills
-- while a prompt is held. The prompts themselves -- and the server's check of each -- are untouched.

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local PromptController = {}

local settings = Config.Interface.Prompt
local colors = UITheme.Colors
local screen
local shown = {} -- [prompt] = { gui, connections }

local function adorneeOf(prompt)
	local parent = prompt.Parent
	if parent and parent:IsA("Model") then
		return parent.PrimaryPart
	end
	if parent and (parent:IsA("BasePart") or parent:IsA("Attachment")) then
		return parent
	end
	return nil
end

local function keyText(prompt, inputType)
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "Tap"
	end
	if inputType == Enum.ProximityPromptInputType.Gamepad then
		return (string.gsub(prompt.GamepadKeyCode.Name, "^Button", ""))
	end
	local text = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	return text ~= "" and text or prompt.KeyboardKeyCode.Name
end

local function textLabel(parent, size, color, position, height)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = UITheme.Font
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Position = position
	label.Size = UDim2.new(1, -settings.Height - 6, 0, height)
	label.Parent = parent
	return label
end

local function build(prompt, inputType)
	local gui = Instance.new("BillboardGui")
	gui.Name = "EstatePrompt"
	gui.Adornee = adorneeOf(prompt)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(settings.Width, settings.Height)
	gui.SizeOffset = Vector2.new(0, 0.6)
	gui.Active = true

	local plate = Instance.new("CanvasGroup")
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = colors.Ground
	plate.BackgroundTransparency = 0.12
	plate.BorderSizePixel = 0
	plate.GroupTransparency = 1
	plate.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = colors.Rule
	stroke.Transparency = 0.4
	stroke.Thickness = UITheme.Rule
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = plate

	local key = Instance.new("TextLabel")
	key.Name = "Key"
	key.AnchorPoint = Vector2.new(0, 0.5)
	key.Position = UDim2.new(0, 12, 0.5, 0)
	key.Size = UDim2.fromOffset(settings.Height - 22, settings.Height - 22)
	key.BackgroundTransparency = 1
	key.Font = UITheme.Font
	key.TextSize = UITheme.TextSmall
	key.TextColor3 = colors.Accent
	key.Text = keyText(prompt, inputType)
	key.Parent = plate
	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = colors.Rule
	keyStroke.Thickness = UITheme.Rule
	keyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	keyStroke.Parent = key

	local left = settings.Height - 2
	local object = textLabel(plate, UITheme.TextSmall - 2, colors.TextSoft, UDim2.fromOffset(left, 6), 18)
	local action = textLabel(plate, UITheme.TextSmall + 4, colors.Text, UDim2.fromOffset(left, 22), 24)
	local function refreshText()
		object.Text = prompt.ObjectText
		action.Text = prompt.ActionText
	end
	refreshText()

	local bar = Instance.new("Frame")
	bar.Name = "Hold"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.fromOffset(0, settings.HoldBar)
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = colors.Accent
	bar.Parent = plate

	local connections = {
		prompt:GetPropertyChangedSignal("ActionText"):Connect(refreshText),
		prompt:GetPropertyChangedSignal("ObjectText"):Connect(refreshText),
		prompt.PromptButtonHoldBegan:Connect(function()
			bar.Size = UDim2.fromOffset(0, settings.HoldBar)
			local fill = TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear)
			TweenService:Create(bar, fill, { Size = UDim2.new(1, 0, 0, settings.HoldBar) }):Play()
		end),
		prompt.PromptButtonHoldEnded:Connect(function()
			TweenService:Create(bar, UITheme.EaseIn, { Size = UDim2.fromOffset(0, settings.HoldBar) }):Play()
		end),
	}

	if inputType == Enum.ProximityPromptInputType.Touch or prompt.ClickablePrompt then
		local button = Instance.new("TextButton")
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Size = UDim2.fromScale(1, 1)
		button.Parent = gui
		table.insert(
			connections,
			button.InputBegan:Connect(function(input)
				local kind = input.UserInputType
				if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
					prompt:InputHoldBegin()
				end
			end)
		)
		table.insert(
			connections,
			button.InputEnded:Connect(function(input)
				local kind = input.UserInputType
				if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
					prompt:InputHoldEnd()
				end
			end)
		)
	end

	gui.Parent = screen
	TweenService:Create(plate, UITheme.Ease, { GroupTransparency = 0 }):Play()
	shown[prompt] = { gui = gui, plate = plate, connections = connections }
end

local function hide(prompt)
	local entry = shown[prompt]
	if not entry then
		return
	end
	shown[prompt] = nil
	for _, connection in ipairs(entry.connections) do
		connection:Disconnect()
	end
	local tween = TweenService:Create(entry.plate, UITheme.EaseIn, { GroupTransparency = 1 })
	tween.Completed:Connect(function()
		entry.gui:Destroy()
	end)
	tween:Play()
end

local function adopt(instance)
	if instance:IsA("ProximityPrompt") then
		instance.Style = Enum.ProximityPromptStyle.Custom
	end
end

function PromptController.start()
	screen = UIComponents.screen("EstatePrompts", 5)
	for _, descendant in ipairs(Workspace:GetDescendants()) do
		adopt(descendant)
	end
	Workspace.DescendantAdded:Connect(adopt)
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style == Enum.ProximityPromptStyle.Custom and not shown[prompt] then
			build(prompt, inputType)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(hide)
end

return PromptController
