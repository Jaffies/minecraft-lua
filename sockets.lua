---@class hook
local hook = require('hooks')

require 'malloc'

local stringBuffer = require('string.buffer')

---@alias SOCKET_OPERATION
---| 0 # disconnect
---| 1 # read

---@alias DISCONNECT_REASON
---| 0 # Timeout, hangup
---| 1 # Closed by peer
---| 2 # There was an error in socket
---| 3 # Kicked by socket (eg SendQueue too long, or etc.)

---@overload fun(obj : LuaTCPSocket, name : string, func : fun(operation: 0, clientfd : INT) : boolean?)
---@overload fun(obj : LuaTCPSocket, name : string, func : fun(operation: 1, clientfd : INT, reason : DISCONNECT_REASON))
---@overload fun(obj : LuaTCPSocket, name : string, func : fun(operation: 2, clientfd : INT) : boolean?)
hook.Add = hook.Add

---@alias SOCKET_DOMAIN
---| 0 #AF_UNIX
---| 1 #AF_LOCAL
---| 2 #AF_INET
---| 3 #AF_AX225
---| INT

---@alias SOCKET_TYPE
---| 1 #SOCK_STREAM
---| 2 #SOCK_DGRAM
---| INT

---@alias LEVELS
---| 1 # SOL_SOCKET
---| INT

---@alias OPTNAMES
---| 1 # SO_DEBUG
---| 2 # SO_REUSEADDR
---| INT

---@alias FCNTL_OPTION
---| 0 # F_DUPFD
---| 1 # F_GETFD
---| 2 # F_SETFD
---| INT

---@class in_addr : ffi.cdata*
---@field s_addr INT

---@class sockaddr_in : ffi.cdata*
---@field sin_family INT
---@field sin_port INT
---@field sin_addr in_addr

---@class sockaddr : ffi.cdata*
---@field sa_family INT

---@class pollfd : ffi.cdata*
---@field fd INT
---@field events INT
---@field revents INT

---@class ssq : ffi.cdata*
---@field fd INT
---@field size INT
---@field sent INT
---@field buff POINTER

---@class srq : ffi.cdata*
---@field fd INT
---@field size INT
---@field got INT
---@field buff POINTER

---@class ffi.C
---@field socket fun(domain: SOCKET_DOMAIN, type : SOCKET_TYPE, protocol : INT) : INT
---@field close fun(fd : INT) : INT
---@field htons fun(short : INT) : INT
---@field inet_aton fun(cp : string, inp : in_addr) : INT
---@field connect fun(socket : INT, address : sockaddr, address_len : INT) : INT
---@field bind fun(socket : INT, address : sockaddr, address_len : INT) : INT
---@field listen fun(socket : INT, backlog : INT) : INT
---@field setsockopt fun(sockfd : INT, level : LEVELS, optname : OPTNAMES, optval : POINTER, optlen : INT)
---@field fcntl fun(fd : INT, op : FCNTL_OPTION, ...) : INT
---@field accept fun(sock : INT, sockaddr : POINTER, socklen : INT)
---@field recv fun(sockfd : INT, buff : POINTER, size : INT, flags : INT) : INT
---@field send fun(sockfd : INT, buff : POINTER, size : INT, flags : INT) : INT
---@field poll fun(fds : pollfd[], nfds : INT, timeout : INT) : INT

local ffi = require 'ffi'

