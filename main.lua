local Socket = require 'sockets'

local socket = Socket()

socket:Bind('0.0.0.0', 25565)
socket:Listen(4096)
socket:SetBlocking(false)



socket:Close()
