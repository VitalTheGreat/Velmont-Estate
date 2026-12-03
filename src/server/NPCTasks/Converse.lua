-- In conversation (DialogueService puts a staff member here through StaffState): stop where they
-- are, nod, and keep turned toward the person speaking to them until the conversation ends and
-- the schedule takes them back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Converse = {}

function Converse.start(ctx)
	ctx.halt()
	ctx.rest("Greet")
	ctx.memory.settleAt = ctx.now() + Config.Dialogue.GreetSeconds
end

function Converse.step(ctx)
	if ctx.memory.settleAt and ctx.now() >= ctx.memory.settleAt then
		ctx.memory.settleAt = nil
		ctx.rest("Idle")
	end
	local partner = ctx.entry.Partner
	local character = partner and partner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		ctx.faceToward(root.Position)
	end
end

function Converse.stop(ctx)
	ctx.rest("Idle")
end

return Converse