ffi.cdef([[
	int socket(int domain, int type, int protocol);
	int close(int fd);
	uint16_t htons(uint16_t hostshort);

	struct in_addr {
		uint32_t s_addr;
	};

	int inet_aton(const char *cp, struct in_addr *inp);

	struct sockaddr {
		unsigned short sa_family;
		char sa_data[14];
	};

	struct sockaddr_in {
		unsigned short sin_family;
		uint16_t sin_port;
		struct in_addr sin_addr;
		char pad[8];
	};

	int connect(int socket, const struct sockaddr *address, unsigned int address_len);
	int bind(int socket, const struct sockaddr *address, unsigned int address_len);
	int listen(int socket, int backlog);

	struct pollfd {
	    int fd;         // the socket descriptor
	    short events;   // bitmap of events we're interested in
	    short revents;  // on return, bitmap of events that occurred
	};

	struct ssq { // Socket send queue
		unsigned char* buff; // 8 bytes?
		int fd; // 4 bytes
		unsigned int sent; // 4 bytes
		unsigned int size; // 4 bytes
	};

	struct srq { // Socket read queue
		unsigned char* buff; // 8 bytes
		int fd; // 4 bytes;
		unsigned int got; // 4 bytes
		unsigned int size; // 4 bytes
	};

	typedef struct {
		struct pollfd pollfds[512];
		struct ssq send_queue[512]; // senq_queue_size = pollfds_size
		struct srq read_queue[512];
		struct sockaddr_in* addr;
		int sfd;
		unsigned short pollsize;
		unsigned short send_queue_size;
		unsigned short read_queue_size;
		unsigned short timeout;
	} LuaTCPSocket;

	int setsockopt(int sockfd, int level, int optname, const void* optval, unsigned int optlen);
	int epoll_create(int size);
	int fcntl(int fd, int op, ...);
	int accept(int sockfd, struct sockaddr * addr, unsigned int* addrlen);
	size_t recv(int sockfd, void* buf, size_t size, int flags);
	size_t send(int sockfd, void* buf, size_t size, int flags);
	int poll(struct pollfd *fds, unsigned long int nfds, int timeout);
]])

local POLLIN = 0x001
local POLLOUT = 0x004
local POLLHUP = 0x010

local MSG_PEEK = 0x02

local MAX_POLL_SIZE = 512            -- Basically max active sockets
local MAX_SEND_QUEUE = MAX_POLL_SIZE -- Max queue for send data

local DEFAULT_BUFF_SIZE = 2048
local MAX_SEND_DATA_SIZE = -1             -- -1 = no limit

local MAX_SEND_QUEUE_BUFFER = 128 * 1024  -- 128 kb per active socket

local MAX_READ_QUEUE_SIZE = MAX_POLL_SIZE -- Same for SendQueue
local MAX_READ_DATA_SIZE = -1             -- -1 = no limit

local EAGAIN = 11
local EWOULDBLOCK = EAGAIN

---@class ffi.C : ffi.namespace*
local c = ffi.C

local bit = bit

---@class LuaTCPSocket : ffi.cdata*
---@field addr sockaddr_in?
---@field sfd INT
---@field pollsize INT
---@field send_queue_size INT
---@field read_queue_size INT
---@field pollfds pollfd[]
---@field send_queue ssq[]
---@field read_queue srq[]
---@field timeout INT
local SOCKET = {}

SOCKET.__new = function(type)
	---@class LuaTCPSocket
	local tcpSocket = ffi.new(type)

	local sfd = c.socket(2, 1, 0)

	if sfd < 0 then
		return error(string.format('Couldnt create socket, error number is %i', ffi.errno()))
	end

	tcpSocket.sfd = sfd
	tcpSocket.timeout = 0

	if c.setsockopt(sfd, 1, 2, ffi.new('int[1]', { 1 }), ffi.sizeof('int') or 0) < 0 then
		error(string.format('Error, could not set socket option `SO_REUSEADDR` for socket, errno is %i', ffi.errno()))
	end

	return tcpSocket
end

SOCKET.__index = SOCKET

function SOCKET:Connect() end

function SOCKET:Close()
	if c.close(self.sfd) < 0 then
		error(string.format('Couldnt close socket, errno is %i', ffi.errno()))
	end
end

