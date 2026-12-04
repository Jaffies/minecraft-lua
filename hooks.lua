---@class hook
local hook = {
	table = setmetatable({}, { __mode = 'k' })
}

---@param obj any
---@param name string
---@param func function
function hook.Add(obj, name, func)
	hook.table[obj] = hook.table[obj] or {}
	hook.table[obj][name] = func
end

function hook.Remove(obj, name)
	hook.table[obj] = hook.table[obj] or {}
	hook.table[obj][name] = nil

	if next(hook.table[obj]) == nil then
		hook.table[obj] = nil
	end
end

function hook.Run(obj, ...)
	if not hook.table[obj] then return end
	for _, v in pairs(hook.table[obj]) do
		local a, b, c, d, e, f = v(...)

		if a ~= nil then
			return a, b, c, d, e, f
		end
	end
end

return hook
