-- The guest book and the gallery, seen (design.md 5.8). GuestBookService sends the newest pages to
-- whoever signs or reads the book; this shows them as a page of names and dates. It also hangs a
-- portrait in each gallery frame: the server names the sitter, and the picture is the sitter's
-- Roblox headshot, fetched here because only clients draw.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))
local UIComponents = require(Shared:WaitForChild("UIComponents"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local GuestBookController = {}

local settings = Config.GuestBook
local CLOSE_ACTION = "EstateGuestBookClose"
local localPlayer = Players.LocalPlayer

-- The book ----------------------------------------------------------------------------------------

local panel
local showing = false
local openedAt

local function rootPosition()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

local function close()
	if not showing then
		return
	end
	showing = false
	ContextActionService:UnbindAction(CLOSE_ACTION)
	UIComponents.fade(panel, false)
end

local function show(page)
	for _, child in ipairs(panel:GetChildren()) do
		if not child:IsA("UIComponent") then
			child:Destroy()
		end
	end
	local heading = UIComponents.text(panel, "VELMONT -- VISITORS", "small", 1)
	heading.TextColor3 = UITheme.Colors.Accent
	UIComponents.rule(panel, 2)
	if #page.Lines == 0 then
		UIComponents.text(panel, "The page is blank.", "large", 3)
	end
	for index, line in ipairs(page.Lines) do
		UIComponents.text(panel, string.format("%s  --  %s", line.Name, line.Date), "large", 2 + index)
	end
	if page.Note then
		UIComponents.text(panel, page.Note, "small", 90)
	end
	UIComponents.rule(panel, 91)
	local shut = UIComponents.button(panel, "Close the book", close, 92)
	shut.instance.TextXAlignment = Enum.TextXAlignment.Left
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

-- The gallery -------------------------------------------------------------------------------------

local frames = {} -- [part] = { gui, image, name, connections }

local function hang(part)
	local entry = frames[part]
	local userId = part:GetAttribute(Attributes.GalleryUserId)
	local name = part:GetAttribute(Attributes.GalleryName)
	entry.name.Text = name or ""
	entry.name.Visible = name ~= nil
	if type(userId) ~= "number" then
		entry.image.Image = ""
		return
	end
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
		end)
		if frames[part] == entry and part:GetAttribute(Attributes.GalleryUserId) == userId then
			entry.image.Image = ok and image or ""
		end
	end)
end

local function claimFrame(part)
	if not part:IsA("BasePart") or frames[part] then
		return
	end
	-- Drawn on the frame's front face, a painted canvas with a brass name plate beneath.
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Portrait"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 1
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.BackgroundColor3 = Color3.fromRGB(46, 38, 30)
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 0.84)
	image.ScaleType = Enum.ScaleType.Crop
	image.Parent = gui
	local name = Instance.new("TextLabel")
	name.BackgroundColor3 = Color3.fromRGB(150, 120, 64)
	name.BorderSizePixel = 0
	name.Position = UDim2.fromScale(0.2, 0.87)
	name.Size = UDim2.fromScale(0.6, 0.1)
	name.Font = UITheme.Font
	name.TextScaled = true
	name.TextColor3 = Color3.fromRGB(30, 24, 16)
	name.Parent = gui
	local entry = { gui = gui, image = image, name = name, connections = {} }
	frames[part] = entry
	for _, attribute in ipairs({ Attributes.GalleryUserId, Attributes.GalleryName }) do
		table.insert(
			entry.connections,
			part:GetAttributeChangedSignal(attribute):Connect(function()
				hang(part)
			end)
		)
	end
	hang(part)
end

local function releaseFrame(part)
	local entry = frames[part]
	if entry then
		entry.gui:Destroy()
		for _, connection in ipairs(entry.connections) do
			connection:Disconnect()
		end
	end
	frames[part] = nil
end

function GuestBookController.start()
	local screen = UIComponents.screen("EstateGuestBook", 8)
	panel = UIComponents.panel(screen, Vector2.new(settings.ReadWidth, 0), UDim2.fromScale(0.5, 0.5))
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	UIComponents.list(panel, UITheme.Gap)
	Net.on("GuestBook", function(page)
		if type(page) ~= "table" or type(page.Lines) ~= "table" then
			return
		end
		openedAt = rootPosition()
		show(page)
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

	CollectionService:GetInstanceAddedSignal(Tags.GalleryFrame):Connect(claimFrame)
	CollectionService:GetInstanceRemovedSignal(Tags.GalleryFrame):Connect(releaseFrame)
	for _, part in ipairs(CollectionService:GetTagged(Tags.GalleryFrame)) do
		claimFrame(part)
	end
end

return GuestBookController
