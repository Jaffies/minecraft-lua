local ffi = require 'ffi'

---@class ffi.C
---@field malloc fun(size : INT) : POINTER
---@field free fun(p : POINTER)

ffi.cdef([[
	void *malloc(size_t size);
    void free(void* p);
]])
