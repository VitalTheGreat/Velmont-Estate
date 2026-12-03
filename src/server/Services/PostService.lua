-- The post (design.md 5.8). Claims PostTable: a part lying on the hall table, front face toward the
-- room. Each estate morning at Config.Post.ArriveHour a letter or two from Letters, chosen for the
-- season and the weather and not repeating the last few days, are laid there as real letters;
-- a prompt picks them up, and the server sends what they say to the one reading
-- (PostController draws them).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local Letters = require(Shared:WaitForChild("Letters"))
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local PostService = {}

local LOG = "[PostService]"
local ACTION_ID = "Post"
local settings = Config.Post
local random = Random.new()

local tables = {} -- [table part] = { prompt, folder }
local today = {} -- the letters on the table now
local recent = {} -- ids laid recently, newest last
local deliveredDay -- the estate day whose post has come

local function eligible(letter)
	local condition = letter.If
	if not condition then
		return true
	end
	if condition.Season and ReplicatedStorage:GetAttribute(Attributes.Season) ~= condition.Season then
		return false
	end
	if condition.Weather and ReplicatedStorage:GetAttribute(Attributes.Weather) ~= condition.Weather then
		return false
	end
	return true
end

local function wasRecent(id)
	for _, recentId in ipairs(recent) do
		if recentId == id then
			return true
		end
	end
	return false
end

local function choose()
	local pool, total = {}, 0
	for _, letter in ipairs(Letters.All) do
		if eligible(letter) and not wasRecent(letter.Id) then
			table.insert(pool, letter)
			total = total + (letter.Weight or 1)
		end
	end
	local chosen = {}
	local count = random:NextInteger(settings.MinLetters, settings.MaxLetters)
	while #chosen < count and #pool > 0 do
		local roll = random:NextNumber() * total
		for index, letter in ipairs(pool) do
			roll = roll - (letter.Weight or 1)
			if roll <= 0 or index == #pool then
				table.insert(chosen, letter)
				total = total - (letter.Weight or 1)
				table.remove(pool, index)
				break
			end
		end
	end
	return chosen
end

-- Lays the letters on each table as small fanned envelopes; the prompt only shows when there is post.
local function lay()
	for part, entry in pairs(tables) do
		entry.folder:ClearAllChildren()
		for index = 1, #today do
			local letter = Instance.new("Part")
			letter.Name = "Letter"
			letter.Anchored = true
			letter.CanCollide = false
			letter.CanQuery = false
			letter.CanTouch = false
			letter.Material = Enum.Material.SmoothPlastic
			letter.Color = settings.PaperColor
			letter.Size = settings.LetterSize
			local fan = math.rad(settings.FanDegrees * (index - 1) - settings.FanDegrees * (#today - 1) / 2)
			local lift = settings.LetterSize.Y * (index - 0.5)
			letter.CFrame = part.CFrame
				* CFrame.new(0, part.Size.Y / 2 + lift, (index - 1) * -0.15)
				* CFrame.Angles(0, fan, 0)
			letter.Parent = entry.folder
		end
		entry.prompt.Enabled = #today > 0
	end
end

local function deliver(day)
	deliveredDay = day
	today = choose()
	for _, letter in ipairs(today) do
		table.insert(recent, letter.Id)
	end
	while #recent > settings.RememberLetters do
		table.remove(recent, 1)
	end
	lay()
	local froms = {}
	for _, letter in ipairs(today) do
		table.insert(froms, letter.From)
	end
	print(LOG, string.format("day %d: the post has come -- %s", day, table.concat(froms, "; ")))
end

local function claim(part)
	if not part:IsA("BasePart") or tables[part] then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PostPrompt"
	prompt.ObjectText = settings.ObjectText
	prompt.ActionText = settings.ActionText
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt:SetAttribute(Attributes.ActionId, ACTION_ID)
	prompt:SetAttribute(Attributes.RequiredRank, settings.RequiredRank)
	prompt.Parent = part
	local folder = Instance.new("Folder")
	folder.Name = "Post"
	folder.Parent = part
	tables[part] = { prompt = prompt, folder = folder }
	lay()
end

local function release(part)
	local entry = tables[part]
	if entry then
		entry.prompt:Destroy()
		entry.folder:Destroy()
	end
	tables[part] = nil
end

function PostService.start()
	CollectionService:GetInstanceAddedSignal(Tags.PostTable):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(Tags.PostTable):Connect(release)
	for _, part in ipairs(CollectionService:GetTagged(Tags.PostTable)) do
		claim(part)
	end
	Net.declarePush("Post")
	Bus.subscribe(Bus.Topics.InteractionValidated, function(player, prompt, actionId)
		local entry = prompt.Parent and tables[prompt.Parent]
		if actionId ~= ACTION_ID or not entry or entry.prompt ~= prompt or #today == 0 then
			return
		end
		local letters = {}
		for _, letter in ipairs(today) do
			table.insert(letters, { From = letter.From, Text = letter.Text })
		end
		Net.push("Post", player, letters)
	end)
	-- The post comes once a day; a server starting after the hour finds that day's already there.
	task.spawn(function()
		while true do
			local hours = Clock.hours()
			local day = Clock.day()
			if hours and day then
				local due = hours >= settings.ArriveHour and day or day - 1
				if due ~= deliveredDay then
					deliver(due)
				end
			end
			task.wait(settings.CheckSeconds)
		end
	end)
	if next(tables) == nil then
		print(LOG, "waiting for a part tagged PostTable -- the post will come but has nowhere to lie")
	end
	print(LOG, string.format("started -- the post comes at %02d:00", settings.ArriveHour))
end

return PostService
