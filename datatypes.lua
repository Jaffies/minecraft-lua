local ffi = require 'ffi'
local stringBuffer = require 'string.buffer'

---@class ffi.C
---@field htons fun(hostshort : INT) : INT
---@field htonl fun(hostlong : INT) : INT
---@field stdc_leading_zeros_ui fun(value : INT) : INT
---@field stdc_leading_zeros_ul fun(value : INT) : INT

ffi.cdef([[
	uint32_t htonl(uint32_t hostlong);
	uint16_t htons(uint16_t hostshort);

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

---@class DT.encode # encodes almost anything to unsigned int / unsigned long long with network order
local encode = DT.encode
---@class DT.decode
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
	return c.htons(short < 0 and 65536 - bit.band(-short, 0x7fff) or bit.band(short, 0x7fff))
end

---@param int INT
---@return integer
function encode.int(int)
	---@diagnostic disable-next-line: return-type-mismatch
	return c.htonl(int)
end

---@param x INT
---@return ffi.cdata*
encode.long = le and function(x)
	---@diagnostic disable-next-line: cast-type-mismatch
	---@cast x integer
	return bit.bor(bit.rshift(bit.band((x), 0xff00000000000000ull), 56)
	, bit.rshift(bit.band((x), 0x00ff000000000000ull), 40)
	, bit.rshift(bit.band((x), 0x0000ff0000000000ull), 24)
	, bit.rshift(bit.band((x), 0x000000ff00000000ull), 8)
	, bit.lshift(bit.band((x), 0x00000000ff000000ull), 8)
	, bit.lshift(bit.band((x), 0x0000000000ff0000ull), 24)
	, bit.lshift(bit.band((x), 0x000000000000ff00ull), 40)
	, bit.lshift(bit.band((x), 0x00000000000000ffull), 56)) --[[@as ffi.cdata*]]
	---@param x ffi.cdata*
	---@return ffi.cdata*
end or function(x) return x end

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
	return encode.long(int64[0])
end

---@param int INT
---@return string.buffer
function encode.varInt(int)
	---@diagnostic disable-next-line: assign-type-mismatch
	---@cast int integer

	if not le then
		int = bit.bor(
			bit.band(bit.lshift(int, 24), 0xff000000),
			bit.band(bit.lshift(int, 8), 0x00ff0000),
			bit.band(bit.rshift(int, 8), 0x0000ff00),
			bit.band(bit.rshift(int, 24), 0x000000ff)
		);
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
	local unsignedLong = ffi.cast('uint64_t', long) --[[@as integer]]

	---@diagnostic disable-next-line: param-type-mismatch
	local length = math.ceil(math.max(64 - c.stdc_leading_zeros_ul(unsignedLong), 1) / 7)

	local buff = stringBuffer.new()
	local ref = buff:reserve(10)

	for i = 0, length - 2 do
		ref[i] = bit.bor(bit.band(unsignedLong, 0x7f), 0x80)

		unsignedLong = bit.rshift(unsignedLong, 7)
	end

	ref[length - 1] = unsignedLong
	buff:commit(length)

	return buff
end

---@param buffer string.buffer | string
function encode.string(buffer)
	local newBuffer = encode.varInt(#buffer)
	newBuffer:put(buffer)

	return newBuffer
end

return DT
