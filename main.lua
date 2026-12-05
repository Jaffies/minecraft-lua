local hook = require 'hooks'
local Socket = require 'sockets'

local socket = Socket()
local ffi = require 'ffi'
socket:Bind('0.0.0.0', 25565)
socket:Listen()
socket:SetBlocking(false)

---@class ffi.C
local c = ffi.C

hook.Add(socket, 'TestRead', function(operation, clientfd, reason)
	if operation == "disconnect" then
		print(string.format("Client disconnected (socket is %i), reason is %s", clientfd, reason))
	elseif operation == 'read' then
		local buffer = socket:ReadQueue(clientfd, 10) -- nil = not ready, false = socket closed by peer

		if not buffer then return buffer == false end -- returning true will close the socket.

		local str = buffer:tostring()
		print('I got buffer of size', #buffer)
		print(buffer)

		socket:FinishReadQueue(buffer)
		return false --Although you can use socket:ForceCloseClientSocket
	end
end)

socket:InitPoll()

while true do
	socket:Update()
	---Do data
end

socket:Close()