---@param ip string
---@param port INT
function SOCKET:Bind(ip, port)
	---@type in_addr[]
	local in_addr = ffi.new('struct in_addr')

	if c.inet_aton(ip, in_addr) == 0 then
		return error(string.format('Couldnt interprete ip adress, errno is %i', ffi.errno()))
	end

	---@type sockaddr_in
	local addr = ffi.new('struct sockaddr_in', {
		sin_family = 2,
		sin_port = c.htons(port),
		sin_addr = in_addr
	})

	if c.bind(self.sfd, ffi.cast('const struct sockaddr *', addr) --[[@as sockaddr]], ffi.sizeof(addr) or 0) ~= 0 then
		return error(string.format('Couldnt bind socket, errno is %i', ffi.errno()))
	end

	self.addr = addr
end

function SOCKET:Listen()
	if c.listen(self.sfd, 1024) ~= 0 then
		error(string.format('Couldnt make socket to listen, errno is %i', ffi.errno()))
	end
end

---@return INT
function SOCKET:GetFlags()
	return c.fcntl(self.sfd, 1)
end

---@param flags INT
---@return INT #0 if success
function SOCKET:SetFlags(flags)
	return c.fcntl(self.sfd, 2, flags)
end

local O_NONBLOCK = 0x0800
function SOCKET:SetBlocking(blocking)
	local flags = self:GetFlags()

	---@diagnostic disable-next-line: param-type-mismatch
	flags = blocking and bit.band(flags, bit.bnot(O_NONBLOCK)) or bit.bor(flags, O_NONBLOCK)

	self:SetFlags(flags)
end

---@return INT, sockaddr_in
function SOCKET:Accept()
	---@class sockaddr_in
	local clientaddr = ffi.new('struct sockaddr_in')
	local len = ffi.new('unsigned int[1]')
	len[0] = ffi.sizeof(clientaddr)

	local sock = c.accept(self.sfd, ffi.cast('struct sockaddr *', clientaddr), len)

	return sock, clientaddr
end

---@param csock INT
---@param buffer POINTER
---@param size INT
---@param flags INT
---@return INT
function SOCKET:Recv(csock, buffer, size, flags)
	return c.recv(csock, buffer, size, flags)
end

---@param csock INT
---@param buffer POINTER
---@param size INT
---@param flags INT
---@return INT
function SOCKET:Send(csock, buffer, size, flags)
	return c.send(csock, buffer, size, flags)
end

---@param csock INT
function SOCKET:CloseClientSocket(csock)
	if c.close(csock) < 0 then
		error(string.format('Couldnt close client socket, errno is %i', ffi.errno()))
	end
end

function SOCKET:InitPoll()
	if self.pollsize > 0 then
		error('Tried to init poll when we are already use poll')
	end

	self.pollfds[0].fd = self.sfd
	self.pollfds[0].events = bit.bor(POLLIN, POLLOUT, POLLHUP)
	self.pollsize = 1
end

---@param csock INT
function SOCKET:AddToPoll(csock)
	self.pollfds[self.pollsize].fd = csock
	self.pollfds[self.pollsize].events = bit.bor(POLLHUP, POLLIN, POLLOUT)
	self.pollfds[self.pollsize].revents = 0


	self.pollsize = self.pollsize + 1
end

---@param id INT #index, not socket
function SOCKET:RemoveFromPoll(id)
	self.pollfds[id] = self.pollfds[self.pollsize - 1]

	self.pollsize = self.pollsize - 1

	self.pollfds[self.pollsize].fd = 0
	self.pollfds[self.pollsize].events = 0
	self.pollfds[self.pollsize].revents = 0
end

---Force clean connection
---@param csock INT
---@param customReason integer?
function SOCKET:ForceCloseClientSocket(csock, customReason)
	for i = 0, self.pollsize do
		local pollfd = self.pollfds[i]
		if pollfd.fd == csock then
			self:RemoveFromPoll(i)
			break
		end
	end

	hook.Run(self, 0, csock, customReason or 3)

	local rsq = self:GetReadQueue(csock)
	if rsq then
		self:ClearReadQueueBuffer(rsq.buff)
	end

	self:ClearReadQueue(csock)
	self:CleanSendQueue(csock)
	self:CloseClientSocket(csock)
