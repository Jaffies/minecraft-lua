local Socket = require 'sockets'

local socket = Socket()

socket:Bind('0.0.0.0', 25565)
socket:Listen(4096)
socket:SetBlocking(true)

local csock = socket:Accept()

local ffi = require('ffi')
local buffer = ffi.new('char[256]')

socket:Recv(csock, buffer, ffi.sizeof(buffer) or 0, 0)

socket:Send(csock, buffer, ffi.sizeof(buffer) or 0, 0)

socket:Close()
