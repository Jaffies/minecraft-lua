local ffi = require'ffi'

ffi.cdef([[
	struct MinecraftServer {
		uint32_t protocolVersion
	}
]])

---@class ffi.C
local c = ffi.C

local SERVER = {}
SERVER.__index = SERVER

local Server = ffi.metatype('', SERVER)

return Server