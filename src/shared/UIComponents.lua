-- Screen-space pieces built once and reused (design.md 5.7), all from UITheme. Client-side only.
-- Used where a screen panel is unavoidable -- the ledger, a score -- never for a HUD.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UITheme = require(script.Parent:WaitForChild("UITheme"))

local UIComponents = {}

local colors = UITheme.Colors

-- A ScreenGui in the local player's PlayerGui that survives respawns.
function UIComponents.screen(name, displayOrder)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 0
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- A charcoal panel with a champagne rule round it, as a CanvasGroup so it fades as one.
-- `size` is in pixels; the panel is centred unless a position is given.
function UIComponents.panel(parent, size, position)
	local panel = Instance.new("CanvasGroup")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = position or UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(size.X, size.Y)
	panel.BackgroundColor3 = colors.Ground
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	local stroke = Instance.new("UIStroke")
	stroke.Color = colors.Rule
	stroke.Thickness = UITheme.Rule
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, UITheme.Margin)
	padding.PaddingBottom = UDim.new(0, UITheme.Margin)
	padding.PaddingLeft = UDim.new(0, UITheme.Margin)
	padding.PaddingRight = UDim.new(0, UITheme.Margin)
	padding.Parent = panel
	panel.Parent = parent
	return panel
end

-- A vertical list layout in `parent`, items in LayoutOrder.
function UIComponents.list(parent, gap, horizontal)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap or UITheme.Gap)
	if horizontal then
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
	end
	layout.Parent = parent
	return layout
end

-- A line of text at one of the two sizes ("large" or "small").
function UIComponents.text(parent, text, size, order)
	local large = size == "large"
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.LayoutOrder = order or 0
	label.BackgroundTransparency = 1
	label.Font = UITheme.Font
	label.TextSize = large and UITheme.TextLarge or UITheme.TextSmall
	label.TextColor3 = large and colors.Text or colors.TextSoft
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Size = UDim2.new(1, 0, 0, (large and UITheme.TextLarge or UITheme.TextSmall) + 8)
	label.Text = text
	label.Parent = parent
	return label
end

-- A thin champagne rule across `parent`.
function UIComponents.rule(parent, order)
	local line = Instance.new("Frame")
	line.Name = "Rule"
	line.LayoutOrder = order or 0
	line.BorderSizePixel = 0
	line.BackgroundColor3 = colors.Rule
	line.BackgroundTransparency = 0.35
	line.Size = UDim2.new(1, 0, 0, UITheme.Rule)
	line.Parent = parent
	return line
end

-- A word that acts when chosen. The returned handle's setSelected(true) keeps it underlined.
function UIComponents.button(parent, text, onActivated, order)
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.LayoutOrder = order or 0
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Font = UITheme.Font
	button.TextSize = UITheme.TextSmall
	button.TextColor3 = colors.TextSoft
	button.Text = text
	button.Size = UDim2.fromOffset(math.max(48, #text * 9 + 16), UITheme.TextSmall + 12)
	local underline = Instance.new("Frame")
	underline.Name = "Underline"
	underline.AnchorPoint = Vector2.new(0.5, 1)
	underline.Position = UDim2.fromScale(0.5, 1)
	underline.Size = UDim2.fromOffset(0, UITheme.Rule)
	underline.BorderSizePixel = 0
	underline.BackgroundColor3 = colors.Accent
	underline.Parent = button
	local selected = false
	local function show(hover)
		local on = selected or hover
		button.TextColor3 = on and colors.Text or colors.TextSoft
		TweenService:Create(underline, UITheme.Ease, { Size = UDim2.new(on and 0.8 or 0, 0, 0, UITheme.Rule) }):Play()
	end
	button.MouseEnter:Connect(function()
		show(true)
	end)
	button.MouseLeave:Connect(function()
		show(false)
	end)
	button.Activated:Connect(function()
		onActivated()
	end)
	button.Parent = parent
	local handle = { instance = button }
	function handle.setSelected(value)
		selected = value
		show(false)
	end
	return handle
end

-- Fades a CanvasGroup in or out; resolves the group's visibility at the end of a fade out.
function UIComponents.fade(group, visible)
	if visible then
		group.Visible = true
		group.GroupTransparency = 1
		TweenService:Create(group, UITheme.Ease, { GroupTransparency = 0 }):Play()
		return
	end
	local tween = TweenService:Create(group, UITheme.EaseIn, { GroupTransparency = 1 })
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			group.Visible = false
		end
	end)
	tween:Play()
end

return UIComponents
