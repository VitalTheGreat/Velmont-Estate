-- The ledger on the study desk (design.md 5.7). Claims the EstateLedger tag on this client: the
-- book offers to be opened, and opening it brings up its pages -- personal settings, and the clay
-- record. This is one of the few places a screen panel is allowed, so it is drawn from UITheme and
-- nothing else. Walking away from the desk closes it.
--
-- Settings are the player's own (Settings); the clay record is asked of the server (RangeRecord).

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Settings = require(Shared:WaitForChild("Settings"))
local Tags = require(Shared:WaitForChild("Tags"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local LedgerController = {}

local LOG = "[LedgerController]"
local settings = Config.Interface.Ledger
local localPlayer = Players.LocalPlayer
local CLOSE_ACTION = "EstateLedgerClose"

local screen, panel, content
local tabs = {}
local openAt -- the ledger part the book was opened at
local watchConnection
local prompts = {} -- [part] = ProximityPrompt

local function clearContent()
	for _, child in ipairs(content:GetChildren()) do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function settingsPage()
	for order, definition in ipairs(Config.Settings) do
		local row = Instance.new("Frame")
		row.Name = definition.Id
		row.LayoutOrder = order
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, UITheme.TextLarge + 12)
		row.Parent = content
		UIComponents.list(row, UITheme.Gap, true)
		local name = UIComponents.text(row, definition.Label, "large", 0)
		name.Size = UDim2.new(0, 230, 1, 0)
		local buttons = {}
		local function refresh()
			for value, handle in pairs(buttons) do
				handle.setSelected(Settings.get(definition.Id) == value)
			end
		end
		for index, option in ipairs(definition.Options) do
			buttons[option.Value] = UIComponents.button(row, option.Label, function()
				Settings.set(definition.Id, option.Value)
				refresh()
			end, index)
		end
		refresh()
	end
end

local function clock(hours)
	local whole = math.floor(hours)
	return string.format("%02d:%02d", whole, math.floor((hours - whole) * 60))
end

local function rangePage()
	local waiting = UIComponents.text(content, "Turning to the range...", "small", 1)
	task.spawn(function()
		local ok, record = pcall(Net.call, "RangeRecord")
		if not waiting.Parent then
			return
		end
		waiting:Destroy()
		if not ok or type(record) ~= "table" then
			UIComponents.text(content, "The range book could not be found.", "small", 1)
			return
		end
		local rounds = record.rounds or {}
		if #rounds == 0 then
			UIComponents.text(content, "No rounds shot on this visit.", "large", 1)
			UIComponents.text(content, "The range lies below the house, beyond the lawn.", "small", 2)
			return
		end
		UIComponents.text(content, string.format("Best on this visit: %d of %d", record.best, record.out), "large", 1)
		UIComponents.rule(content, 2)
		for index = #rounds, math.max(1, #rounds - 7), -1 do
			local round = rounds[index]
			local line =
				string.format("Day %d, %s  --  %d of %d", round.day + 1, clock(round.hour), round.hits, round.shot)
			UIComponents.text(content, line, "small", 10 + #rounds - index)
		end
	end)
end

local PAGES = {
	{ Name = "Settings", Build = settingsPage },
	{ Name = "The range", Build = rangePage },
}

local function showPage(index)
	clearContent()
	for i, handle in ipairs(tabs) do
		handle.setSelected(i == index)
	end
	PAGES[index].Build()
end

local function close()
	if not openAt then
		return
	end
	openAt = nil
	if watchConnection then
		watchConnection:Disconnect()
		watchConnection = nil
	end
	ContextActionService:UnbindAction(CLOSE_ACTION)
	UIComponents.fade(panel, false)
	for _, prompt in pairs(prompts) do
		prompt.Enabled = true
	end
end

local function open(part)
	if openAt then
		return
	end
	openAt = part
	for _, prompt in pairs(prompts) do
		prompt.Enabled = false
	end
	showPage(1)
	UIComponents.fade(panel, true)
	ContextActionService:BindAction(CLOSE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonB)
	watchConnection = RunService.Heartbeat:Connect(function()
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not openAt or (root.Position - openAt.Position).Magnitude > settings.CloseDistance then
			close()
		end
	end)
end

local function buildPanel()
	screen = UIComponents.screen("EstateLedger", 10)
	panel = UIComponents.panel(screen, Vector2.new(settings.Width, settings.Height))
	panel.Visible = false
	UIComponents.list(panel, UITheme.Gap)
	UIComponents.text(panel, "The Ledger", "large", 1)
	local tabRow = Instance.new("Frame")
	tabRow.LayoutOrder = 2
	tabRow.BackgroundTransparency = 1
	tabRow.Size = UDim2.new(1, 0, 0, UITheme.TextSmall + 12)
	tabRow.Parent = panel
	UIComponents.list(tabRow, UITheme.Gap * 2, true)
	for index, page in ipairs(PAGES) do
		tabs[index] = UIComponents.button(tabRow, page.Name, function()
			showPage(index)
		end, index)
	end
	UIComponents.rule(panel, 3)
	content = Instance.new("ScrollingFrame")
	content.Name = "Page"
	content.LayoutOrder = 4
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ScrollBarThickness = 2
	content.ScrollBarImageColor3 = UITheme.Colors.Rule
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.CanvasSize = UDim2.new()
	content.Size = UDim2.new(1, 0, 1, -(UITheme.TextLarge + UITheme.TextSmall * 2 + 80))
	content.Parent = panel
	UIComponents.list(content, UITheme.Gap)
	local closeButton = UIComponents.button(panel, "Close the ledger", close, 5)
	closeButton.instance.Modal = true
end

local function claim(part)
	if not part:IsA("BasePart") or prompts[part] then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LedgerPrompt"
	prompt.ObjectText = settings.ObjectText
	prompt.ActionText = settings.ActionText
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Triggered:Connect(function()
		open(part)
	end)
	prompt.Parent = part
	prompts[part] = prompt
end

local function release(part)
	local prompt = prompts[part]
	prompts[part] = nil
	if prompt then
		prompt:Destroy()
	end
	if openAt == part then
		close()
	end
end

function LedgerController.start()
	buildPanel()
	CollectionService:GetInstanceAddedSignal(Tags.Ledger):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.Ledger):Connect(release)
	local existing = CollectionService:GetTagged(Tags.Ledger)
	for _, part in ipairs(existing) do
		claim(part)
	end
	if #existing == 0 then
		print(LOG, "waiting for a part tagged " .. Tags.Ledger)
	end
end

return LedgerController