end

---@param timeout INT
function SOCKET:SetTimeout(timeout)
	self.timeout = timeout
end

function SOCKET:Update()
	if self.pollsize <= 0 then
		return
	end

	local events = c.poll(self.pollfds, self.pollsize, self.timeout)

	if events > 0 then
		if bit.band(self.pollfds[0].revents, POLLIN) ~= 0 and self.pollsize + 1 < MAX_POLL_SIZE then
			local csock = self:Accept()


			if csock > 0 then
				local cantAccept = hook.Run(self, 2, csock)

				if cantAccept then
					self:CloseClientSocket(csock)
				else
					self:AddToPoll(csock)
				end
			end
		end

		local i = 1

		local byteBuff = ffi.new('char[1]')

		while i < self.pollsize do
			local pollfd = self.pollfds[i]

			local canSend = bit.band(pollfd.revents --[[@as integer]], POLLOUT) ~= 0 and
				bit.band(pollfd.revents --[[@as integer]], POLLHUP) == 0
			if bit.band(pollfd.revents --[[@as integer]], POLLIN) ~= 0 then
				local peeked = self:Recv(pollfd.fd, byteBuff, 1, MSG_PEEK)

				if peeked < 0 then
					error('Couldnt read from client socket for some reason')
				elseif peeked == 0 then
					hook.Run(self, 0, pollfd.fd, 1)

					self:CleanSendQueue(pollfd.fd)
					local rsq = self:GetReadQueue(pollfd.fd)
					if rsq then
						self:ClearReadQueueBuffer(rsq.buff)
					end

					self:ClearReadQueue(pollfd.fd)
					self:CloseClientSocket(pollfd.fd)

					self:RemoveFromPoll(i)

					goto next
				else
					if canSend then
						self:SendQueueData(pollfd.fd)
					end

					local close = hook.Run(self, 1, pollfd.fd)

					if close then
						hook.Run(self, 0, pollfd.fd, 3)

						self:CleanSendQueue(pollfd.fd)
						local rsq = self:GetReadQueue(pollfd.fd)
						if rsq then
							self:ClearReadQueueBuffer(rsq.buff)
						end

						self:ClearReadQueue(pollfd.fd)
						self:CloseClientSocket(pollfd.fd)
						self:RemoveFromPoll(i)
						goto next
					end
				end
			elseif canSend then
				self:SendQueueData(pollfd.fd)
			end

			if bit.band(pollfd.revents --[[@as integer]], POLLHUP) ~= 0 then
				hook.Run(self, 0, pollfd.fd, 0)

				self:CleanSendQueue(pollfd.fd)
				local rsq = self:GetReadQueue(pollfd.fd)
				if rsq then
					self:ClearReadQueueBuffer(rsq.buff)
				end

				self:ClearReadQueue(pollfd.fd)
				self:CloseClientSocket(pollfd.fd)
				self:RemoveFromPoll(i)

				goto next
			end

			i = i + 1

			::next::
		end
	end
end

---@param csock INT
---@param length INT?
function SOCKET:Read(csock, length)
	local buffer = stringBuffer.new()

	local ref, len = buffer:reserve(length --[[@as integer]] or DEFAULT_BUFF_SIZE)

	local bytesRead = self:Recv(csock, ref, len, 0)

	if bytesRead < 0 then
		return error(string.format('Couldnt read socket, errno is %i', ffi.errno()))
	end

	if bytesRead > 0 and bytesRead <= len then
		buffer:commit(tonumber(bytesRead) or 0)
		return buffer, bytesRead
	end
end

