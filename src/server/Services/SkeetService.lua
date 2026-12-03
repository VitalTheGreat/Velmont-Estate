-- The clay range: round flow, stand rotation, scoring and trap sequencing (design.md 5.6).
--
-- Claims TrapHouse (parts with a House attribute, "High" or "Low"; their front face is the window),
-- ShootingStand (parts with a Stand number) and RangePost (the scoring post: its front face carries
-- the scorecard, and a prompt there begins or stops a round). One round at a time.
--
-- A round follows Config.Range.Sequence: stand by stand, presentation by presentation. The shooter
-- stands on the current stand and calls (the SkeetPull request); after a short random delay the
-- presentation's houses throw through DiscService, and the presentation is scored once each of
-- its clays has broken or come down. Walking off, dying or leaving ends the round unrecorded.
-- A finished round is published as RangeRoundFinished and kept in the player's record (Profiles,
-- which SaveService stores) so the study ledger can show it (the RangeRecord request).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Profiles = require(Shared:WaitForChild("Profiles"))
local RangeState = require(Shared:WaitForChild("RangeState"))
local Tags = require(Shared:WaitForChild("Tags"))

local SkeetService = {}

local LOG = "[SkeetService]"
local ACTION_ID = "SkeetRound"
local settings = Config.Range
local palette = Config.Palette
local random = Random.new()

local stands = {} -- [stand number] = part
local post, prompt, board
local round -- { player, stand, step, card, busy, presentation, farSince, connections }
local presentations = {} -- [id] = { round, expected, order, results, resolved }
local clayPresentation = {} -- [clayId] = presentation id
local nextPresentationId = 0
local lastResult -- { name, score, card, abandoned } shown on the board between rounds

local function housesUsed()
	local used, list = {}, {}
	for _, stand in ipairs(settings.Sequence) do
		for _, presentation in ipairs(stand) do
			for _, house in ipairs(presentation) do
				if not used[house] then
					used[house] = true
					table.insert(list, house)
				end
			end
		end
	end
	return list
end

local function missingPieces()
	local missing = {}
	for i = 1, #settings.Sequence do
		if not stands[i] then
			table.insert(missing, Tags.ShootingStand .. " with Stand=" .. i)
		end
	end
	for _, house in ipairs(housesUsed()) do
		if not RangeState.houses[house] then
			table.insert(missing, Tags.TrapHouse .. " with House=" .. house)
		end
	end
	if not post then
		table.insert(missing, "a part tagged " .. Tags.RangePost)
	end
	return missing
end

local function totalOf(card)
	local hits, shot = 0, 0
	for _, marks in ipairs(card) do
		for _, hit in ipairs(marks) do
			shot = shot + 1
			if hit then
				hits = hits + 1
			end
		end
	end
	return hits, shot
end

local function describe(houses)
	if #houses > 1 then
		return "a double"
	end
	return houses[1] .. " house"
end

-- The scorecard ------------------------------------------------------------------------------

local function label(parent, name, order, height, text, color, font)
	local item = Instance.new("TextLabel")
	item.Name = name
	item.LayoutOrder = order
	item.Size = UDim2.fromScale(1, height)
	item.BackgroundTransparency = 1
	item.Font = font or Enum.Font.Garamond
	item.TextScaled = true
	item.TextColor3 = color
	item.Text = text
	item.Parent = parent
	return item
end

