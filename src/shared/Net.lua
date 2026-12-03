-- Request/push router. The only shared module allowed to touch `game`. Server handlers register
-- with Net.handle; clients call through Net.call. Every argument is the server's to validate --
-- Net itself does not validate, it only routes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

local FOLDER_NAME = "NetRemotes"

local function getFolder()
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	return folder
end

local function getRemote(name, className)
	local folder = getFolder()
	local remote = folder:FindFirstChild(name)
	if not remote then
		remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
	end
	return remote
end

-- Server: register a handler for a named request. Returns nothing to the caller directly --
-- the handler's return value is sent back as the RemoteFunction result.
function Net.handle(name, handler)
	assert(RunService:IsServer(), "Net.handle must be called from the server")
	local remote = getRemote(name, "RemoteFunction")
	remote.OnServerInvoke = function(player, ...)
		return handler(player, ...)
	end
end

-- Client: call a named request and wait for the server's result.
function Net.call(name, ...)
	assert(RunService:IsClient(), "Net.call must be called from the client")
	local remote = getRemote(name, "RemoteFunction")
	return remote:InvokeServer(...)
end

-- Server: fire a one-way event at a specific player.
function Net.push(name, player, ...)
	assert(RunService:IsServer(), "Net.push must be called from the server")
	local remote = getRemote(name, "RemoteEvent")
	remote:FireClient(player, ...)
end

-- Client: listen for a one-way event from the server.
function Net.on(name, callback)
	assert(RunService:IsClient(), "Net.on must be called from the client")
	local remote = getRemote(name, "RemoteEvent")
	remote.OnClientEvent:Connect(callback)
end

return Net
