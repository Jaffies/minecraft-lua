local ffi = require 'ffi'
local hook = require 'hooks'

ffi.cdef([[
	struct login_socket {
		uint32_t time; // Time since last packet sent
		uint8_t state;
	};
]])

local MAX_TIME_BEFORE_CLOSE = 10

---@class login_socket : ffi.cdata*
---@field time integer
---@field state integer

---@class Login
---@field hookName string?
---@field loginStates table<integer, login_socket >
---@field socket LuaTCPSocket
local LOGIN = {}
LOGIN.__index = LOGIN

---@alias LOGIN_STATE
---| 0 # PRE_LOGIN (First time connected)
---| 1 #
---| 2

local PRE_LOGIN = 0
local POST_LOGIN = 1

---@param csock INT
function LOGIN:Add(csock)
	---@class login_socket
	local state = ffi.new('struct login_socket', os.time(), PRE_LOGIN)
	self.loginStates[csock] = state
end

---@param csock INT
function LOGIN:Remove(csock)
	self.socket:ForceCloseClientSocket(csock)
	self.loginStates[csock] = nil
end

---@param hookName string?
function LOGIN:Attach(hookName)
	hook.Add(self.socket, hookName or 'Login', function(operation, arg1, arg2)
		if operation == 1 then
			local csock = arg1
			self.loginStates[csock] = nil
		elseif operation == 2 then -- Just created
			local csock = arg1

			if self.loginStates[csock] then
				return error('Login state is already bound to newly created socket')
			end

			self:Add(csock)
		end
	end)
end

function LOGIN:Think()
	local time = os.time()

	for k, v in pairs(self.loginStates) do
		if v.state ~= POST_LOGIN then
			if v.time + MAX_TIME_BEFORE_CLOSE < time then
				self:Remove(k)
			end
		end
	end
end

---@return Login
---@param socket LuaTCPSocket
function Login(socket)
	return setmetatable({ loginStates = {}, socket = socket }, LOGIN)
end

return LOGIN
