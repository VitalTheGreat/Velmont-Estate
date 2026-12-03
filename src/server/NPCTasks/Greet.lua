-- Keep station at the entry's place and greet whoever comes within reach: turn to them, bow or
-- wave, then return to station. The same person is not greeted again until the cooldown has
-- passed, even if the task restarts, so walking in and out of the hall is not met every time.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Greet = {}

local settings = Config.NPC
local greetedAt = {} -- [staffId] = { [player] = os.clock() }, weak keys

local function history(staffId)
	local list = greetedAt[staffId]
	if not list then
		list = setmetatable({}, { __mode = "k" })
		greetedAt[staffId] = list
	end
	return list
end

function Greet.start(ctx)
	ctx.rest("Idle")
	ctx.goToPlace(ctx.entry.Place)
end

function Greet.step(ctx)
	if not ctx.arrived() then
		return
	end
	local memory = ctx.memory
	local now = ctx.now()
	if memory.greeting then
		local character = memory.greeting.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if now >= memory.greetUntil or not root then
			memory.greeting = nil
			ctx.rest("Idle")
			ctx.faceStation()
		else
			ctx.faceToward(root.Position)
		end
		return
	end
	if not memory.settled then
		memory.settled = true
		ctx.faceStation()
	end
	local greeted = history(ctx.id)
	for _, player in ipairs(ctx.playersWithin(settings.GreetRadius)) do
		local last = greeted[player]
		if not last or now - last >= settings.GreetCooldownSeconds then
			greeted[player] = now
			memory.greeting = player
			memory.greetUntil = now + settings.GreetSeconds
			ctx.rest("Greet")
			return
		end
	end
end

function Greet.stop(ctx)
	ctx.memory.greeting = nil
end

return Greet
