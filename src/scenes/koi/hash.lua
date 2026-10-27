-- A deterministic hash of two integers to [0, 1): picocalc.noise.hash's
-- mixing in plain Lua, so the koi and the weather need no picocalc. The same
-- on the device's 32-bit integers and the host's 64-bit ones.
return function(x, y)
    local h = (x * 374761393 + y * 668265263) & 0xffffffff
    h = ((h ~ (h >> 13)) * 1274126177) & 0xffffffff
    h = h ~ (h >> 16)
    return (h >> 8) / 16777216
end
