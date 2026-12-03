-- The sole source of visual constants for anything drawn (design.md 5.7): colours, type, spacing
-- and easing. Charcoal grounds, champagne rules, generous margins, one weight of type at two sizes.

local Config = require(script.Parent:WaitForChild("Config"))

local palette = Config.Palette

local UITheme = {}

UITheme.Colors = {
	Ground = palette.CharcoalDeep,
	Panel = palette.Charcoal,
	Rule = palette.Champagne,
	Text = palette.Parchment,
	TextSoft = palette.ChampagneSoft,
	Accent = palette.Champagne,
	-- Drawn things: the map, the watch dial.
	Paper = Color3.fromRGB(222, 210, 184),
	Ink = Color3.fromRGB(58, 48, 38),
	InkSoft = Color3.fromRGB(120, 104, 84),
	Brass = Color3.fromRGB(176, 146, 92),
	BrassDark = Color3.fromRGB(110, 88, 52),
}

UITheme.Font = Enum.Font.Garamond
UITheme.TextLarge = 26
UITheme.TextSmall = 18

UITheme.Margin = 24
UITheme.Gap = 10
UITheme.Rule = 1

UITheme.Ease = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
UITheme.EaseIn = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
UITheme.EaseSlow = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

return UITheme