---@param csock INT
---@param length INT?
function SOCKET:Peek(csock, length)
	local buffer = stringBuffer.new()

	local ref, len = buffer:reserve(length --[[@as integer]] or DEFAULT_BUFF_SIZE)

	local bytesRead = self:Recv(csock, ref, len, MSG_PEEK)

	if bytesRead < 0 then
		return error(string.format('Couldnt read socket, errno is %i', ffi.errno()))
	end

	if bytesRead > 0 and bytesRead <= len then
		buffer:commit(tonumber(bytesRead) or 0)
		return buffer, bytesRead
	end
end

---To keep lua ffi buffers from GC
---@type table<string.buffer, true>
local SEND_ANCHOR = {}

---Unlike Peek/Read, it will send buffer to read query and try read everything
---If there is active ReadQueue and you try to use SOCKET:Read, then it will corrupt ReadQueue.
---@param csock INT
---@param length INT?
---@param close boolean?
---@return string.buffer | false | nil #If we succeded, then we get string buffer. If we dont - we get nil. If we get false - socket is closed by remote peer.
function SOCKET:ReadQueue(csock, length, close)
	local rsq = self:GetReadQueue(csock)

	local buffer
	local leftLength = length or DEFAULT_BUFF_SIZE
	if rsq then
		leftLength = rsq.size - rsq.got

		if leftLength < 0 then
			return error('rsq.size < rsq.got')
		end

		buffer = rsq.buff + rsq.got

		if rsq.size ~= length then
			return error('rsq.size != length')
		end
	end

	buffer = buffer or c.malloc(length or DEFAULT_BUFF_SIZE)
	---@cast buffer POINTER

	local readLength = MAX_READ_DATA_SIZE < 0 and leftLength or leftLength < MAX_READ_DATA_SIZE and leftLength or
		MAX_READ_DATA_SIZE
	local bytesRead = self:Recv(csock, buffer, readLength, 0)

	if bytesRead < 0 then
		local errno = ffi.errno()
		if errno ~= EAGAIN and errno ~= EWOULDBLOCK then
			return error(string.format('Couldnt ReadQueue from socket, errno is %i', errno))
		end

		if not rsq then --if we already have rsq, then we shouldnt do anything basically?
			self:AddToReadQueue(csock, buffer, leftLength, 0)
		end
	elseif bytesRead == 0 then --Actually it shouldnt be possible btw, but in that case we still try to do something
		if close then
			self:ForceCloseClientSocket(csock, 1)
		end

		self:ClearReadQueueBuffer(rsq and rsq.buff or buffer)

		return false
	elseif bytesRead == leftLength then
		if rsq then
			self:ClearReadQueue(csock)
		end

		---@diagnostic disable-next-line: param-type-mismatch
		return stringBuffer.new():set(rsq and rsq.buff or buffer, length)
	else
		if not rsq then
			self:AddToReadQueue(csock, buffer, leftLength, 0)

			rsq = self.read_queue[self.read_queue_size - 1]
		end

		rsq.got = rsq.got + bytesRead
	end
end

---@param csock INT
function SOCKET:GetReadQueue(csock)
	for i = 0, self.read_queue_size - 1 do
		local rsq = self.read_queue[i]

		if rsq.fd == csock then
			return rsq
		end
	end
end

---@param csock INT
---@param buffer POINTER
---@param length INT
---@param got INT
function SOCKET:AddToReadQueue(csock, buffer, length, got)
	if self.read_queue_size + 1 >= MAX_READ_QUEUE_SIZE then
		return error('read_queue_size > MAX_READ_QUEUE_SIZE')
	end

	local rsq = self.read_queue[self.read_queue_size]

	rsq.buff = buffer
	rsq.fd = csock
	rsq.got = got
	rsq.size = length

	self.read_queue_size = self.read_queue_size + 1
end

---@param csock INT
function SOCKET:ClearReadQueue(csock)
	for i = 0, self.read_queue_size - 1 do
		local rsq = self.read_queue[i]
		if rsq.fd == csock then
			self:RemoveFromReadQueue(i)
		end
	end
