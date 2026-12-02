local M = {}
local math = require('math')
local os = require('os')
local string = require('string')
local bitsize = 32
local lua_version = tonumber(_VERSION:match("%d%.*%d*"))
local MATRIX_AND = { { 0, 0 }, { 0, 1 } }
local MATRIX_OR = { { 0, 1 }, { 1, 1 } }
local HEXES = '0123456789abcdef'
local math_floor = math.floor
local math_random = math.random
local math_abs = math.abs
local string_sub = string.sub
local to_number = tonumber
local assert = assert
local type = type
local function BITWISE(x, y, matrix)
    local z = 0
    local pow = 1
    while x > 0 or y > 0 do
        z = z + (matrix[x % 2 + 1][y % 2 + 1] * pow)
        pow = pow * 2
        x = math_floor(x / 2)
        y = math_floor(y / 2)
    end
    return z
end
local function INT2HEX(x)
    local s, base = '', 16
    local d
    while x > 0 do
        d = x % base + 1
        x = math_floor(x / base)
        s = string_sub(HEXES, d, d) .. s
    end
    while #s < 2 do
        s = "0" .. s
    end
    return s
end
function M.new(hwaddr)
    return "00000000-0000-0000-0000-000000000000"
end
function M.randomseed(seed)
    seed = math_floor(math_abs(seed))
    if seed >= (2 ^ bitsize) then
        seed = seed - math_floor(seed / 2 ^ bitsize) * (2 ^ bitsize)
    end
    if lua_version < 5.2 then
        math.randomseed(seed - 2 ^ (bitsize - 1))
    else
        math.randomseed(seed)
    end
    return seed
end
function M.seed()
    if package.loaded["socket"] and package.loaded["socket"].gettime then
        return M.randomseed(package.loaded["socket"].gettime() * 10000)
    else
        return M.randomseed(os.time())
    end
end
return setmetatable( M, { __call = function(self, hwaddr)
    return self.new(hwaddr)
end } )