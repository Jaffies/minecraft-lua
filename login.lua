local ffi = require 'ffi'
local Buffer = require 'string.buffer'
local Stream = require 'stream'
local DT = require 'datatypes'
local hook = require 'hooks'
require 'malloc'
ffi.cdef[[unsigned char *MD5(const unsigned char *d, size_t n, unsigned char *md);]]
local crypto = ffi.load('crypto')
local Login = {}
local function uuid(name)
    local input = 'OfflinePlayer:' .. name
    local digest = ffi.new('unsigned char[16]')
    assert(crypto.MD5(input, #input, digest) ~= nil)
    digest[6] = bit.bor(bit.band(digest[6], 15), 48)
    digest[8] = bit.bor(bit.band(digest[8], 63), 128)
    local hex = {}
    for i = 0, 15 do hex[#hex+1] = string.format('%02x', digest[i]) end
    local s = table.concat(hex)
    return s:sub(1,8)..'-'..s:sub(9,12)..'-'..s:sub(13,16)..'-'..s:sub(17,20)..'-'..s:sub(21)
end
local function send(socket, fd, id, write)
    local body = Buffer.new()
    local stream = Stream(body)
    stream:WriteVarInt(id)
    if write then write(stream) end
    local packet = DT.encode.varInt(#body)
    packet:put(body)
    -- Use owned malloc memory to match the original socket send queue.
    local ptr = ffi.C.malloc(#packet)
    assert(ptr ~= nil, 'malloc failed')
    ffi.copy(ptr, packet:ref(), #packet)
    socket:WriteBuffer(fd, ptr, #packet)
end
local function frame(data)
    local length = 0
    for i = 1, math.min(5, #data) do
        local b = data:byte(i)
        length = length + (b % 128) * 128^(i-1)
        if b < 128 then
            assert(length > 0 and length <= 65536, 'Invalid packet size')
            if #data < i + length then return end
            return data:sub(i+1,i+length), data:sub(i+length+1)
        end
    end
    assert(#data < 5, 'Invalid packet length')
end
function Login.attach(socket, onLogin)
    local clients = {}
    hook.Add(socket, 'MinecraftLogin', function(operation, fd)
        fd = tonumber(fd)
        if operation == 0 then clients[fd] = nil; return end
        local ok, err = pcall(function()
            local c = clients[fd] or {state='handshake', pending=''}
            clients[fd] = c
            local chunk = socket:Read(fd, 4096)
            if not chunk then return end
            c.pending = c.pending .. chunk:tostring()
            while true do
                local payload, rest = frame(c.pending)
                if not payload then break end
                c.pending = rest
                local buffer = Buffer.new():put(payload)
                local s = Stream(buffer)
                local id = s:ReadVarInt()
                if c.state == 'handshake' then
                    assert(id == 0)
                    c.protocol = s:ReadVarInt()
                    c.host = s:ReadString()
                    c.port = tonumber(s:ReadUnsignedShort())
                    local nextState = s:ReadVarInt()
                    assert(#buffer == 0 and #c.host <= 255)
                    assert(nextState == 1 or nextState == 2)
                    c.state = nextState == 1 and 'status' or 'login'
                elseif c.state == 'status' then
                    if id == 0 then
                        assert(#buffer == 0)
                        send(socket, fd, 0, function(w)
                            w:WriteString('{"version":{"name":"1.8.9","protocol":47},"players":{"max":20,"online":0},"description":{"text":"LuaJIT login test"}}')
                        end)
                    elseif id == 1 then
                        assert(#buffer == 8)
                        local raw = buffer:get(8)
                        send(socket, fd, 1, function(w) w:Put(raw) end)
                    else error('Invalid status packet') end
                elseif c.state == 'login' then
                    assert(id == 0)
                    local name = s:ReadString()
                    assert(#buffer == 0 and #name >= 1 and #name <= 16 and name:match('^[A-Za-z0-9_]+$'), 'Invalid username')
                    if c.protocol ~= 47 then
                        send(socket, fd, 0, function(w) w:WriteString('{"text":"Use Minecraft 1.8.9"}') end)
                        c.state = 'rejected'
                    else
                        c.name, c.uuid = name, uuid(name)
                        send(socket, fd, 2, function(w)
                            w:WriteString(c.uuid)
                            w:WriteString(c.name)
                        end)
                        c.state = 'play'
                        if onLogin then onLogin(fd, c) end
                    end
                elseif c.state == 'play' then
                    -- Play packets are not implemented in this login example.
                else error('Unexpected packet') end
            end
        end)
        if not ok then
            print('Client '..fd..': '..tostring(err))
            clients[fd] = nil
            return true
        end
        return false
    end)
    return clients
end
return Login
