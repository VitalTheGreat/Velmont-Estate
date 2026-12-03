-- Reading the post (design.md 5.8). PostService sends the letters on the hall table to whoever
-- picks them up; this shows them one at a time, centred, in the estate's hand. It is a local
-- view: walking away from the table, or putting them down, closes it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local PostController = {}

local settings = Config.Post
local CLOSE_ACTION = "EstatePostClose"
local localPlayer = Players.LocalPlayer

local panel
local letters = {}
local showing = false
local openedAt -- where the reader stood when the letters were picked up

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
	ContextActionService:UnbindAction(CLOSE_ACTION)
	UIComponents.fade(panel, false)
end

local function rootPosition()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

local function show(index)
	clear()
	local letter = letters[index]
	local from = UIComponents.text(panel, string.upper(letter.From), "small", 1)
	from.TextColor3 = UITheme.Colors.Accent
	UIComponents.rule(panel, 2)
	for paragraph, text in ipairs(letter.Text) do
		local label = UIComponents.text(panel, text, "large", 2 + paragraph)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.fromScale(1, 0)
	end
	UIComponents.rule(panel, 50)
	if index < #letters then
		local nextLetter = UIComponents.button(
			panel,
			string.format("The next letter (%d of %d)", index + 1, #letters),
			function()
				show(index + 1)
			end,
			51
		)
		nextLetter.instance.TextXAlignment = Enum.TextXAlignment.Left
	end
	local down = UIComponents.button(panel, "Put them down", close, 52)
	down.instance.TextXAlignment = Enum.TextXAlignment.Left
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
end

function PostController.start()
	local screen = UIComponents.screen("EstatePost", 8)
	panel = UIComponents.panel(screen, Vector2.new(settings.ReadWidth, 0), UDim2.fromScale(0.5, 0.5))
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	UIComponents.list(panel, UITheme.Gap)
	Net.on("Post", function(received)
		if type(received) ~= "table" or #received == 0 then
			return
		end
		letters = received
		openedAt = rootPosition()
		show(1)
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local here = rootPosition()
			if showing and (not here or not openedAt or (here - openedAt).Magnitude > settings.ReadDistance) then
				close()
			end
		end
	end)
end

return PostController
