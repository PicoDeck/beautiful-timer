-- Fakes for the injected PicoDeck APIs (fs, json).
local fakes = {}

function fakes.fs()
    local fs = { files = {} }
    function fs.open(path, mode)
        if mode == "w" then fs.files[path] = "" end
        return { path = path }
    end
    function fs.write(h, s) fs.files[h.path] = (fs.files[h.path] or "") .. s; return #s end
    function fs.close(h) end
    function fs.readFile(path) return fs.files[path] end
    function fs.exists(path) return fs.files[path] ~= nil end
    function fs.delete(path) fs.files[path] = nil; return true end
    return fs
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = copy(x) end
    return o
end

function fakes.json()
    local j, store, n = {}, {}, 0
    function j.encode(t) n = n + 1; local tok = "json#" .. n; store[tok] = copy(t); return tok end
    function j.decode(s)
        if store[s] == nil then error("bad json") end
        return copy(store[s])
    end
    return j
end

return fakes
