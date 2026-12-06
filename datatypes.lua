local ffi = require 'ffi'
local stringBuffer = require 'string.buffer'

---@class ffi.C
---@field htons fun(hostshort : INT) : INT
---@field htonl fun(hostlong : INT) : INT
---@field ntohs fun(netshort : INT) : INT
---@field ntohl fun(netlong : INT) : INT
---@field stdc_leading_zeros_ui fun(value : INT) : INT
---@field stdc_leading_zeros_ul fun(value : INT) : INT

ffi.cdef([[
	uint32_t htonl(uint32_t hostlong);
	uint16_t htons(uint16_t hostshort);
	uint32_t ntohl(uint32_t netlong);
	uint16_t ntohs(uint16_t netshort);

	unsigned int stdc_leading_zeros_ui( unsigned int value );
	unsigned int stdc_leading_zeros_ul( unsigned long int value );
]])

---@class ffi.C
local c = ffi.C

local bit = bit

---@class DT
---@field encode DT.encode
---@field decode DT.decode
local DT = {
	encode = {},
	decode = {}
}

local le = ffi.abi('le')

---@class DT.encode # encodes almost anything to unsigned byte / unsigned short / unsigned int / unsigned long int with network order
local encode = DT.encode
---@class DT.decode # decodes unsigned byte / unsigned short / unsigned int / unsigned long int from network order to normal values
local decode = DT.decode
---@param bool boolean
function encode.boolean(bool)
	return bool and 1 or 0
end

---@param byte INT
---@return integer
function encode.unsignedByte(byte)
	---@diagnostic disable-next-line: param-type-mismatch
	return bit.band(byte, 0xff)
end

---@param byte INT
---@return integer
function encode.byte(byte)
	---@diagnostic disable-next-line: param-type-mismatch
	return byte < 0 and 256 - bit.band(-byte, 0xff) or bit.band(byte, 0x7f)
end

---@param short INT
---@return integer
function encode.unsignedShort(short)
	return c.htons(short) --[[@as integer]]
end

---@param short INT
---@return integer
function encode.short(short)
	---@diagnostic disable-next-line: return-type-mismatch
	return c.htons(short < 0 and 65536 - bit.band(-short, 0x7fff) or bit.band(short --[[@as integer]], 0x7fff))
end

---@param int INT
---@return integer
function encode.int(int)
	---@diagnostic disable-next-line: return-type-mismatch
	return c.htonl(int)
end

local function byteSwap64(x)
	return bit.bor(bit.rshift(bit.band(x, 0xff00000000000000ull), 56)
	, bit.rshift(bit.band(x, 0x00ff000000000000ull), 40)
	, bit.rshift(bit.band(x, 0x0000ff0000000000ull), 24)
	, bit.rshift(bit.band(x, 0x000000ff00000000ull), 8)
	, bit.lshift(bit.band(x, 0x00000000ff000000ull), 8)
	, bit.lshift(bit.band(x, 0x0000000000ff0000ull), 24)
	, bit.lshift(bit.band(x, 0x000000000000ff00ull), 40)
	, bit.lshift(bit.band(x, 0x00000000000000ffull), 56))
end

local function byteSwap32(x)
	return bit.bor(
		bit.band(bit.lshift(x, 24), 0xff000000),
		bit.band(bit.lshift(x, 8), 0x00ff0000),
		bit.band(bit.rshift(x, 8), 0x0000ff00),
		bit.band(bit.rshift(x, 24), 0x000000ff)
	);
end

---@param x INT
---@return ffi.cdata*
encode.long = le and byteSwap64 or function(x) return x --[[@as ffi.cdata*]] end

---@param float number
---@return integer
function encode.float(float)
	local float32 = ffi.new('float[1]', float)
	---@diagnostic disable-next-line: return-type-mismatch
	return c.htonl(ffi.cast('uint32_t*', float32)[0])
end

---@param double number
---@return ffi.cdata*
function encode.double(double)
	local int64 = ffi.new('uint64_t[1]')
	ffi.cast('double*', int64)[0] = double
	return encode.long(int64[0]) --[[@as ffi.cdata*]]
end

---@param int INT
---@return string.buffer
function encode.varInt(int)
	---@diagnostic disable-next-line: assign-type-mismatch
	---@cast int integer

	if not le then
		int = byteSwap32(int)
	end

	local length = math.ceil(math.max(32 - c.stdc_leading_zeros_ui(int), 1) / 7)
	local buff = stringBuffer.new()
	local ref = buff:reserve(length)

	for i = 0, length - 2 do
		ref[i] = bit.bor(bit.band(int, 0x7f), 0x80)

		int = bit.rshift(int, 7)
		i = i + 1
	end

	ref[length - 1] = int
	buff:commit(length)

	return buff
end

