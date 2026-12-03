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

---@class ffi.C
---@field socket fun(domain: SOCKET_DOMAIN, type : SOCKET_TYPE, protocol : INT) : INT
---@field close fun(fd : INT) : INT
---@field htons fun(short : INT) : INT
---@field inet_aton fun(cp : string, inp : in_addr) : INT
---@field connect fun(socket : INT, address : sockaddr, address_len : INT) : INT
---@field bind fun(socket : INT, address : sockaddr, address_len : INT) : INT
---@field listen fun(socket : INT, backlog : INT) : INT
---@field setsockopt fun(sockfd : INT, level : LEVELS, optname : OPTNAMES, optval : any, optlen : INT)
---@field epoll_create fun(size : INT) : INT
---@field fcntl fun(fd : INT, op : FCNTL_OPTION, ...) : INT
---@field accept fun(sock : INT, sockaddr : any, socklen : INT)
---@field recv fun(sockfd : INT, buff : any, size : INT, flags : INT) : INT
---@field send fun(sockfd : INT, buff : any, size : INT, flags : INT) : INT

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

	typedef struct {
		struct sockaddr_in* addr;
		int sfd;
		int epoll;
	} LuaTCPSocket;

	int setsockopt(int sockfd, int level, int optname, const void* optval, unsigned int optlen);
	int epoll_create(int size);
	int fcntl(int fd, int op, ...);
	int accept(int sockfd, struct sockaddr * addr, unsigned int* addrlen);
	size_t recv(int sockfd, void* buf, size_t size, int flags);
	size_t send(int sockfd, void* buf, size_t size, int flags);
]])

---@class ffi.C : ffi.namespace*
local c = ffi.C

---@class LuaTCPSocket : ffi.cdata*
---@field addr sockaddr_in?
---@field sfd INT
---@field poll INT
local SOCKET = {}

SOCKET.__new = function(type)
	---@class LuaTCPSocket
	local tcpSocket = ffi.new(type)

	local sfd = c.socket(2, 1, 0)

	if sfd < 0 then
		return error(string.format('Couldnt create socket, error number is %i', ffi.errno()))
	end

	tcpSocket.sfd = sfd

	if c.setsockopt(sfd, 1, 2, ffi.new('int[1]', { 1 }), ffi.sizeof('int') or 0) < 0 then
		error(string.format('Error, could not set socket option `SO_REUSEADDR` for socket, errno is %i', ffi.errno()))
	end

	return tcpSocket
end

SOCKET.__index = SOCKET

function SOCKET:Connect()
end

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

---@param backlog INT
function SOCKET:Listen(backlog)
	if c.listen(self.sfd, backlog) ~= 0 then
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
---@param buffer any
---@param size INT
---@param flags INT
---@return INT
function SOCKET:Recv(csock, buffer, size, flags)
	return c.recv(csock, buffer, size, flags)
end

---@param csock INT
---@param buffer any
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

---@type fun() : LuaTCPSocket
---@diagnostic disable-next-line: assign-type-mismatch
local Socket = ffi.metatype('LuaTCPSocket', SOCKET)

return Socket
