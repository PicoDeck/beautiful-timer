-- Stores the timer's snapshot on disk. The snapshot is opaque here;
-- Timer.restore validates it.

local Session = {}
Session.__index = Session

function Session.new(fs, json, path)
    return setmetatable({ fs = fs, json = json, path = path }, Session)
end

function Session:save(snap)
    local h = self.fs.open(self.path, "w")
    if not h then return false end
    self.fs.write(h, self.json.encode(snap))
    self.fs.close(h)
    return true
end

function Session:load()
    if not self.fs.exists(self.path) then return nil end
    local text = self.fs.readFile(self.path)
    if type(text) ~= "string" then return nil end
    local ok, snap = pcall(self.json.decode, text)
    if ok and type(snap) == "table" then return snap end
    return nil
end

function Session:clear()
    if self.fs.exists(self.path) then self.fs.delete(self.path) end
end

return Session
