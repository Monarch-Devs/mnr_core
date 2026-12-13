local sanitizer = require 'config.sanitizer'

local KINDS = { license = true, license2 = true, fivem = true, steam = true, discord = true }

local utils = {}

-- Function that checks strings to avoid blacklisted characters (2h to do it, DON'T TOUCH AND DON'T STEAL)
---@param str string The string to check
local function isValidName(str)
    for _, code in utf8.codes(str) do
        if code <= 0x1F or sanitizer[code] then
            return false
        end
    end

    return true
end

-- Safe string truncator
local function safeTruncate(str, maxBytes)
    if type(str) ~= 'string' then
        return ''
    end

    if #str <= maxBytes then
        return str
    end

    local ok, cut = pcall(utf8.offset, str, maxBytes + 1)
    if ok and cut then
        return str:sub(1, cut - 1)
    end

    for i = maxBytes, 1, -1 do
        if (str:byte(i) & 0xC0) ~= 0x80 then
            return str:sub(1, i)
        end
    end

    return ''
end

---@param tempId string
---@return MnrUserIdentifiers, MnrUserHwIdentifiers
function utils.getIdentifiers(tempId)
    local ids = {}
    for _, identifier in ipairs(GetPlayerIdentifiers(tempId)) do
        local kind = identifier:match('^([%w]+):')
        if kind and KINDS[kind] then
            ids[kind] = identifier
        end
    end

    local tks, present = {}, {}
    for i = 0, GetNumPlayerTokens(tempId) - 1 do
        local token = GetPlayerToken(tempId, i)
        if not present[token] then
            present[token] = true
            tks[#tks + 1] = token
        end
    end

    present = nil

    return ids, tks
end

-- Character Validator
function utils.checkCharacter(data)
    local REQUIRED_FIELDS = { 'firstname', 'lastname', 'gender', 'origin', 'birthdate' }
    for _, name in pairs(REQUIRED_FIELDS) do
        if data[name] == nil or type(data[name]) ~= 'string' or data[name]:match('^%s*$') then
            return false
        end
    end

    if data.gender ~= 'M' and data.gender ~= 'F' and data.gender ~= 'X' then
        return false
    end

    if not isValidName(data.firstname) or not isValidName(data.lastname) then
        return false
    end

    local y, m, d
    if data.birthdate:match('^%d%d%d%d%-%d%d%-%d%d$') then
        y, m, d = data.birthdate:match('(%d%d%d%d)%-(%d%d)%-(%d%d)')
    elseif data.birthdate:match('^%d%d/%d%d/%d%d%d%d$') then
        d, m, y = data.birthdate:match('(%d%d)/(%d%d)/(%d%d%d%d)')
    else
        return false
    end

    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or not m or not d then
        return false
    end

    local timestamp = os.time({ year = y, month = m, day = d })
    if not timestamp then
        return false
    end

    local now = os.time()
    local age = (now - timestamp) / (365.25 * 24 * 3600)
    if age < 18 or age > 99 then
        return false
    end

    return {
        firstname = safeTruncate(data.firstname, 50),
        lastname = safeTruncate(data.lastname, 50),
        gender = data.gender,
        origin = safeTruncate(data.origin, 50),
        birthdate = ('%04d-%02d-%02d'):format(y, m, d),
    }
end

return utils