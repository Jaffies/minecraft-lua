local ffi = require 'ffi'
local tableNew = require 'table.new'
local stringBuffer = require 'string.buffer'

---@class mbstate_t : ffi.cdata*
---@field __count INT
---@field __value INT

---@class ffi.C
---@field memchr fun(s : POINTER, c : INT, n : INT) : POINTER
---@field strspn fun(dest : STRING, src : STRING) : INT
---@field strcspn fun(dest : STRING, src : STRING) : INT
---@field strtol fun(str : STRING, str_end : POINTER, base : INT) : ffi.cdata*
---@field strtod fun(str : STRING, str_end : POINTER) : FLOAT
---@field c32rtomb fun(s : INT, c32 : INT, ps : mbstate_t) : POINTER

ffi.cdef([[
	const void *memchr(const void *s, int c, size_t n);
	size_t strspn( const char* dest, const char* src );
	size_t strcspn( const char* dest, const char* src );
	long strtol( const char* str, unsigned char** str_end, int base );
	double strtod ( const char* str, char** str_end );

	typedef struct
	{
		int __count;
		unsigned int __value; // 4 bytes union
	} mbstate_t; // I like them having {} structs in spec, but this kind of structs in implementation :D

	size_t c32rtomb( char* s, uint32_t c32, mbstate_t* ps );
]])

---@class ffi.C
local c = ffi.C

---@class json
local json = {}

---@class JSON_TEMPLATE
---@field data table
---@field size integer #Whole size of stuff that
---@field refs {[0] : table, [1] : any}[] #Reference table, is used to grab data from data field and pass it to va table
---@field va any[] # Is used as vararg table, it's size is defined by size field
---@field string string #c string template
local JSON_TEMPLATE = {}
JSON_TEMPLATE.__index = JSON_TEMPLATE

local NULL = ffi.new('void*', nil)

function JSON_TEMPLATE:Encode()
	local va = self.va
	local refs = self.refs
	for i = 1, self.size do
		local ref = refs[i]

		va[i] = ref[0][ref[1]]

		if va[i] == NULL then
			error('Cant encode JSON_TEMPLATE due to NULLs')
		end
	end

	return string.format(self.string, unpack(va, 1, self.size))
end

---% = 37

---Gets array size
---Better than # for arrays since # is UB for arrays with "holes"
local function getTableSize(tab, isArray)
	local i = 0
	for _, v in (isArray and ipairs or pairs)(tab) do
		if type(v) == 'table' then
			i = i + getTableSize(v, v[1] ~= nil)
		elseif type(v) == "string" and string.byte(v, 1) == 37 then
			i = i + 1
		end
	end

	return i
end

