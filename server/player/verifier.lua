local database = require 'server.player.database'

local STRONG, HWID, THRESHOLD = 3, 2, 5
local INFLIGHT_TTL = 60

local ALLOWED = { license = true, license2 = true, fivem = true, steam = true, discord = true }

local PRIMARY = GetConvar('mnr:primary_auth', 'license2')
if not ALLOWED[PRIMARY] then
    print(('^3[mnr_core] invalid mnr:primary_auth "%s", fallback to license2^0'):format(PRIMARY))
    PRIMARY = 'license2'
end

local MIN_IDS = mnr.num.clamp(GetConvarInt('mnr:min_ids_auth', 3), 1, 6)
local MAX_CHARACTERS = GetConvarInt('mnr:maxCharacters', 2)

local inflight = {}

local function resolve(rows, primaryValue)
    local users, owner = {}, nil

    for _, row in ipairs(rows) do
        local user = users[row.user_id]
        if not user then
            user = { id = row.user_id, score = 0 }
            users[row.user_id] = user
        end

        if row.kind == PRIMARY and row.value == primaryValue then
            owner = user
        elseif row.kind == 'hwid' then
            user.score += HWID
        else
            user.score += STRONG
        end
    end

    local confirmed = {}
    for _, user in pairs(users) do
        if user ~= owner and user.score >= THRESHOLD then
            confirmed[#confirmed + 1] = user
        end
    end

    table.sort(confirmed, function(a, b)
        return a.score > b.score
    end)

    if owner then
        return owner.id, confirmed
    end

    if #confirmed == 0 then
        return nil, confirmed
    end

    if #confirmed > 1 and confirmed[1].score == confirmed[2].score then
        return false, confirmed
    end

    return confirmed[1].id, { table.unpack(confirmed, 2) }
end

---@return table
local function run(ids, tks)
    local primaryValue = ids[PRIMARY]
    if not primaryValue then
        return { ok = false, reason = 'deferrals_missing_primary', args = { PRIMARY } }
    end

    local present = #tks > 0 and 1 or 0
    for _ in pairs(ids) do
        present += 1
    end

    if present < MIN_IDS then
        return { ok = false, reason = 'deferrals_min_ids', args = { MIN_IDS } }
    end

    local rows = database.findLinks(ids, tks)
    local identity, linked = resolve(rows, primaryValue)

    if identity == false then
        return { ok = false, reason = 'deferrals_link_ambiguous' }
    end

    if identity then
        database.upsertIds(identity, rows, ids, tks)
    else
        identity = database.createUser(ids, tks, MAX_CHARACTERS, PRIMARY)
    end

    local toCheck = { identity }
    for _, user in ipairs(linked) do
        toCheck[#toCheck + 1] = user.id
    end

    local ban = database.getActiveBan(toCheck)
    if ban then
        return { ok = false, reason = 'deferrals_banned_card', args = { ban.reason, ban.remaining } }
    end

    return { ok = true, userId = identity }
end

local verifier = {}

function verifier.connect(ids, tks)
    local key = ids[PRIMARY]

    if key then
        local started = inflight[key]
        if started and os.time() - started < INFLIGHT_TTL then
            return { ok = false, reason = 'deferrals_busy' }
        end
        inflight[key] = os.time()
    end

    local success, result = pcall(run, ids, tks)

    if key then
        inflight[key] = nil
    end

    if not success then
        return { ok = false, reason = 'deferrals_login_error' }
    end

    return result
end

return verifier