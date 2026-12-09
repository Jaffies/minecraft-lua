local hook = require 'hooks'
local Socket = require 'sockets'
local json = require 'json'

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

-- print('json.escape', json.escape('I try to "Escape" the special characters (" and \\) for JSON!'))

-- local template = json.createTemplate({
-- 	a = "%i",
-- 	b = false,
-- 	c = 3,
-- 	d = "[1,2,3,4,5]", -- Custom data
-- 	e = "%q",
-- 	f = {
-- 		test1 = 10,
-- 		test2 = "%u"
-- 	},
-- 	g = { 10, 10, "%i" },
-- })
--
-- template.data.a = 10
-- template.data.e = "Hi!"
-- template.data.f.test2 = 1024
-- template.data.g[3] = -10

-- print(template:Encode())
-- print(json.encode({ a = 1024, b = false, c = '"BASED"', d = { 1, 2, 3, 4 }, e = { I = "Hate", Jews = true } }))

-- print(json.decode(
-- '   "It works with \\"escaped\\" characters (such as \\n, \\\\, \\t, etc) LOL it even has \\u0416 unicode support!"  '))

-- for i = 1, 10000 do
-- 	local tab, len = json.decode('[ [1, 2, 3], ["Ahahahah"], false, "I hate \\"Jews\\""]')
-- end
--print(json.encode(tab))
local data = {
	MyName = "Anton",
	ImGood = 123,
	'Some',
	'Array',
	'Values'
}
local encoded = json.encode(data)
print(encoded)

print(json.encode(json.decode(encoded)))
