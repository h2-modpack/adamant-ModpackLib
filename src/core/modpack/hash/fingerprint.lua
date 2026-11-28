-- The 12-character display fingerprint of a canonical hash string.
local BASE62 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

local function encodeBase62(n)
    if n == 0 then return "0" end
    local result = ""
    while n > 0 do
        local idx = (n % 62) + 1
        result = string.sub(BASE62, idx, idx) .. result
        n = math.floor(n / 62)
    end
    return result
end

local function hashChunk(str, seed, multiplier)
    local h = seed
    for i = 1, #str do
        h = (h * multiplier + string.byte(str, i)) % 1073741824
    end
    return h
end

local function encodeBase62Fixed(n, width)
    local s = encodeBase62(n)
    while #s < width do s = "0" .. s end
    return s
end

local function fingerprint(str)
    local h1 = hashChunk(str, 5381, 33)
    local h2 = hashChunk(str, 52711, 37)
    return encodeBase62Fixed(h1, 6) .. encodeBase62Fixed(h2, 6)
end

return fingerprint
