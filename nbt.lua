local ffi = require 'ffi'
require 'malloc'

---@class ffi.C
local c = ffi.C

ffi.cdef([[
	struct nbt_end {};

	struct nbt_byte {
		int8_t data;
	};

	struct nbt_short {
		int16_t data;
	};

	struct nbt_int {
		int32_t data;
	};

	struct nbt_long {
		int64_t data;
	};

	struct nbt_float {
		float data;
	};

	struct nbt_double {
		double data;
	};

	struct nbt_bytearray {
		char* buffer;
		int32_t length;
	};

	struct nbt_string {
		char* buffer;
		uint8_t length;
	};

	struct nbt_intarray {
		int32_t* data;
		int32_t length;
	};

	struct nbt_longarray {
		int64_t* data;
		int32_t length;
	};
]])

---@class NBT
local NBT = {}

---@alias NamedTag
---| NBT_END
---| NBT_BYTE
---| NBT_SHORT
---| NBT_INT
---| NBT_LONG
---| NBT_FLOAT
---| NBT_DOUBLE
---| NBT_BYTEARRAY
---| NBT_STRING
---| NBT_LIST
---| NBT_COMPOUND
---| NBT_INTARRAY
---| NBT_LONGARRAY

---@class NBT_END
local NBT_END = {}
NBT_END.__index = NBT_END
NBT_END.id = 0

---@param stream Stream
function NBT_END:Encode(stream) end

---
---@param stream Stream
function NBT_END:Decode(stream) end

local End = ffi.metatype('struct nbt_end', NBT_END)

---@class NBT_BYTE
---@field data INT
local NBT_BYTE = {}
NBT_BYTE.__index = NBT_BYTE
NBT_BYTE.id = 1

---@param stream Stream
function NBT_BYTE:Encode(stream)
	stream:WriteByte(self.data)
end

---
---@param stream Stream
function NBT_BYTE:Decode(stream)
	self.data = stream:ReadByte()
end

local Byte = ffi.metatype('struct nbt_byte', NBT_BYTE)

---@class NBT_SHORT
---@field data INT
local NBT_SHORT = {}
NBT_SHORT.__index = NBT_SHORT
NBT_SHORT.id = 2

---@param stream Stream
function NBT_SHORT:Encode(stream)
	stream:WriteShort(self.data)
end

---@param stream Stream
function NBT_SHORT:Decode(stream)
	self.data = stream:ReadShort()
end

local Short = ffi.metatype('struct nbt_short', NBT_SHORT)

---@class NBT_INT
---@field data INT
local NBT_INT = {}
NBT_INT.__index = NBT_INT
NBT_INT.id = 3

---@param stream Stream
function NBT_INT:Encode(stream)
	stream:WriteInt(self.data)
end

---@param stream Stream
function NBT_INT:Decode(stream)
	self.data = stream:ReadInt()
end

local Int = ffi.metatype('struct nbt_int', NBT_INT)

---@class NBT_LONG
---@field data ffi.cdata*
local NBT_LONG = {}
NBT_LONG.__index = NBT_LONG
NBT_LONG.id = 4

---@param stream Stream
function NBT_LONG:Encode(stream)
	stream:WriteLong(self.data)
end

---@param stream Stream
function NBT_LONG:Decode(stream)
	self.data = stream:ReadLong()
end

local Long = ffi.metatype('struct nbt_long', NBT_LONG)

---@class NBT_FLOAT
---@field data FLOAT
local NBT_FLOAT = {}
NBT_FLOAT.__index = NBT_FLOAT
NBT_FLOAT.id = 5

---@param stream Stream
function NBT_FLOAT:Encode(stream)
	stream:WriteFloat(self.data)
end

---@param stream Stream
function NBT_FLOAT:Decode(stream)
	self.data = stream:ReadFloat()
end

local Float = ffi.metatype('struct nbt_float', NBT_FLOAT)

---@class NBT_DOUBLE
---@field data FLOAT
local NBT_DOUBLE = {}
NBT_DOUBLE.__index = NBT_DOUBLE
NBT_DOUBLE.id = 6

---@param stream Stream
function NBT_DOUBLE:Encode(stream)
	stream:WriteDouble(self.data --[[@as number]])