---@param long INT
---@return string.buffer
function encode.varLong(long)
	if not le then
		long = byteSwap64(long)
	end

	---@diagnostic disable-next-line: param-type-mismatch
	local length = math.ceil(math.max(64 - c.stdc_leading_zeros_ul(long), 1) / 7)

	local buff = stringBuffer.new()
	local ref = buff:reserve(10)

	for i = 0, length - 2 do
		ref[i] = bit.bor(bit.band(long --[[@as integer]], 0x7fLL), 0x80LL)

		long = bit.rshift(long, 7LL)
	end

	ref[length - 1] = long
	buff:commit(length)

	return buff
end

---@param buffer string.buffer | string
function encode.string(buffer)
	local newBuffer = encode.varInt(#buffer)
	newBuffer:put(buffer)

	return newBuffer
end

---@param byte INT
---@return boolean
function decode.boolean(byte)
	return byte == 1
end

---@param byte INT
---@return integer
function decode.byte(byte)
	---@diagnostic disable-next-line: return-type-mismatch
	return byte > 128 and -256 + byte or byte
end

---@param byte INT
---@return integer
function decode.unsignedByte(byte)
	---@diagnostic disable-next-line: return-type-mismatch
	return byte
end

---@param short INT
---@return integer
function decode.unsignedShort(short)
	---@diagnostic disable-next-line: return-type-mismatch
	return c.ntohs(short)
end

---@param short INT
---@return integer
function decode.short(short)
	short = decode.unsignedShort(short)

	return short > 32768 and -65536 + short or short
end

---@param int INT
---@return integer
function decode.int(int)
	return bit.tobit(c.htonl(int) --[[@as integer]])
end

decode.long = le and function(x) return ffi.cast('int64_t', byteSwap64(x)) end or function(x) return x end

---@param float INT
function decode.float(float)
	local uint32 = ffi.new('uint32_t[1]', c.htonl(float))

	return ffi.cast('float*', uint32)[0]
end

---@param double ffi.cdata*
function decode.double(double)
	local uint64 = ffi.new('uint64_t[1]', le and byteSwap64(double) or double)

	return ffi.cast('double* ', uint64)[0]
end

local string = string

local function isstring(str) return getmetatable(str) == string end

---@param buffer string.buffer | string
---@param skip boolean?
function decode.varInt(buffer, skip)
	if isstring(buffer) then
		local newBuffer = stringBuffer.new()
		newBuffer:set(buffer)
		buffer = newBuffer
	end

	---@cast buffer string.buffer
	local ref = buffer:ref()

	local int = 0
	for i = 0, 4 do
		int = bit.bor(int, bit.lshift(bit.band(ref[i], 0x7f), 7 * i))

		if bit.band(ref[i], 0x80) == 0 then
			if skip then
				buffer:skip(i + 1)
			end
			return int
		end
	end

	if skip then
		buffer:skip(5)
	end

	return int
end

---@param buffer string.buffer | string
---@param skip boolean?
function decode.varLong(buffer, skip)
	if isstring(buffer) then
		local newBuffer = stringBuffer.new()
		newBuffer:set(buffer)
		buffer = newBuffer
	end

	---@cast buffer string.buffer
	local ref = buffer:ref()

	local int = 0LL
	for i = 0, 9 do
		int = bit.bor(int, bit.lshift(bit.band(ref[i], 0x7fLL), 7 * i))

		if bit.band(ref[i], 0x80LL) == 0 then
			if skip then
				buffer:skip(i + 1)
			end
			return int
		end
	end

	if skip then
		buffer:skip(10)
	end

	return int
end

---@param buffer string.buffer | string
---@param skip boolean?
function decode.string(buffer, skip)
	if isstring(buffer) then
		local newBuffer = stringBuffer.new()
		newBuffer:set(buffer)
		buffer = newBuffer
	end

	---@cast buffer string.buffer
	if not skip then
		local newBuffer = stringBuffer.new()
		newBuffer:set(buffer:ref())
		buffer = newBuffer
	end

	local length = decode.varInt(buffer, true)

	return buffer:get(length)
end

---In case we want C buffer, not lua string (Creating lua string is heavy)
---@param buffer string.buffer | string
---@param skip boolean?
function decode.stringAsBuffer(buffer, skip)
	if isstring(buffer) then
		local newBuffer = stringBuffer.new()
		newBuffer:set(buffer)
		buffer = newBuffer
	end

	---@cast buffer string.buffer
	if not skip then
		local newBuffer = stringBuffer.new()
		newBuffer:set(buffer:ref())
		buffer = newBuffer
	end

	local length = decode.varInt(buffer, true)

	local ref = buffer:ref()
	buffer:skip(length)

	local retBuffer = ffi.new('char[?]', length)
	ffi.copy(retBuffer, ref, length)
	return retBuffer
end

return DT
