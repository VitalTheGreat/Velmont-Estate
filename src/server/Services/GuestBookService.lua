-- The guest book and the gallery (design.md 5.8). Claims GuestBook (the book in the entrance hall)
-- and GalleryFrame (portrait frames on the gallery landing).
--
-- Signing writes the visitor's name and the real date into the book (GuestBook, once a day each),
-- and the newest signatories hang in the gallery frames, newest at Frame 1. Reading sends the
-- newest pages to the reader (GuestBookController draws them, and the portraits). Until keeping it
-- in the DataStore is approved, the book lasts as long as the server.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Config = require(Shared:WaitForChild("Config"))
local GuestBook = require(Shared:WaitForChild("GuestBook"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local GuestBookService = {}

local LOG = "[GuestBookService]"
local SIGN_ID = "GuestBookSign"
local READ_ID = "GuestBookRead"
local settings = Config.GuestBook

local books = {} -- [part] = { sign, read }
local MONTHS = {
	"January",
	"February",
	"March",
	"April",
	"May",
	"June",
	"July",
	"August",
	"September",
	"October",
	"November",
	"December",
}

local function dated(entry)
	return string.format("%d %s %d", entry.Day, MONTHS[entry.Month] or "?", entry.Year)
end

-- The newest distinct signatories, newest first, into the frames in order.
local function hangGallery()
	local frames = {}
	for _, frame in ipairs(CollectionService:GetTagged(Tags.GalleryFrame)) do
		if frame:IsA("BasePart") then
			table.insert(frames, frame)
		end
	end
	table.sort(frames, function(a, b)
		return (a:GetAttribute(Attributes.GalleryFrame) or 99) < (b:GetAttribute(Attributes.GalleryFrame) or 99)
	end)
	local sitters, seen = {}, {}
	for _, entry in ipairs(GuestBook.recent(settings.Keep)) do
		if not seen[entry.UserId] then
			seen[entry.UserId] = true
			table.insert(sitters, entry)
			if #sitters >= #frames then
				break
			end
		end
	end
	for index, frame in ipairs(frames) do
		local sitter = sitters[index]
		frame:SetAttribute(Attributes.GalleryUserId, sitter and sitter.UserId or nil)
		frame:SetAttribute(Attributes.GalleryName, sitter and sitter.Name or nil)
	end
end

local function pages()
	local lines = {}
	for _, entry in ipairs(GuestBook.recent(settings.ShowLines)) do
		table.insert(lines, { Name = entry.Name, Date = dated(entry) })
	end
	return lines
end

local function sign(player)
	local now = os.date("!*t")
	local entry =
		{ UserId = player.UserId, Name = player.DisplayName, Year = now.year, Month = now.month, Day = now.day }
	local note
	if GuestBook.add(entry) then
		print(LOG, string.format("%s signed the book, %s", player.Name, dated(entry)))
		Bus.publish(Bus.Topics.GuestBookSigned, player)
		hangGallery()
	else
		note = "Your name is already in the book today."
	end
	Net.push("GuestBook", player, { Lines = pages(), Note = note })
end

local function prompt(part, name, actionId, text, key, hold)
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ObjectText = settings.ObjectText
	p.ActionText = text
	p.KeyboardKeyCode = key
	p.HoldDuration = hold
	p.MaxActivationDistance = settings.PromptDistance
	p.RequiresLineOfSight = false
	p.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	p:SetAttribute(Attributes.ActionId, actionId)
	p:SetAttribute(Attributes.RequiredRank, settings.RequiredRank)
	p.Parent = part
	return p
end

local function claim(part)
	if not part:IsA("BasePart") or books[part] then
		return
	end
	books[part] = {
		sign = prompt(part, "SignPrompt", SIGN_ID, settings.SignText, Enum.KeyCode.E, settings.SignHoldSeconds),
		read = prompt(part, "ReadPrompt", READ_ID, settings.ReadText, settings.ReadKey, 0),
	}
end

local function release(part)
	local entry = books[part]
	if entry then
		entry.sign:Destroy()
		entry.read:Destroy()
	end
	books[part] = nil
end

function GuestBookService.start()
	GuestBook.setKeep(settings.Keep)
	CollectionService:GetInstanceAddedSignal(Tags.GuestBook):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.GuestBook):Connect(release)
	for _, part in ipairs(CollectionService:GetTagged(Tags.GuestBook)) do
		claim(part)
	end
	CollectionService:GetInstanceAddedSignal(Tags.GalleryFrame):Connect(hangGallery)
	Net.declarePush("GuestBook")
	Bus.subscribe(Bus.Topics.InteractionValidated, function(player, validated, actionId)
		local entry = validated.Parent and books[validated.Parent]
		if not entry then
			return
		end
		if actionId == SIGN_ID and validated == entry.sign then
			sign(player)
		elseif actionId == READ_ID and validated == entry.read then
			Net.push("GuestBook", player, { Lines = pages() })
		end
	end)
	hangGallery()
	if next(books) == nil then
		print(LOG, "waiting for a part tagged GuestBook")
	end
	print(LOG, string.format("started -- %d frames in the gallery", #CollectionService:GetTagged(Tags.GalleryFrame)))
end

return GuestBookService
