local hook = require 'hooks'
local Socket = require 'sockets'
local DT = require 'datatypes'

local socket = Socket()
local ffi = require 'ffi'
socket:Bind('0.0.0.0', 25565)
socket:Listen()
socket:SetBlocking(false)

---@class ffi.C
local c = ffi.C

hook.Add(socket, 'TestRead', function(operation, clientfd, reason)
	if operation == 0 then
		-- print(string.format("Client disconnected (socket is %i), reason is %s", clientfd, reason))
	elseif operation == 1 then
		local buffer = socket:Read(clientfd, 32) -- nil = not ready, false = socket closed by peer

		if not buffer then return end      -- returning true will close the socket.
		socket:Write(clientfd, buffer)
		return false                       --Although you can use socket:ForceCloseClientSocket
	end
end)

socket:InitPoll()

socket:SetTimeout(1000 / 50)

-- while true do
-- 	socket:Update()
-- 	---Do data
-- end

socket:Close()

print('====ENCODE====')
print('boolean', DT.encode.boolean(true), DT.encode.boolean(false))
print('byte', DT.encode.byte(-10), DT.encode.byte(-129), DT.encode.byte(124), DT.encode.byte(130))
print('unsigned byte', DT.encode.unsignedByte(-120), DT.encode.unsignedByte(-129), DT.encode.unsignedByte(124),
	DT.encode.unsignedByte(150))
print('short', DT.encode.short(100), DT.encode.short(-100), DT.encode.short(32760), DT.encode.short(-32760))
print('unsigned short', DT.encode.unsignedShort(100), DT.encode.unsignedShort(-100), DT.encode.unsignedShort(65535),
	DT.encode.unsignedShort(-65535))
print('int', DT.encode.int(123), DT.encode.int(485))
print('long', DT.encode.long(10LL), DT.encode.long(-10LL), DT.encode.long(-9223372036854775808LL))
print('float', DT.encode.float(-1), DT.encode.float(1.000000000001), DT.encode.float(1), DT.encode.float(1.3))
print('double', DT.encode.double(-1), DT.encode.double(1.000000000001), DT.encode.double(1), DT.encode.double(1.3))

local function tobytes(buffer)
	local str = buffer:tostring()

	return string.byte(str, 1, #str)
end

print('VarInt (0)', tobytes(DT.encode.varInt(0)))
print('VarInt (1)', tobytes(DT.encode.varInt(1)))
print('VarInt (2)', tobytes(DT.encode.varInt(2)))
print('VarInt (127)', tobytes(DT.encode.varInt(127)))
print('VarInt (128)', tobytes(DT.encode.varInt(128)))
print('VarInt (255)', tobytes(DT.encode.varInt(255)))
print('VarInt (25565)', tobytes(DT.encode.varInt(25565)))
print('VarInt (-1)', tobytes(DT.encode.varInt(-1)))
print('VarInt (-2147483648)', tobytes(DT.encode.varInt(-2147483648)))

print('VarLong (1)', tobytes(DT.encode.varLong(1LL)))
print('VarLong (128)', tobytes(DT.encode.varLong(128LL)))
print('VarLong (25565)', tobytes(DT.encode.varLong(25565LL)))
print('VarLong (-1)', tobytes(DT.encode.varLong(-1LL)))
print('VarLong (-2147483648)', tobytes(DT.encode.varLong(-2147483648LL)))

print('String (ILoveMinecraft!)', DT.encode.string('ILoveMinecraft'), tobytes(DT.encode.string('ILoveMinecraft')))

print('====DECODE====')
print('boolean', DT.decode.boolean(DT.encode.boolean(false)), DT.decode.boolean(DT.encode.boolean(true)))
print('byte', DT.decode.byte(DT.encode.byte(12)), DT.decode.byte(DT.encode.byte(-40)))
print('unsigned byte', DT.decode.unsignedByte(DT.encode.unsignedByte(240)),
	DT.decode.unsignedByte(DT.encode.unsignedByte(40)))
print('short', DT.decode.short(DT.encode.short(-1000)), DT.decode.short(DT.encode.short(2048)))
print('unsigned short', DT.decode.unsignedShort(DT.encode.unsignedShort(65000)),
	DT.decode.unsignedShort(DT.encode.short(4096)))
print('int', DT.decode.int(DT.encode.int(-1000000)), DT.decode.int(DT.encode.int(2000000)))
print('long', DT.decode.long(DT.encode.long(-8000000000LL)), DT.decode.long(DT.encode.long(10000000000LL)))
print('float', DT.decode.float(DT.encode.float(-10.5)), DT.decode.float(DT.encode.float(20.002)))
print('double', DT.decode.double(DT.encode.double(-10.5)), DT.decode.double(DT.encode.double(20.002)))
print('VarInt(25565, -1)', DT.decode.varInt(DT.encode.varInt(25565)), DT.decode.varInt(DT.encode.varInt(-1)))
print('VarLong(25565, -1)', DT.decode.varLong(DT.encode.varLong(25565LL)), DT.decode.varLong(DT.encode.varLong(-1LL)))
print('String (ILoveMinecraft!)', DT.decode.string(DT.encode.string('ILoveMinecraft!')))
print('StringAsBuffer (ILoveMinecraft!)', DT.decode.stringAsBuffer(DT.encode.string('ILoveMinecraft!')))
