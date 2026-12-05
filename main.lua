local hook = require 'hooks'
local Socket = require 'sockets'

local socket = Socket()
local ffi = require 'ffi'
socket:Bind('0.0.0.0', 25565)
socket:Listen()
socket:SetBlocking(false)

---@class ffi.C
local c = ffi.C

hook.Add(socket, 'TestRead', function(operation, clientfd, canSend)
	if operation == "disconnect" then
		print(string.format("Client disconnected (socket is %i), reason is %s", clientfd, canSend) )
	elseif operation == 'read' then
		local buffer = socket:Read(clientfd)

		if not buffer then return false, false end

		if canSend then
			local len = 128
			local mallocedBuffer = c.malloc(len)
			ffi.fill(mallocedBuffer, len, 52)

			ffi.cast('char*', mallocedBuffer)[len - 1] = 54
			buffer:put('...END')
			socket:Write(clientfd, buffer)
			socket:WriteBuffer(clientfd, mallocedBuffer, len)

			return true, true --Although you can use socket:ForceCloseClientSocket
		end
	end
end)

socket:InitPoll()

while true do
	socket:Update()
	---Do data
end

socket:Close()