---@param tab table
---@param templateRefs JSON_TEMPLATE
---@param stringBuff string.buffer
---@param data table
local function iterate(tab, templateRefs, stringBuff, data)
	local isArray = tab[1] ~= nil

	stringBuff:put(isArray and '[' or '{')

	local needComma = false
	for k, v in (isArray and ipairs or pairs)(tab) do
		if needComma then
			stringBuff:put(',')
		end

		if not isArray then
			stringBuff:putf('%q:', k)
		end

		if type(v) == 'table' then
			local copy = {}
			data[k] = copy

			iterate(v, templateRefs, stringBuff, copy)
		elseif type(v) == 'string' and string.byte(v, 1) == 37 then
			templateRefs[#templateRefs + 1] = { [0] = data, k }
			data[k] = NULL -- Basically it will pre-allocate the copy data stuff, but youll have to change it eventually

			stringBuff:put(v)
		else
			if type(v) == "string" and string.find(v, '%', 1, true) then
				return error('% in found inside json template string')
			end

			stringBuff:put(tostring(v))
		end

		needComma = true
	end

	stringBuff:put(isArray and ']' or "}")
end

---Creates a template for encoding a JSON table
---Caution: It only works for arrays with constant size (eg. array with 5 elements only)
---And same with hashmaps - only known keys.
---Otherwise, you'll have to create it again
---@param tab table
function json.createTemplate(tab)
	local isArray = tab[1] ~= nil
	local size = getTableSize(tab, isArray)

	local template = setmetatable({
		data = {},
		size = size,
		refs = tableNew(size, 0),
		va = tableNew(size, 0)
	}, JSON_TEMPLATE)

	local stringBuff = stringBuffer.new(2)
	iterate(tab, template.refs, stringBuff, template.data)

	template.string = stringBuff:tostring()
	return template
end

---@param tab table
---@param stringBuff string.buffer
local function encodeTable(tab, stringBuff)
	local isArray = true
	local length = 0
	for _ in ipairs(tab) do
		length = length + 1
	end

	for k, v in pairs(tab) do
		if type(k) ~= 'number' or k < 1 or k > length then
			isArray = false
			break
		end
	end

	stringBuff:put(isArray and '[' or '{')

	local needComma = false
	for k, v in (isArray and ipairs or pairs)(tab) do
		if needComma then
			stringBuff:put(',')
		end

		if not isArray then
			stringBuff:putf('%q:', k)
		end

		if type(v) == 'table' then
			encodeTable(v, stringBuff)
		else
			stringBuff:put(json.encode(v))
		end

		needComma = true
	end

	stringBuff:put(isArray and ']' or '}')
end

---Encodes any object as JSON string
---@param value any
function json.encode(value)
	if type(value) == 'table' then
		local stringBuff = stringBuffer.new(2)

		encodeTable(value, stringBuff)

		return stringBuff:tostring()
	elseif type(value) == 'cdata' then
		---@diagnostic disable-next-line: param-type-mismatch
		return ffi.string(value, ffi.sizeof(value))
	elseif type(value) == "string" then
		return string.format('%q', value)
	else
		return tostring(value)
	end
end

---@param str string
function json.decode(str)
	local buffer = ffi.cast('const unsigned char*', str)
	return json.decodeBuffer(buffer, #str)
end

---@param buff POINTER
---@param length INT
local function findStrLength(buff, length)
	local endPointer = ffi.cast('unsigned char*', c.memchr(buff, 34, length))
	local newBuff = ffi.cast('unsigned char*', buff)

	while (endPointer ~= nil) do
		if endPointer == newBuff or endPointer[-1] ~= 92 then
			break
		end

		if endPointer - newBuff >= length - 1 then
			return error('Couldnt decode strng')
		end

		endPointer = ffi.cast('unsigned char*', c.memchr(endPointer + 1, 34,
			length - (endPointer - buff)))
	end

	if endPointer == nil then
		return error('Couldnt decode string')
	end

	return endPointer - newBuff
end

local charLookups = {
	['"'] = 34,
	['\\'] = 92,
	['/'] = 47,
	['b'] = 8,
	['f'] = 12,
	['n'] = 10,
	['r'] = 13,
	['t'] = 9,
}

do
	local mapped = {}
	for k, v in pairs(charLookups) do
		mapped[string.byte(k)] = v
	end

	charLookups = mapped
end

---@param buff POINTER
---@param length INT
---@return string
---@return INT
local function tryDecodeString(buff, length)
	---@diagnostic disable-next-line: return-type-mismatch
	if buff == nil then return error('Could not decode string'), 0 end
	local startBuff = ffi.cast('unsigned char*', buff) + 1
	length = length - 1

	local strLength = findStrLength(startBuff, length)

	if strLength == 0 then
		return "", 2
	end

	local stringBuff = ffi.new('unsigned char[?]', strLength) --Max length of str
	local stringBuffStart = 0

	local i = 0
	while i < strLength do
		local char = startBuff[i]
		if char == 92 and i < strLength - 1 then
			local nextChar = startBuff[i + 1]

			if nextChar == 117 and i < strLength - 5 then
				local endStr = ffi.new('unsigned char*[1]', startBuff + i + 6)
				local int = c.strtol(startBuff + i + 2, endStr, 16)

				local current = os.setlocale('')

				os.setlocale('en_US.UTF-8')

				---@class mbstate_t
				local mbstate = ffi.new('mbstate_t')

				local bytesWritten = c.c32rtomb(stringBuff + stringBuffStart, int, mbstate)

				if bytesWritten > 0 then
					stringBuffStart = stringBuffStart + bytesWritten
				end

				os.setlocale(current)

				i = i + 6
			elseif charLookups[nextChar] then
				stringBuff[stringBuffStart] = charLookups[nextChar]
				stringBuffStart = stringBuffStart + 1

				i = i + 2
			else
				---@diagnostic disable-next-line: return-type-mismatch
				return error('Could not decode escaped character'), 0
			end
		else
			stringBuff[stringBuffStart] = char
			stringBuffStart = stringBuffStart + 1

			i = i + 1
		end
	end

	return ffi.string(stringBuff, stringBuffStart), strLength + 2
end

local NUMBER_CHARS = "0123456789-.Ee+"

---@param buff POINTER
---@param length INT
local function tryDecodeNumber(buff, length)
	local numLength = c.strspn(buff, NUMBER_CHARS)

	if numLength > length then
		return error('Could not decode number'), numLength
	end

	local endStr = ffi.new('unsigned char*[1]', ffi.cast('unsigned char*', buff) + numLength)
	local num = c.strtod(buff, endStr)

	return num, numLength
end

local WHITESPACE = ' \t\n\r'

---@param buff POINTER
---@param length INT
local function tryDecodeArray(buff, length)
	local array = {}

	local startBuff = ffi.cast('unsigned char*', buff) + 1
	length = length - 1

	local start = 0
	local i = 1

	local needsComma = false
	while true do
		start = start + c.strspn(startBuff + start, WHITESPACE)

		if start > length then
			return error('Could not decode array'), start
		end

		if startBuff[start] == 93 then
			break
		end

		if needsComma and startBuff[start] ~= 44 then
			return error('Could not decode array'), start
		elseif needsComma then
			start = start + 1
			i = i + 1
		end

		if start == length then
			return error('Could not decode array'), start
		end

		local value, len = json.decodeBuffer(startBuff + start, length - start)
		start = start + len

		array[i] = value
		needsComma = true
	end

	return array, start + 2
end

---@param buff POINTER
---@param length INT
local function tryDecodeObject(buff, length)
	local object = {}

	local startBuff = ffi.cast('unsigned char*', buff) + 1
	length = length - 1

	local start = 0
	local i = 1

	local needsComma = false
	while true do
		start = start + c.strspn(startBuff + start, WHITESPACE)

		if start > length then
			return error('Could not decode object'), start
		end

		if startBuff[start] == 125 then
			break
		end

		if needsComma and startBuff[start] ~= 44 then
			return error('Could not decode object'), start
		elseif needsComma then
			start = start + 1
			i = i + 1
		end

		if start == length then
			return error('Could not decode object'), start
		end

		-- We might decode ',' so we have to decode whitespaces again....
		start = start + c.strspn(startBuff + start, WHITESPACE)

		if start >= length or startBuff[start] ~= 34 then
			return error('Could not decode object'), start
		end

		local key, keyLen = tryDecodeString(startBuff + start, length - start)

		start = start + keyLen

		start = start + c.strspn(startBuff + start, WHITESPACE)

		if start >= length or startBuff[start] ~= 58 then
			return error('Could not decode object'), start
		end

		start = start + 1

		local value, len = json.decodeBuffer(startBuff + start, length - start)
		start = start + len

		object[key] = value
		needsComma = true
	end

	return object, start + 2
end


local numberLookup = { '-', '+', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '+', '.' }

do
	local tab = {}
	for k, v in ipairs(numberLookup) do
		tab[string.byte(v)] = true
	end

	numberLookup = tab
end

---@param buff POINTER
---@param length INT
---@return any Decoded object
---@return INT how many bytes we read
function json.decodeBuffer(buff, length)
	if not buff then return error("Tried to decode NULL"), 0 end

	local start = c.strspn(buff, WHITESPACE)

	---@type ffi.cdata*
	local startBuff = start > 0 and buff + start or buff

	---@type integer
	local firstByte = startBuff[0]
	if firstByte == 34 and length - start > 1 then
		local str, len = tryDecodeString(startBuff, length - start)
		return str, len + start
	elseif firstByte == 110 and length - start >= 4 and startBuff[1] == 117 and startBuff[2] == 108 and startBuff[3] == 108 then
		return nil, 4 + start
	elseif firstByte == 102 and length - start >= 5 and startBuff[1] == 97 and startBuff[2] == 108 and startBuff[3] == 115 and startBuff[4] == 101 then
		return false, 5 + start
	elseif firstByte == 116 and length - start >= 4 and startBuff[1] == 114 and startBuff[2] == 117 and startBuff[3] == 101 then
		return true, 4 + start
	elseif firstByte == 91 and length - start > 1 then
		local num, len = tryDecodeArray(startBuff, length - start)
		return num, len + start
	elseif firstByte == 123 and length - start > 1 then
		local num, len = tryDecodeObject(startBuff, length - start)
		return num, len + start
	elseif numberLookup[firstByte] then
		local num, len = tryDecodeNumber(startBuff, length - start)
		return num, len + start
	elseif length - start <= 0 then
		return error('Could not decode JSON'), start
	end

	return error('Could not decode JSON'), 0
end

return json
