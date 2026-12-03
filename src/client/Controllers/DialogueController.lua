-- Conversations, drawn (design.md 5.4, DialogueClient). The server sends each line; this shows it
-- low on the screen in the estate's hand -- who is speaking, what they said, and the replies on
-- offer -- and sends back only which reply was picked, by number. Keys 1-9 pick a reply; the
-- gamepad's B, or walking away, ends it.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local DialogueController = {}

local settings = Config.Dialogue
local CHOOSE_ACTION = "EstateDialogueChoose"
local LEAVE_ACTION = "EstateDialogueLeave"
local NUMBER_KEYS = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
}

local screen, panel, content
local showing = false
local waiting = false -- a reply is on its way to the server
local optionCount = 0
local choose -- forward declaration

-- Removes the last line and its replies, keeping the panel's own padding, border and layout.
local function clear()
	for _, child in ipairs(content:GetChildren()) do
		if not child:IsA("UIComponent") then
			child:Destroy()
		end
	end
end

local function hide()
	if not showing then
		return
	end
	showing = false
	waiting = false
	ContextActionService:UnbindAction(CHOOSE_ACTION)
	ContextActionService:UnbindAction(LEAVE_ACTION)
	UIComponents.fade(panel, false)
end

local function leave()
	Net.send("DialogueClose")
	hide()
end

local function show(payload)
	clear()
	waiting = false
	local speaker = UIComponents.text(content, string.upper(payload.Speaker .. ", " .. payload.Title), "small", 1)
	speaker.TextColor3 = UITheme.Colors.Accent
	local line = UIComponents.text(content, payload.Text, "large", 2)
	line.AutomaticSize = Enum.AutomaticSize.Y
	line.Size = UDim2.fromScale(1, 0)
	UIComponents.rule(content, 3)
	optionCount = #payload.Options
	for index, label in ipairs(payload.Options) do
		local handle = UIComponents.button(content, index .. ".  " .. label, function()
			choose(index)
		end, 10 + index)
		handle.instance.TextXAlignment = Enum.TextXAlignment.Left
	end
	if optionCount == 0 then
		local handle = UIComponents.button(content, "Leave", leave, 10)
		handle.instance.TextXAlignment = Enum.TextXAlignment.Left
	end
	if not showing then
		showing = true
		UIComponents.fade(panel, true)
		ContextActionService:BindAction(CHOOSE_ACTION, function(_, state, input)
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			for index, key in ipairs(NUMBER_KEYS) do
				if input.KeyCode == key and index <= optionCount then
					choose(index)
					return Enum.ContextActionResult.Sink
				end
			end
			return Enum.ContextActionResult.Pass
		end, false, unpack(NUMBER_KEYS))
		ContextActionService:BindAction(LEAVE_ACTION, function(_, state)
			if state == Enum.UserInputState.Begin then
				leave()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.ButtonB)
	end
end

function choose(index)
	if waiting or not showing then
		return
	end
	waiting = true
	task.spawn(function()
		local ok, reply = pcall(Net.call, "DialogueChoose", index)
		if not showing then
			return
		end
		if ok and type(reply) == "table" then
			show(reply)
		else
			hide()
		end
	end)
end

function DialogueController.start()
	screen = UIComponents.screen("EstateDialogue", 8)
	panel = UIComponents.panel(screen, Vector2.new(settings.Width, 0), UDim2.new(0.5, 0, 1, -48))
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	content = panel
	UIComponents.list(content, UITheme.Gap)
	Net.prepare("DialogueClose")
	Net.on("Dialogue", function(payload)
		if type(payload) == "table" then
			show(payload)
		else
			hide()
		end
	end)
end

return DialogueController
