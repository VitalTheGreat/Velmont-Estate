-- Conversations with the staff (design.md 5.4). Claims the "Converse" prompt that NPCService puts
-- on each member of staff: once InteractionService has validated it, the conversation opens. The
-- staff member stops what they are doing and turns to the player (the Converse task, through
-- StaffState) until it ends, then goes back to their schedule.
--
-- Trees are data (Dialogue). The server chooses every line -- opening, variant, which options
-- are offered -- from what this staff member remembers of the player (Profiles), the one clock,
-- the weather and the player's rank. The client only draws a line and says which option was
-- picked, by number; anything else, or a pick from too far away, ends the conversation.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Access = require(Shared:WaitForChild("Access"))
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local Dialogue = require(Shared:WaitForChild("Dialogue"))
local NPCDefinitions = require(Shared:WaitForChild("NPCDefinitions"))
local Net = require(Shared:WaitForChild("Net"))
local Profiles = require(Shared:WaitForChild("Profiles"))
local StaffState = require(Shared:WaitForChild("StaffState"))

local DialogueService = {}

local LOG = "[DialogueService]"
local ACTION_ID = "Converse"
local settings = Config.Dialogue

local definitions = {} -- [staffId] = NPCDefinitions entry
local sessions = {} -- [player] = { staffId, model, tree, offered = {option, ...}, lastAt }
local busyWith = {} -- [staffId] = player
local random = Random.new()

-- Speech ------------------------------------------------------------------------------------------

local NUMBERS = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve" }

-- "a quarter past six", to the nearest five minutes.
local function spokenTime(hours)
	local minutes = math.floor(hours * 60 / 5 + 0.5) * 5
	local hour = math.floor(minutes / 60) % 24
	local minute = minutes % 60
	local function name(h)
		return NUMBERS[(h + 11) % 12 + 1]
	end
	if minute == 0 then
		if hour == 0 then
			return "midnight"
		elseif hour == 12 then
			return "noon"
		end
		return name(hour) .. " o'clock"
	elseif minute == 15 then
		return "a quarter past " .. name(hour)
	elseif minute == 30 then
		return "half past " .. name(hour)
	elseif minute == 45 then
		return "a quarter to " .. name(hour + 1)
	elseif minute < 30 then
		return minute .. " past " .. name(hour)
	end
	return (60 - minute) .. " to " .. name(hour + 1)
end

local function memoryOf(player, staffId)
	local record = Profiles.get(player)
	local memory = record.Dialogue[staffId]
	if not memory then
		memory = { Times = 0, LastDay = -1 }
		record.Dialogue[staffId] = memory
	end
	return memory
end

local function holds(condition, player, staffId)
	if not condition then
		return true
	end
	local memory = memoryOf(player, staffId)
	if condition.FirstMeeting ~= nil and (memory.Times == 0) ~= condition.FirstMeeting then
		return false
	end
	if condition.SpokenToday ~= nil and (memory.LastDay == Clock.day()) ~= condition.SpokenToday then
		return false
	end
	if condition.Hours and not Clock.within(Clock.hours() or 12, condition.Hours[1], condition.Hours[2]) then
		return false
	end
	if condition.Weather and ReplicatedStorage:GetAttribute(Attributes.Weather) ~= condition.Weather then
		return false
	end
	if condition.Rank and not Access.playerAllows(player, condition.Rank) then
		return false
	end
	if condition.NotRank and Access.playerAllows(player, condition.NotRank) then
		return false
	end
	return true
end