end

---@param stream Stream
function NBT_DOUBLE:Decode(stream)
	self.data = stream:ReadDouble()
end

local Double = ffi.metatype('struct nbt_double', NBT_DOUBLE)

---@class NBT_BYTEARRAY
---@field data POINTER
---@field length INT
local NBT_BYTEARRAY = {}
NBT_BYTEARRAY.__index = NBT_BYTEARRAY
NBT_BYTEARRAY.id = 7

NBT_BYTEARRAY.__new = function(ctype)
	local type = ffi.new(ctype)

	ffi.gc(type, NBT_BYTEARRAY.Free)

	return type
end

---@param stream Stream
function NBT_BYTEARRAY:Encode(stream)
	stream:WriteInt(self.length --[[@as number]])
	stream:WriteBuffer(self.data, self.length --[[@as integer]])
end

---@param stream Stream
function NBT_BYTEARRAY:Decode(stream)
	self.length = stream:ReadInt()

	local ref = stream:Read(self.length --[[@as integer]])
	self.data = c.malloc(self.length)

	ffi.copy(self.data, ref, self.length --[[@as integer]])
end

function NBT_BYTEARRAY:Free()
	if self.data ~= nil then
		c.free(self.data)
	end
end

local ByteArray = ffi.metatype('struct nbt_bytearray', NBT_BYTEARRAY)

---@class NBT_STRING
---@field data POINTER
---@field length INT
local NBT_STRING = {}
NBT_STRING.__index = NBT_STRING
NBT_STRING.__new = NBT_BYTEARRAY.__new
NBT_STRING.id = 8

---@param stream Stream
function NBT_STRING:Encode(stream)
	stream:WriteUnsignedShort(self.length --[[@as integer]])
	stream:WriteBuffer(self.data, self.length --[[@as integer]])
end

---@param stream Stream
function NBT_STRING:Decode(stream)
	self.length = stream:ReadUnsignedShort()

	local ref = stream:Read(self.length --[[@as integer]])
	self.data = c.malloc(self.length)

	ffi.copy(self.data, ref, self.length --[[@as integer]])
	---This is ACTUALLY fucked up, cuz its modified utf8, not the original one.
	---TODO: If it crashes, etc - just convert it to the regular one
end

NBT_STRING.Free = NBT_BYTEARRAY.Free

local String = ffi.metatype('struct nbt_string', NBT_STRING)

---@class NBT_LIST
---@field data NamedTag[]
---@field length INT
---@field type INT
local NBT_LIST = {}
NBT_LIST.__index = NBT_LIST
NBT_LIST.id = 9

---@param stream Stream
function NBT_LIST:Encode(stream)
	stream:WriteUnsignedByte(self.length < 0 and 1 or self.type)
	stream:WriteInt(self.length)

	for i = 0, self.length - 1 do
		local tag = self.data[i]
		tag:Encode(stream)
	end
end

---@param stream Stream
function NBT_LIST:Decode(stream)
	self.type = stream:ReadUnsignedByte()
	self.length = stream:ReadInt()

	if not NBT.Types[self.type] then
		return error('NBT_LIST invalid type')
	end

	---@type NamedTag
	---@diagnostic disable-next-line: assign-type-mismatch
	local tag = NBT.Types[self.type]

	for i = 0, self.length - 1 do
		self.data[i] = tag()
		self.data[i]:Decode(stream)
	end
end

local function List()
	return setmetatable({ data = {}, length = 0, type = 0 }, NBT_LIST)
end

---@class NBT_COMPOUND
---@field data table<string, NamedTag>
local NBT_COMPOUND = {}

NBT_COMPOUND.__index = NBT_COMPOUND
NBT_COMPOUND.id = 10

---@param stream Stream
function NBT_COMPOUND:Encode(stream)
	for k, v in pairs(self.data) do
		stream:WriteUnsignedByte(v.type)

		local len = #k

		stream:WriteUnsignedShort(len)
		stream:Put(k)

		v:Encode(stream)
	end

	stream:WriteUnsignedByte(0)
end

