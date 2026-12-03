-- Request/push router. The only shared module allowed to touch remotes. Server handlers register
-- with Net.handle / Net.listen; clients reach them through Net.call / Net.send. Every argument is
-- the server's to validate -- Net itself does not validate, it only routes.
--
-- Only the server creates remotes. A client that created its own copy would hold an instance the
-- server never sees, so clients always wait for the server's. Net.call blocks while it waits (it
-- is a request); Net.on and Net.send never block the caller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(script.Parent:WaitForChild("Config"))

local Net = {}

local FOLDER_NAME = "NetRemotes"
local IS_SERVER = RunService:IsServer()

local function serverFolder()
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	return folder
end

local function serverRemote(name, className)
	local folder = serverFolder()
	local remote = folder:FindFirstChild(name)
	if remote and remote.ClassName ~= className then
		error(string.format("[Net] %s exists as %s, expected %s", name, remote.ClassName, className))
	end
	if not remote then
		remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
	end
	return remote
end

-- Client: wait for the server's remote, warning once if it is slow to appear.
local function clientRemote(name)
	local warnAfter = Config.Net.ClientWaitWarnSeconds
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, warnAfter)
	if not folder then
		warn("[Net] still waiting for ReplicatedStorage." .. FOLDER_NAME)
		folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	end
	local remote = folder:WaitForChild(name, warnAfter)
	if not remote then
		warn("[Net] still waiting for remote " .. name .. " -- has its server service started?")
		remote = folder:WaitForChild(name)
	end
	return remote
end

-- Server: register a handler for a named request. The handler's return value is sent back as
-- the RemoteFunction result.
function Net.handle(name, handler)
	assert(IS_SERVER, "Net.handle must be called from the server")
	local remote = serverRemote(name, "RemoteFunction")
	remote.OnServerInvoke = function(player, ...)
		return handler(player, ...)
	end
end

-- Client: call a named request and wait for the server's result.
function Net.call(name, ...)
	assert(not IS_SERVER, "Net.call must be called from the client")
	return clientRemote(name):InvokeServer(...)
end

-- Server: listen for one-way intent from clients (no reply). For high-rate, fire-and-forget
-- traffic such as head tracking, where a round trip per message would be waste.
function Net.listen(name, handler)
	assert(IS_SERVER, "Net.listen must be called from the server")
	serverRemote(name, "RemoteEvent").OnServerEvent:Connect(handler)
end

-- Client: send one-way intent to the server. Never blocks; a message sent before the server's
-- remote has replicated is dropped, which fire-and-forget traffic tolerates by design.
local sendRemotes = {}
local sendPending = {}
local function lookUpSend(name)
	if not sendRemotes[name] and not sendPending[name] then
		sendPending[name] = true
		task.spawn(function()
			sendRemotes[name] = clientRemote(name)
		end)
	end
end

function Net.send(name, ...)
	assert(not IS_SERVER, "Net.send must be called from the client")
	local remote = sendRemotes[name]
	if remote then
		remote:FireServer(...)
		return
	end
	lookUpSend(name)
end

-- Client: look up a send channel ahead of its first use. For intent that must not be lost (a
-- shot, a call), so its first message does not arrive before the channel is known.
function Net.prepare(name)
	assert(not IS_SERVER, "Net.prepare must be called from the client")
	lookUpSend(name)
end

-- Server: fire a one-way event at a specific player.
function Net.push(name, player, ...)
	assert(IS_SERVER, "Net.push must be called from the server")
	serverRemote(name, "RemoteEvent"):FireClient(player, ...)
end

-- Server: make a push channel exist before its first push, so clients can connect early.
function Net.declarePush(name)
	assert(IS_SERVER, "Net.declarePush must be called from the server")
	serverRemote(name, "RemoteEvent")
end

-- Client: listen for a one-way event from the server. Never blocks the caller.
function Net.on(name, callback)
	assert(not IS_SERVER, "Net.on must be called from the client")
	task.spawn(function()
		clientRemote(name).OnClientEvent:Connect(callback)
	end)
end

return Net