end

---@param buff POINTER
function SOCKET:ClearReadQueueBuffer(buff)
	c.free(buff)
end

---@param buff string.buffer
function SOCKET:FinishReadQueue(buff)
	c.free((buff:ref()))
end

---@param id INT
function SOCKET:RemoveFromReadQueue(id, dontClear)
	-- Its cleared via SOCKET:ReadQueryFinish(csock), not for SOCKET:ClearReadQuery()
	-- self:ClearReadQueueBuffer(self.read_queue[id].buff)

	self.read_queue_size = self.read_queue_size - 1
	self.read_queue[id] = self.read_queue[self.read_queue_size]
end

---@param csock INT
---@param buffer string.buffer
---@param immediately boolean? # Should we try to immediately send data?
function SOCKET:Write(csock, buffer, immediately)
	local ref, length = buffer:ref()

	if self.send_queue_size > 0 and not immediately then
		---Checking if we actually can send data
		for i = 0, self.send_queue_size - 1 do
			local ssq = self.send_queue[i]

			if ssq.fd == csock then -- We cant send data out yet
				self:AddToSendQueue(csock, ref, length, 0)

				self:SendQueueData(csock) -- Since we cant send data, then we just send the queue
				return
			end
		end
	end

	local sendLength = MAX_SEND_DATA_SIZE < 0 and length or length < MAX_SEND_DATA_SIZE and length or MAX_SEND_DATA_SIZE
	local bytesSent = self:Send(csock, ref, sendLength, 0)

	if bytesSent < 0 then
		local errno = ffi.errno()

		if errno == EAGAIN or errno == EWOULDBLOCK then
			---We cant write yet, lets send it to sendqueue
			self:AddToSendQueue(csock, ref, length, 0)
			return
		else
			return error(string.format('Couldnt write to socket! Error is %i', ffi.errno()))
		end
	end

	if length > bytesSent then
		SEND_ANCHOR[buffer] = true -- Dont delete it GC I BEG U
		self:AddToSendQueue(csock, ref, length, bytesSent)
	end
end

---Should be used only with malloc buffers, since send data queries will try to free it without anchoring string buffer
---Dont free buffer yourself
---@param csock INT
---@param buffer POINTER
---@param length INT
---@param immediately boolean?
function SOCKET:WriteBuffer(csock, buffer, length, immediately)
	if self.send_queue_size > 0 and not immediately then
		for i = 0, self.send_queue_size - 1 do
			local ssq = self.send_queue[i]

			if ssq.fd == csock then
				self:AddToSendQueue(csock, buffer, length, 0)
				self:SendQueueData(csock)
				return
			end
		end
	end

	local sendLength = MAX_SEND_DATA_SIZE < 0 and length or length < MAX_SEND_DATA_SIZE and length or MAX_SEND_DATA_SIZE
	local bytesSent = self:Send(csock, buffer, sendLength, 0)

	if bytesSent < 0 then
		local errno = ffi.errno()
		if errno == EAGAIN or errno == EWOULDBLOCK then
			---We cant write yet, lets send it to sendqueue
			self:AddToSendQueue(csock, buffer, length, 0)
			return
		else
			return error(string.format('Couldnt write to socket! Error is %i', ffi.errno()))
		end
	end

	if length > bytesSent then
		self:AddToSendQueue(csock, buffer, length, bytesSent)
	else
		c.free(buffer)
	end
end

function SOCKET:ClearSendQueueBuffer(buff, len)
	for k in pairs(SEND_ANCHOR) do
		local buff1, len1 = k:ref()

		if buff == buff1 and len == len1 then
			SEND_ANCHOR[k] = nil
			return
		end
	end

	---Then it's probably a buffer from SOCKET:SendBuffer or Copy-On-Write queue buffer
	c.free(buff) --- VERY MEMORY UNSAFE FORGIVE ME GOD