---@param stream Stream
function NBT_COMPOUND:Decode(stream)
	local type = stream:ReadUnsignedByte()

	while type ~= 0 do
		local len = stream:ReadUnsignedByte()
		local str = stream:Get(len)

		if not NBT.Types[type] then
			error('NBT tag type is incorrect')
		end

		---@type NamedTag
		---@diagnostic disable-next-line: assign-type-mismatch
		local tag = NBT.Types[type]()
		tag:Decode(stream)

		self.data[str] = tag

		type = stream:ReadUnsignedByte()
	end
end

local function Compound()
	return setmetatable({
		data = {}
	}, NBT_COMPOUND)
end

---@class NBT_INTARRAY
---@field data POINTER
---@field length INT
local NBT_INTARRAY = {}
NBT_INTARRAY.__index = NBT_INTARRAY
NBT_INTARRAY.__new = NBT_BYTEARRAY.__new
NBT_INTARRAY.id = 11

---@param stream Stream
function NBT_INTARRAY:Encode(stream)
	stream:WriteInt(self.length --[[@as integer]])
	stream:WriteBuffer(self.data, self.length * 4 --[[@as integer]])
end

---@param stream Stream
function NBT_INTARRAY:Decode(stream)
	self.length = stream:ReadInt()

	local ref = stream:Read(self.length * 4 --[[@as integer]])
	self.data = c.malloc(self.length * 4)

	ffi.copy(self.data, ref, self.length --[[@as integer]])
end

NBT_INTARRAY.Free = NBT_BYTEARRAY.Free

local IntArray = ffi.metatype('struct nbt_intarray', NBT_INTARRAY)

---@class NBT_LONGARRAY
---@field data POINTER
---@field length INT
local NBT_LONGARRAY = {}
NBT_LONGARRAY.__index = NBT_LONGARRAY
NBT_LONGARRAY.__new = NBT_BYTEARRAY.__new
NBT_LONGARRAY.id = 12

---@param stream Stream
function NBT_LONGARRAY:Encode(stream)
	stream:WriteInt(self.length --[[@as integer]])
	stream:WriteBuffer(self.data, self.length * 8 --[[@as integer]])
end

---@param stream Stream
function NBT_LONGARRAY:Decode(stream)
	self.length = stream:ReadInt()

	local ref = stream:Read(self.length * 8 --[[@as integer]])
	self.data = c.malloc(self.length * 8)

	ffi.copy(self.data, ref, self.length --[[@as integer]])
end

NBT_LONGARRAY.Free = NBT_BYTEARRAY.Free

local LongArray = ffi.metatype('struct nbt_longarray', NBT_LONGARRAY)

NBT.End = End
NBT.Byte = Byte
NBT.Short = Short
NBT.Int = Int
NBT.Long = Long
NBT.Float = Float
NBT.Double = Double
NBT.ByteArray = ByteArray
NBT.String = String
NBT.List = List
NBT.Compound = Compound
NBT.IntArray = IntArray
NBT.LongArray = LongArray

NBT.Types = {
	[0] = NBT.End,
	NBT.Byte,
	NBT.Short,
	NBT.Int,
	NBT.Long,
	NBT.Float,
	NBT.Double,
	NBT.ByteArray,
	NBT.String,
	NBT.List,
	NBT.Compound,
	NBT.IntArray,
	NBT.LongArray,
}

NBT.MetaTypes = {
	[0] = NBT_END,
	NBT_BYTE,
	NBT_SHORT,
	NBT_INT,
	NBT_LONG,
	NBT_FLOAT,
	NBT_DOUBLE,
	NBT_BYTEARRAY,
	NBT_STRING,
	NBT_LIST,
	NBT_COMPOUND,
	NBT_INTARRAY,
	NBT_LONGARRAY
}

---Decodes Network NBT. The file NBT is encoded same as NBT_COMPOUND (i guess?)
---@param stream Stream
function NBT.Decode(stream)
	local type = stream:ReadUnsignedByte()

	if not NBT.Types[type] then
		error('NBT tag type is incorrect')
	end

	---@type NamedTag
	---@diagnostic disable-next-line: assign-type-mismatch
	local tag = NBT.Types[type]()
	tag:Decode(stream)
end

return NBT