local function buildBoard(part)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "RangeScorecard"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = settings.BoardPixelsPerStud
	gui.LightInfluence = 0.6
	gui.Parent = part

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = palette.CharcoalDeep
	frame.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = palette.Champagne
	stroke.Thickness = 3
	stroke.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.04, 0)
	padding.PaddingBottom = UDim.new(0.04, 0)
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.01, 0)
	layout.Parent = frame

	local rowHeight = 0.62 / #settings.Sequence
	local refs = { rows = {} }
	refs.title = label(frame, "Title", 1, 0.1, "VELMONT ESTATE  ·  CLAY RANGE", palette.Champagne)
	refs.shooter = label(frame, "Shooter", 2, 0.09, "", palette.Parchment)
	for stand = 1, #settings.Sequence do
		local row = Instance.new("Frame")
		row.Name = "Stand" .. stand
		row.LayoutOrder = 2 + stand
		row.Size = UDim2.fromScale(1, rowHeight)
		row.BackgroundTransparency = 1
		row.Parent = frame
		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rowLayout.Parent = row
		local name = label(row, "Name", 0, 1, "Stand " .. stand, palette.ChampagneSoft)
		name.Size = UDim2.fromScale(0.3, 0.8)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local marks = {}
		local count = 0
		for _, presentation in ipairs(settings.Sequence[stand]) do
			count = count + #presentation
		end
		for i = 1, count do
			local mark = label(row, "Mark" .. i, i, 1, "·", palette.ChampagneSoft)
			mark.Size = UDim2.fromScale(0.7 / count, 0.8)
			marks[i] = mark
		end
		refs.rows[stand] = marks
	end
	refs.total = label(frame, "Total", 50, 0.09, "", palette.Champagne)
	refs.status = label(frame, "Status", 51, 0.07, "", palette.ChampagneSoft)
	return refs
end

local function renderBoard()
	if not board then
		return
	end
	local card, name, status
	if round then
		card = round.card
		name = round.player.DisplayName
		local houses = settings.Sequence[round.stand][round.step]
		if round.busy then
			status = "Stand " .. round.stand .. "  ·  " .. describe(houses)
		else
			status = "Stand " .. round.stand .. "  ·  " .. describe(houses) .. "  ·  call when ready"
		end
	elseif lastResult then
		card = lastResult.card
		name = lastResult.name
		status = lastResult.abandoned and "Round not finished" or "Round complete"
	else
		card = {}
		name = ""
		status = #missingPieces() == 0 and "The range is ready" or "The range is not yet laid out"
	end
	board.shooter.Text = name
	for stand, marks in ipairs(board.rows) do
		local results = card[stand] or {}
		for i, mark in ipairs(marks) do
			local hit = results[i]
			if hit == true then
				mark.Text = "X"
				mark.TextColor3 = palette.Champagne
			elseif hit == false then
				mark.Text = "O"
				mark.TextColor3 = palette.Parchment
			else
				mark.Text = "·"
				mark.TextColor3 = palette.ChampagneSoft
			end
		end
	end
	if round or lastResult then
		local hits, shot = totalOf(card)
		board.total.Text = string.format("%d of %d", hits, shot)
	else
		board.total.Text = ""
	end
	board.status.Text = status
end

-- Rounds -------------------------------------------------------------------------------------

local function endRound(completed)
	local finished = round
	if not finished then
		return
	end
	round = nil
	for _, connection in ipairs(finished.connections) do
		connection:Disconnect()
	end
	local player = finished.player
	local hits, shot = totalOf(finished.card)
	lastResult = { name = player.DisplayName, card = finished.card, abandoned = not completed }
	RangeState.shooter = nil
	RangeState.stand = nil
	if player.Parent then
		player:SetAttribute(Attributes.RangeStand, nil)
	end
	if prompt then
		prompt.ActionText = settings.BeginText
	end
	Bus.publish(Bus.Topics.RangeRoundChanged, player, false)
	if completed then
		local range = Profiles.get(player).Range
		table.insert(range.Rounds, { hits = hits, shot = shot, day = Clock.day() or 0, hour = Clock.hours() or 0 })
		while #range.Rounds > settings.KeepRounds do
			table.remove(range.Rounds, 1)
		end
		if hits >= range.Best then
			range.Best, range.Out = hits, shot
		end
		Profiles.touch(player)
		print(LOG, string.format("%s shot %d of %d", player.Name, hits, shot))
		Bus.publish(Bus.Topics.RangeRoundFinished, player, hits, finished.card)
	else
		print(LOG, string.format("%s's round ended unfinished at %d of %d", player.Name, hits, shot))
	end
	renderBoard()
end