end

---@param csock INT
---@param buffer POINTER
---@param length INT
---@param bytesSent INT
function SOCKET:AddToSendQueue(csock, buffer, length, bytesSent)
	if self.send_queue_size + 1 >= MAX_SEND_QUEUE then
		return error('#LuaTCPSocket.send_queue > MAX_SEND_QUEUE overflow')
	end

	for i = 0, self.send_queue_size - 1 do
		local ssq = self.send_queue[i]

		if ssq.fd == csock then
			---Copy on write stuff
			local leftLength = ssq.size - ssq.sent

			if leftLength < 0 then
				return error('ssq.size < ssq.sent')
			end

			if leftLength + length > MAX_SEND_QUEUE_BUFFER then
				self:ClearSendQueueBuffer(buffer, length)
				self:ForceCloseClientSocket(csock, 2)
				return
			end

			local newBuffer = c.malloc(length + leftLength)

			ffi.copy(newBuffer, ssq.buff + ssq.sent, leftLength)
			ffi.copy(ffi.cast('char *', newBuffer) + leftLength, buffer, length --[[@as integer]])

			self:ClearSendQueueBuffer(buffer, length)
			self:ClearSendQueueBuffer(ssq.buff, ssq.size)

			ssq.buff = newBuffer
			ssq.sent = 0
			ssq.size = length + leftLength

			return
		end
	end

	if length > MAX_SEND_QUEUE_BUFFER then
		self:ClearSendQueueBuffer(buffer, length)

		self:ForceCloseClientSocket(csock, 2)
		return
	end

	self.send_queue[self.send_queue_size].buff = buffer
	self.send_queue[self.send_queue_size].fd = csock
	self.send_queue[self.send_queue_size].size = length
	self.send_queue[self.send_queue_size].sent = bytesSent

	self.send_queue_size = self.send_queue_size + 1
end

---@param csock INT
function SOCKET:CleanSendQueue(csock)
	for i = 0, self.send_queue_size - 1 do
		local ssq = self.send_queue[i]

		if ssq.fd == csock then
			self:RemoveFromSendQueue(i)
			return
		end
	end
end

---@param id INT # index!!!
function SOCKET:RemoveFromSendQueue(id)
	local buff, len = self.send_queue[id].buff, self.send_queue[id].size

	self:ClearSendQueueBuffer(buff, len)

	self.send_queue_size = self.send_queue_size - 1
	self.send_queue[id] = self.send_queue[self.send_queue_size]
end

---@param csock INT
function SOCKET:SendQueueData(csock)
	for i = 0, self.send_queue_size - 1 do
		local ssq = self.send_queue[i]
		if ssq.fd == csock then
			local length = ssq.size - ssq.sent

			if length < 0 then
				return error('ssq.size < ssq.sent')
			end

			local sendLength = MAX_SEND_DATA_SIZE < 0 and length or length < MAX_SEND_DATA_SIZE and length or
				MAX_SEND_DATA_SIZE

			local bytesSent = self:Send(csock, ssq.buff + ssq.sent, sendLength, 0)

			if length == bytesSent then
				self:RemoveFromSendQueue(i)
			elseif bytesSent < 0 then
				local errno = ffi.errno()

				if errno ~= EAGAIN and errno ~= EWOULDBLOCK then
					---Then we have to try to send it later
					error('Could not send data from SendQueueData')
				end
			else
				ssq.sent = ssq.sent + bytesSent
			end

			return
		end
	end
end

function SOCKET:Debug()
	local i = 0
	for _ in pairs(SEND_ANCHOR) do
		i = i + 1
	end

	print('String buffers in SEND_ANCHOR:', i)
end

---@type fun() : LuaTCPSocket
---@diagnostic disable-next-line: assign-type-mismatch
local Socket = ffi.metatype('LuaTCPSocket', SOCKET)

return Socket
