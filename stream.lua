local ffi = require 'ffi'
local stringBuffer = require 'string.buffer'
local dt = require 'datatypes'

local decode = dt.decode
local encode = dt.encode

---@class Stream
---@field buffer string.buffer
local STREAM = {}
STREAM.__index = {}

---@param len integer
---@return ffi.cdata*
function STREAM:Read(len)
	local ref, length = self.buffer:ref()
	self.buffer:skip(len)

	if length < len then
		---@diagnostic disable-next-line: return-type-mismatch
		return error('STREAM:Read out of bound')
	end

	return ref
end

---@param len integer
function STREAM:Reserve(len)
	local ref = self.buffer:reserve(len)

	return ref
end

---@param data string.buffer | string
function STREAM:Put(data)
	self.buffer:put(data)
end

---@param len integer
function STREAM:Get(len)
	return self.buffer:get(len)
end

---@param buff POINTER
---@param length integer
function STREAM:WriteBuffer(buff, length)
	self.buffer:putcdata(buff --[[@as ffi.cdata*]], length)
end

---@param len integer
function STREAM:Commit(len)
	self.buffer:commit(len)
end

function STREAM:ReadBool()
	local ref = self:Read(1)
	return decode.boolean(ref[0])
end

function STREAM:ReadByte()
	local ref = self:Read(1)
	return decode.byte(ref[0])
end

function STREAM:ReadUnsignedByte()
	local ref = self:Read(1)
	return decode.unsignedByte(ref[0])
end

function STREAM:ReadShort()
	local ref = self:Read(2)
	return decode.short(ffi.cast('uint16_t*', ref)[0])
end

function STREAM:ReadUnsignedShort()
	local ref = self:Read(2)
	return decode.unsignedShort(ffi.cast('uint16_t*', ref)[0])
end

function STREAM:ReadInt()
	local ref = self:Read(4)
	return decode.int(ffi.cast('uint32_t*', ref)[0])
end

function STREAM:ReadLong()
	local ref = self:Read(8)
	return decode.long(ffi.cast('uint64_t*', ref)[0])
end

function STREAM:ReadFloat()
	local ref = self:Read(4)
	return decode.float(ffi.cast('uint32_t*', ref)[0])
end

function STREAM:ReadDouble()
	local ref = self:Read(8)
	return decode.double(ffi.cast('uint64_t*', ref)[0])
end

function STREAM:ReadVarInt()
	return decode.varInt(self.buffer, true)
end

function STREAM:ReadVarLong()
	return decode.varLong(self.buffer, true)
end

function STREAM:ReadString()
	return decode.string(self.buffer, true)
end

function STREAM:ReadStringAsBuffer()
	return decode.stringAsBuffer(self.buffer, true)
end

---@param bool boolean
function STREAM:WriteBool(bool)
	local ref = self:Reserve(1)

	ref[0] = encode.boolean(bool)

	self:Commit(1)
end

---@param byte INT
function STREAM:WriteByte(byte)
	local ref = self:Reserve(1)

	ref[0] = encode.byte(byte)

	self:Commit(1)
end

---@param byte INT
function STREAM:WriteUnsignedByte(byte)
	local ref = self:Reserve(1)

	ref[0] = encode.unsignedByte(byte)

	self:Commit(1)
end

---@param short INT
function STREAM:WriteShort(short)
	local ref = self:Reserve(2)

	ffi.cast('uint16_t*', ref)[0] = encode.short(short)

	self:Commit(2)
end

---@param short INT
function STREAM:WriteUnsignedShort(short)
	local ref = self:Reserve(2)

	ffi.cast('uint16_t*', ref)[0] = encode.unsignedShort(short)

	self:Commit(2)
end

---@param int INT
function STREAM:WriteInt(int)
	local ref = self:Reserve(4)

	ffi.cast('uint32_t*', ref)[0] = encode.int(int)

	self:Commit(4)
end

---@param long ffi.cdata*
function STREAM:WriteLong(long)
	local ref = self:Reserve(8)

	ffi.cast('uint64_t*', ref)[0] = encode.long(long)

	self:Commit(8)
end

---@param float INT
function STREAM:WriteFloat(float)
	local ref = self:Reserve(4)

	ffi.cast('uint32_t*', ref)[0] = encode.float(float --[[@as number]])

	self:Commit(4)
end

---@param double number
function STREAM:WriteDouble(double)
	local ref = self:Reserve(8)

	ffi.cast('uint64_t*', ref)[0] = encode.double(double)

	self:Commit(8)
end

---@param varInt integer
function STREAM:WriteVarInt(varInt)
	local buff = encode.varInt(varInt)

	self:Put(buff)
end

---@param varLong integer
function STREAM:WriteVarLong(varLong)
	local buff = encode.varLong(varLong)

	self:Put(buff)
end

---@param str string | string.buffer
function STREAM:WriteString(str)
	local buff = encode.string(str)
	self:Put(buff)
end

---@param buffer string.buffer
---@return Stream
function Stream(buffer)
	return setmetatable({
		buffer = buffer
	}, STREAM)
end

return Stream