local function watchCharacter(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local connections = {}
	if humanoid then
		table.insert(
			connections,
			humanoid.Died:Connect(function()
				if round and round.player == player then
					endRound(false)
				end
			end)
		)
	end
	table.insert(
		connections,
		player.CharacterRemoving:Connect(function()
			if round and round.player == player then
				endRound(false)
			end
		end)
	)
	return connections
end

local function startRound(player)
	local card = {}
	for stand = 1, #settings.Sequence do
		card[stand] = {}
	end
	round = {
		player = player,
		stand = 1,
		step = 1,
		card = card,
		busy = false,
		connections = watchCharacter(player),
	}
	lastResult = nil
	RangeState.shooter = player
	RangeState.stand = stands[1]
	player:SetAttribute(Attributes.RangeStand, 1)
	prompt.ActionText = settings.StopText
	Bus.publish(Bus.Topics.RangeRoundChanged, player, true)
	print(LOG, player.Name .. " began a round")
	renderBoard()
end

local function advance()
	round.step = round.step + 1
	if round.step > #settings.Sequence[round.stand] then
		round.step = 1
		round.stand = round.stand + 1
		if round.stand > #settings.Sequence then
			endRound(true)
			return
		end
		RangeState.stand = stands[round.stand]
		round.player:SetAttribute(Attributes.RangeStand, round.stand)
	end
end

local function resolvePresentation(id)
	local presentation = presentations[id]
	presentations[id] = nil
	for _, clayId in ipairs(presentation.order) do
		clayPresentation[clayId] = nil
	end
	local owner = presentation.round
	if round ~= owner or round.presentation ~= id then
		return
	end
	local marks = round.card[round.stand]
	for _, clayId in ipairs(presentation.order) do
		table.insert(marks, presentation.results[clayId] == true)
	end
	round.busy = false
	round.presentation = nil
	advance()
	renderBoard()
end

local function onClayResolved(clayId, hit)
	local id = clayPresentation[clayId]
	local presentation = id and presentations[id]
	if not presentation or presentation.results[clayId] ~= nil then
		return
	end
	presentation.results[clayId] = hit
	presentation.resolved = presentation.resolved + 1
	if presentation.resolved >= presentation.expected and #presentation.order >= presentation.expected then
		resolvePresentation(id)
	end
end

local function onPull(player)
	if not round or round.player ~= player or round.busy then
		return
	end
	if not RangeState.onStand(player.Character, stands[round.stand]) then
		return
	end
	local owner = round
	local houses = settings.Sequence[round.stand][round.step]
	nextPresentationId = nextPresentationId + 1
	local id = nextPresentationId
	presentations[id] = { round = owner, expected = #houses, order = {}, results = {}, resolved = 0 }
	round.busy = true
	round.presentation = id
	renderBoard()
	task.delay(random:NextNumber(settings.PullDelayMin, settings.PullDelayMax), function()
		if round ~= owner or round.presentation ~= id then
			return
		end
		for _, house in ipairs(houses) do
			Bus.publish(Bus.Topics.ClayLaunchRequested, house, id)
		end
	end)
	task.delay(settings.PresentationTimeoutSeconds, function()
		local stale = presentations[id]
		if stale then
			presentations[id] = nil
			for _, clayId in ipairs(stale.order) do
				clayPresentation[clayId] = nil
			end
			if round == owner and round.presentation == id then
				round.busy = false
				round.presentation = nil
				print(LOG, "no bird -- that presentation never came down; call again")
				renderBoard()
			end
		end
	end)
end

local function onInteraction(player, interacted, actionId)
	if actionId ~= ACTION_ID or interacted ~= prompt then
		return
	end
	if round then
		if round.player == player then
			endRound(false)
		else
			print(LOG, string.format("%s asked for the range, but %s is shooting", player.Name, round.player.Name))
		end
		return
	end
	local missing = missingPieces()
	if #missing > 0 then
		print(LOG, "cannot begin a round; waiting for " .. table.concat(missing, ", "))
		return
	end
	startRound(player)
end

-- Claims -------------------------------------------------------------------------------------

local function claimHouse(part)
	local house = part:GetAttribute(Attributes.House)
	if not part:IsA("BasePart") or not Config.Clay.Houses[house] then
		warn(LOG, part:GetFullName() .. " is tagged " .. Tags.TrapHouse .. " but is not a part with House=High or Low")
		return
	end
	RangeState.houses[house] = part
	renderBoard()
end

local function releaseHouse(part)
	for house, claimed in pairs(RangeState.houses) do
		if claimed == part then
			RangeState.houses[house] = nil
		end
	end
	renderBoard()
end

local function claimStand(part)
	local number = part:GetAttribute(Attributes.Stand)
	if not part:IsA("BasePart") or type(number) ~= "number" or number < 1 or number % 1 ~= 0 then
		warn(LOG, part:GetFullName() .. " is tagged " .. Tags.ShootingStand .. " but is not a part with a Stand number")
		return
	end
	stands[number] = part
	renderBoard()
end

local function releaseStand(part)
	for number, claimed in pairs(stands) do
		if claimed == part then
			stands[number] = nil
		end
	end
	if round then
		endRound(false)
	end
	renderBoard()
end

local function claimPost(part)
	if post then
		warn(LOG, "more than one " .. Tags.RangePost .. "; using " .. post:GetFullName())
		return
	end
	if not part:IsA("BasePart") then
		warn(LOG, part:GetFullName() .. " is tagged " .. Tags.RangePost .. " but is not a part")
		return
	end
	post = part
	prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RangePrompt"
	prompt.ObjectText = settings.PostObjectText
	prompt.ActionText = round and settings.StopText or settings.BeginText
	prompt.MaxActivationDistance = settings.PromptDistance
	prompt.HoldDuration = settings.PromptHoldSeconds
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(Attributes.ActionId, ACTION_ID)
	prompt:SetAttribute(Attributes.RequiredRank, settings.RequiredRank)
	prompt.Parent = part
	board = buildBoard(part)
	renderBoard()
end

local function releasePost(part)
	if part ~= post then
		return
	end
	if round then
		endRound(false)
	end
	prompt:Destroy()
	local gui = part:FindFirstChild("RangeScorecard")
	if gui then
		gui:Destroy()
	end
	post, prompt, board = nil, nil, nil
end

local function watchTag(tag, claim, release)
	CollectionService:GetInstanceAddedSignal(tag):Connect(claim)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(release)
	for _, instance in ipairs(CollectionService:GetTagged(tag)) do
		claim(instance)
	end
end

local function checkAbandoned()
	if not round then
		return
	end
	local character = round.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local stand = stands[round.stand]
	local far = not root or not stand or (root.Position - stand.Position).Magnitude > settings.AbandonDistance
	if not far then
		round.farSince = nil
		return
	end
	round.farSince = round.farSince or os.clock()
	if os.clock() - round.farSince > settings.AbandonSeconds then
		print(LOG, round.player.Name .. " walked off the range")
		endRound(false)
	end
end

function SkeetService.start()
	Net.listen("SkeetPull", onPull)
	Net.handle("RangeRecord", function(player)
		local range = Profiles.get(player).Range
		return { rounds = range.Rounds, best = range.Best, out = range.Out }
	end)
	Bus.subscribe(Bus.Topics.InteractionValidated, onInteraction)
	Bus.subscribe(Bus.Topics.ClayLaunched, function(clayId, presentationId)
		local presentation = presentations[presentationId]
		if presentation then
			table.insert(presentation.order, clayId)
			clayPresentation[clayId] = presentationId
		end
	end)
	Bus.subscribe(Bus.Topics.ClayBroken, function(clayId)
		onClayResolved(clayId, true)
	end)
	Bus.subscribe(Bus.Topics.ClayLost, function(clayId)
		onClayResolved(clayId, false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		if round and round.player == player then
			endRound(false)
		end
	end)

	watchTag(Tags.TrapHouse, claimHouse, releaseHouse)
	watchTag(Tags.ShootingStand, claimStand, releaseStand)
	watchTag(Tags.RangePost, claimPost, releasePost)
	local missing = missingPieces()
	if #missing > 0 then
		print(LOG, "waiting for " .. table.concat(missing, ", "))
	end

	task.spawn(function()
		while true do
			task.wait(1)
			checkAbandoned()
		end
	end)
end

return SkeetService
