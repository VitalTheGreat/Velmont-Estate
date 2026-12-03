-- The pocket watch (design.md 5.7): the estate's time, raised to view and put away again. There is
-- no clock on screen otherwise. Press the watch key (T, or up on the d-pad) to bring it up from the
-- bottom of the view; press again to pocket it. The hands read the one estate clock (Clock); the
-- dial also gives the day and, once WeatherService and SeasonService run, the weather and season.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local PocketWatchController = {}

local settings = Config.Interface.Watch
local colors = UITheme.Colors
local ACTION = "EstatePocketWatch"
local REFERENCE_HEIGHT = 1080

local screen, watch, scale
local hourHand, minuteHand, dayLabel, skyLabel
local raised = false
local renderConnection

local function circle(parent, name, sizeScale, color, zIndex)
	local disc = Instance.new("Frame")
	disc.Name = name
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5)
	disc.Size = UDim2.fromScale(sizeScale, sizeScale)
	disc.BackgroundColor3 = color
	disc.BorderSizePixel = 0
	disc.ZIndex = zIndex
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = disc
	disc.Parent = parent
	return disc
end

-- A full-size frame turned about the dial's centre, holding `mark` at its top: how ticks and hands
-- are drawn, since a frame only rotates about its own centre.
local function spoke(parent, rotation, width, length, inset, color, zIndex)
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Rotation = rotation
	holder.ZIndex = zIndex
	local mark = Instance.new("Frame")
	mark.AnchorPoint = Vector2.new(0.5, 0)
	mark.Position = UDim2.fromScale(0.5, inset)
	mark.Size = UDim2.new(0, width, length, 0)
	mark.BackgroundColor3 = color
	mark.BorderSizePixel = 0
	mark.ZIndex = zIndex
	mark.Parent = holder
	holder.Parent = parent
	return holder
end

local function dialText(parent, text, x, y, size, zIndex)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(x, y)
	label.Size = UDim2.fromScale(0.5, 0.1)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Font
	label.TextSize = size
	label.TextColor3 = colors.Ink
	label.Text = text
	label.ZIndex = zIndex
	label.Parent = parent
	return label
end

local function buildWatch()
	watch = Instance.new("CanvasGroup")
	watch.Name = "Watch"
	watch.AnchorPoint = Vector2.new(0.5, 1)
	watch.Size = UDim2.fromOffset(settings.Size, settings.Size * 1.12)
	watch.BackgroundTransparency = 1
	watch.Visible = false
	scale = Instance.new("UIScale")
	scale.Parent = watch

	-- The bow and crown at the top, then the case, the dial and its rim.
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 1)
	body.Position = UDim2.fromScale(0.5, 1)
	body.Size = UDim2.fromOffset(settings.Size, settings.Size)
	body.BackgroundTransparency = 1
	body.Parent = watch
	local bow = circle(watch, "Bow", 0.2, colors.Brass, 1)
	bow.Position = UDim2.fromScale(0.5, 0.06)
	bow.Size = UDim2.fromOffset(settings.Size * 0.2, settings.Size * 0.2)
	local bowRing = Instance.new("UIStroke")
	bowRing.Color = colors.BrassDark
	bowRing.Thickness = 2
	bowRing.Parent = bow
	bow.BackgroundTransparency = 1
	local crown = Instance.new("Frame")
	crown.AnchorPoint = Vector2.new(0.5, 1)
	crown.Position = UDim2.fromScale(0.5, 0.115)
	crown.Size = UDim2.fromOffset(settings.Size * 0.09, settings.Size * 0.07)
	crown.BackgroundColor3 = colors.Brass
	crown.BorderSizePixel = 0
	crown.Parent = watch

	circle(body, "Case", 1, colors.Brass, 1)
	circle(body, "Bezel", 0.94, colors.BrassDark, 2)
	local dial = circle(body, "Dial", 0.88, colors.Paper, 3)

	for minute = 0, 59 do
		local onHour = minute % 5 == 0
		spoke(dial, minute * 6, onHour and 2 or 1, onHour and 0.06 or 0.03, 0.03, colors.Ink, 4)
	end
	local numerals = settings.Numerals
	dialText(dial, numerals[1], 0.5, 0.17, UITheme.TextSmall + 2, 5)
	dialText(dial, numerals[2], 0.83, 0.5, UITheme.TextSmall + 2, 5)
	dialText(dial, numerals[3], 0.5, 0.83, UITheme.TextSmall + 2, 5)
	dialText(dial, numerals[4], 0.17, 0.5, UITheme.TextSmall + 2, 5)
	dayLabel = dialText(dial, "", 0.5, 0.32, UITheme.TextSmall - 4, 5)
	dayLabel.TextColor3 = colors.InkSoft
	skyLabel = dialText(dial, "", 0.5, 0.68, UITheme.TextSmall - 4, 5)
	skyLabel.TextColor3 = colors.InkSoft

	hourHand = spoke(dial, 0, 4, 0.27, 0.23, colors.Ink, 6)
	minuteHand = spoke(dial, 0, 2, 0.4, 0.1, colors.Ink, 7)
	circle(dial, "Pin", 0.05, colors.BrassDark, 8)
	watch.Parent = screen