local function pick(text)
	if type(text) == "table" then
		return text[random:NextInteger(1, #text)]
	end
	return text
end

-- The line a node speaks to this player now, with the options they may choose from.
local function render(session, player, nodeName)
	local node = session.tree.Nodes[nodeName]
	if not node then
		warn(LOG, string.format("%s has no dialogue node %s", session.staffId, tostring(nodeName)))
		return nil
	end
	local text = node.Text
	for _, variant in ipairs(node.Variants or {}) do
		if holds(variant.If, player, session.staffId) then
			text = variant.Text
			break
		end
	end
	local definition = definitions[session.staffId]
	text = pick(text) or ""
	text = string.gsub(text, "{time}", spokenTime(Clock.hours() or 12))
	text = string.gsub(text, "{staff}", definition.Name)
	session.offered = {}
	local labels = {}
	for _, option in ipairs(node.Options or {}) do
		if holds(option.If, player, session.staffId) then
			table.insert(session.offered, option)
			table.insert(labels, option.Text)
		end
	end
	return { Speaker = definition.Name, Title = definition.Title, Text = text, Options = labels }
end

-- Sessions ----------------------------------------------------------------------------------------

local function rootOf(model)
	return model and model.Parent and model:FindFirstChild("HumanoidRootPart")
end

local function withinReach(player, session)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local staffRoot = rootOf(session.model)
	return root ~= nil and staffRoot ~= nil and (root.Position - staffRoot.Position).Magnitude <= settings.CloseDistance
end

local function finish(player, tellClient)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	if busyWith[session.staffId] == player then
		busyWith[session.staffId] = nil
		StaffState.conversations[session.staffId] = nil
	end
	if tellClient and player.Parent then
		Net.push("Dialogue", player, false)
	end
end

local function open(player, model)
	local staffId = model:GetAttribute(Attributes.StaffId)
	local tree = staffId and Dialogue.Trees[staffId]
	if not (tree and definitions[staffId]) then
		return
	end
	finish(player, false)
	local other = busyWith[staffId]
	if other and other ~= player and sessions[other] then
		Net.push("Dialogue", player, {
			Speaker = definitions[staffId].Name,
			Title = definitions[staffId].Title,
			Text = "One moment -- I am with someone.",
			Options = {},
		})
		return
	end
	local session = { staffId = staffId, model = model, tree = tree, offered = {}, lastAt = os.clock() }
	local opening
	for _, entry in ipairs(tree.Opening) do
		if holds(entry.If, player, staffId) then
			opening = entry.Node
			break
		end
	end
	local payload = opening and render(session, player, opening)
	if not payload then
		return
	end
	-- Remembered after the opening is chosen, so "first meeting" means this one.
	local memory = memoryOf(player, staffId)
	memory.Times = memory.Times + 1
	memory.LastDay = Clock.day() or 0
	Profiles.touch(player)

	sessions[player] = session
	busyWith[staffId] = player
	StaffState.conversations[staffId] = { Task = "Converse", Partner = player }
	Net.push("Dialogue", player, payload)
end

local function choose(player, index)
	local session = sessions[player]
	if not session then
		return false
	end
	local option = type(index) == "number" and index % 1 == 0 and session.offered[index]
	if not option or not withinReach(player, session) then
		finish(player, false)
		return false
	end
	session.lastAt = os.clock()
	if not option.Next then
		finish(player, false)
		return false
	end
	local payload = render(session, player, option.Next)
	if not payload then
		finish(player, false)
		return false
	end
	return payload
end

function DialogueService.start()
	for _, definition in ipairs(NPCDefinitions.Staff) do
		definitions[definition.Id] = definition
		if not Dialogue.Trees[definition.Id] then
			warn(LOG, definition.Title .. " has no dialogue tree (Dialogue.Trees." .. definition.Id .. ")")
		end
	end
	Net.declarePush("Dialogue")
	Net.handle("DialogueChoose", choose)
	Net.listen("DialogueClose", function(player)
		finish(player, false)
	end)
	Bus.subscribe(Bus.Topics.InteractionValidated, function(player, prompt, actionId)
		if actionId ~= ACTION_ID then
			return
		end
		local model = prompt.Parent and prompt.Parent.Parent
		if model and model:IsA("Model") then
			open(player, model)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		finish(player, false)
	end)
	-- Walking away, leaving it too long, or the staff member being lost ends a conversation.
	task.spawn(function()
		while true do
			task.wait(settings.CheckSeconds)
			local now = os.clock()
			for player, session in pairs(sessions) do
				if not withinReach(player, session) or now - session.lastAt > settings.IdleSeconds then
					finish(player, true)
				end
			end
		end
	end)
	print(LOG, string.format("started -- %d staff with something to say", #NPCDefinitions.Staff))
end

return DialogueService