end

local function ordinal(n)
	local tens = n % 100
	if tens >= 11 and tens <= 13 then
		return n .. "th"
	end
	local suffix = ({ "st", "nd", "rd" })[n % 10]
	return n .. (suffix or "th")
end

local function update()
	local hours = Clock.hours()
	if not hours then
		dayLabel.Text = ""
		return
	end
	minuteHand.Rotation = (hours % 1) * 360
	hourHand.Rotation = (hours % 12) / 12 * 360
	local day = Clock.day() or 0
	dayLabel.Text = settings.DayNames[day % 7 + 1] .. " the " .. ordinal(day % 28 + 1)
	local weather = ReplicatedStorage:GetAttribute(Attributes.Weather)
	local season = ReplicatedStorage:GetAttribute(Attributes.Season)
	local words = {}
	if type(weather) == "string" then
		table.insert(words, weather)
	end
	if type(season) == "string" then
		table.insert(words, season)
	end
	skyLabel.Text = table.concat(words, "  ·  ")
end

local function fitToScreen()
	local camera = Workspace.CurrentCamera
	local height = camera and camera.ViewportSize.Y or REFERENCE_HEIGHT
	scale.Scale = math.clamp(height / REFERENCE_HEIGHT, 0.6, 1.4)
end

local function setRaised(value)
	if value == raised then
		return
	end
	raised = value
	local tween = TweenInfo.new(settings.RaiseSeconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	if raised then
		fitToScreen()
		update()
		watch.Visible = true
		watch.Position = UDim2.new(0.5, 0, 1, settings.Size * 1.2)
		watch.Rotation = 9
		watch.GroupTransparency = 0
		TweenService:Create(watch, tween, { Position = UDim2.new(0.5, 0, 1, -24), Rotation = -3 }):Play()
		renderConnection = RunService.RenderStepped:Connect(update)
	else
		if renderConnection then
			renderConnection:Disconnect()
			renderConnection = nil
		end
		local lower = TweenService:Create(watch, UITheme.EaseIn, {
			Position = UDim2.new(0.5, 0, 1, settings.Size * 1.2),
			Rotation = 9,
		})
		lower.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and not raised then
				watch.Visible = false
			end
		end)
		lower:Play()
	end
end

function PocketWatchController.start()
	screen = UIComponents.screen("EstatePocketWatch", 3)
	buildWatch()
	ContextActionService:BindAction(ACTION, function(_, state)
		if state == Enum.UserInputState.Begin and not GuiService.MenuIsOpen then
			setRaised(not raised)
		end
		return Enum.ContextActionResult.Pass
	end, false, unpack(settings.Keys))
end

return PocketWatchController
