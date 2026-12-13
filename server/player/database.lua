local function repack(ids, tks)
    local result, count = {}, 0
    for kind, value in pairs(ids) do
        count += 1
        result[count] = { kind, value }
    end

    for i = 1, #tks do
        count += 1
        result[count] = { 'hwid', tks[i] }
    end

    return result
end

---@class PlayerDB
local database = {}

function database.findLinks(ids, tks)
    local list = repack(ids, tks)
    local clauses, params = {}, {}
    for i = 1, #list do
        clauses[i] = '(`kind` = ? AND `value` = ?)'
        params[#params + 1] = list[i][1]
        params[#params + 1] = list[i][2]
    end

    local rows, err = mnr_sql.query('SELECT `user_id`, `kind`, `value` FROM `users_identifiers` WHERE '..table.concat(clauses, ' OR '), params)
    if err then
        error(('"findLinks" failed (mysql errno %d)'):format(err))
    end

    return rows or {}
end

function database.createUser(ids, tokens, maxCharacters, primaryKind)
    local list = repack(ids, tokens)
    local rows, params = {}, {}
    for i = 1, #list do
        rows[i] = '(LAST_INSERT_ID(), ?, ?)'
        params[#params + 1] = list[i][1]
        params[#params + 1] = list[i][2]
    end

    local success, err = mnr_sql.transaction({
        { query = 'INSERT INTO `users` (`last_login`) VALUES (NOW())', values = {} },
        { query = 'INSERT INTO `char_slots` (`user_id`, `slots`) VALUES (LAST_INSERT_ID(), ?)', values = { maxCharacters } },
        { query = 'INSERT INTO `users_identifiers` (`user_id`, `kind`, `value`) VALUES '..table.concat(rows, ', ')..' ON DUPLICATE KEY UPDATE `user_id` = `user_id`', values = params },
    })

    if not success then
        error(('createUser failed (mysql errno %s)'):format(tostring(err)), 0)
    end

    local userId, err2 = mnr_sql.scalar('SELECT `user_id` FROM `users_identifiers` WHERE `kind` = ? AND `value` = ? LIMIT 1', { primaryKind, ids[primaryKind] })
    if err2 then
        error(('"createUser/readback" failed (mysql errno %d)'):format(err2))
    end

    if not userId then
        error('createUser readback returned no user', 0)
    end

    return userId
end

function database.upsertIds(userId, knownRows, ids, tks)
    local known = {}
    for i = 1, #knownRows do
        known[knownRows[i].kind..'\0'..knownRows[i].value] = true
    end

    local list, values, params = repack(ids, tks), {}, {}
    for i = 1, #list do
        if not known[list[i][1]..'\0'..list[i][2]] then
            values[#values + 1] = '(?, ?, ?)'
            params[#params + 1] = userId
            params[#params + 1] = list[i][1]
            params[#params + 1] = list[i][2]
        end
    end

    if #values == 0 then return end

    local _, err = mnr_sql.prepare('INSERT INTO `users_identifiers` (`user_id`, `kind`, `value`) VALUES '..table.concat(values, ', ')..' ON DUPLICATE KEY UPDATE `user_id` = `user_id`', params)
    if err then
        error(('"upsertIds" failed (mysql errno %d)'):format(err))
    end
end

function database.getActiveBan(userIds)
    local marks = {}
    for i = 1, #userIds do
        marks[i] = '?'
    end

    local row, err = mnr_sql.single('SELECT `action_id`, `user_id`, `reason`, IF(`expiration` IS NULL, NULL, TIMESTAMPDIFF(SECOND, NOW(), `expiration`)) AS `remaining` FROM `users_mod_actions` WHERE `kind` = "ban" AND `revoked_at` IS NULL AND (`expiration` IS NULL OR `expiration` > NOW()) AND `user_id` IN ('..table.concat(marks, ', ')..') ORDER BY (`expiration` IS NULL) DESC, `expiration` DESC LIMIT 1', userIds)
    if err then
        error(('"getActiveBan" failed (mysql errno %d)'):format(err))
    end

    return row
end

local SEARCH_USER = 'SELECT `user_id` FROM `users_identifiers` WHERE `kind` = ? AND `value` = ? LIMIT 1'
function database.searchUser(kind, value)
    return mnr_sql.scalar(SEARCH_USER, { kind, value })
end

local UPSERT_USER = 'INSERT INTO `users` (`license`, `license2`, `fivem`, `steam`, `discord`) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE `license` = COALESCE(VALUES(`license`), `license`), `fivem` = COALESCE(VALUES(`fivem`), `fivem`), `steam` = COALESCE(VALUES(`steam`), `steam`), `discord` = COALESCE(VALUES(`discord`), `discord`)'
local GET_USER_ID = 'SELECT `userId` FROM `users` WHERE `license2` = ? LIMIT 1'
local CREATE_SLOTS = 'INSERT IGNORE INTO `char_slots` (`userId`, `slots`) VALUES (?, ?)'
function database.userLogin(identifiers, maxCharacters)
    mnr_sql.prepare(UPSERT_USER, { identifiers.license, identifiers.license2, identifiers.fivem, identifiers.steam, identifiers.discord })

    local userId = mnr_sql.scalar(GET_USER_ID, { identifiers.license2 })

    if not userId then
        return false
    end

    mnr_sql.prepare(CREATE_SLOTS, { userId, maxCharacters })

    return userId
end

local GET_SLOTS = 'SELECT `slots` FROM `char_slots` WHERE `userId` = ? LIMIT 1'
function database.getUserSlots(userId)
    local slots = mnr_sql.scalar(GET_SLOTS, { userId })

    if not slots then
        return false
    end

    return slots
end

local GET_CHARACTERS = 'SELECT `charId`, `slot`, `firstname`, `lastname`, `gender`, `origin`, `birthdate` FROM `characters` WHERE `userId` = ? AND `slot` <= ? ORDER BY `slot` ASC'
function database.getUserCharacters(userId, slots)
    local rows = mnr_sql.query(GET_CHARACTERS, { userId, slots }) or {}

    local characters = {}
    for i = 1, slots do
        characters[i] = false
    end

    for _, row in ipairs(rows) do
        characters[row.slot] = { charId = row.charId, firstname = row.firstname, lastname = row.lastname, gender = row.gender, origin = row.origin, birthdate = mnr.timestamp.unix(row.birthdate) }
    end

    return characters
end

local GET_CHARACTER = 'SELECT `charId`, `firstname`, `lastname`, `gender`, `origin`, `birthdate` FROM `characters` WHERE `userId` = ? AND `slot` = ? LIMIT 1'
function database.getCharacter(userId, slot)
    local res = mnr_sql.single(GET_CHARACTER, { userId, slot })

    if not res then
        return false, false
    end

    return res.charId, { firstname = res.firstname, lastname = res.lastname, gender = res.gender, origin = res.origin, birthdate = mnr.timestamp.unix(res.birthdate) }
end

local ADD_CHARACTER = 'INSERT INTO `characters` (`userId`, `slot`, `firstname`, `lastname`, `gender`, `origin`, `birthdate`) VALUES (?, ?, ?, ?, ?, ?, ?)'
function database.addCharacter(userId, slot, char)
    local charId = mnr_sql.prepare(ADD_CHARACTER, { userId, slot, char.firstname, char.lastname, char.gender, char.origin, mnr.timestamp.string(char.birthdate, false) })

    return charId
end

local GET_FLAGS = 'SELECT `dead`, `jail`, `cuff`, `anim` FROM `char_flags` WHERE `charId` = ? LIMIT 1'
function database.getFlags(charId)
    local res = mnr_sql.single(GET_FLAGS, { charId })

    if not res then
        return false
    end

    for name, state in pairs(res) do
        res[name] = state == 1
    end

    return res
end

local SAVE_FLAGS = 'INSERT INTO `char_flags` (`charId`, `dead`, `jail`, `cuff`, `anim`) VALUES (:charId, :dead, :jail, :cuff, :anim) ON DUPLICATE KEY UPDATE `dead` = :dead, `jail` = :jail, `cuff` = :cuff, `anim` = :anim'
function database.saveFlags(charId, flags)
    if not flags then return end

    local data = {
        charId = charId,
        dead = flags.dead and 1 or 0,
        jail = flags.jail and 1 or 0,
        cuff = flags.cuff and 1 or 0,
        anim = flags.anim and 1 or 0,
    }

    mnr_sql.prepare(SAVE_FLAGS, data)
end

local GET_STATUS = 'SELECT `health`, `armour`, `hunger`, `thirst`, `stress` FROM `char_status` WHERE `charId` = ? LIMIT 1'
function database.getStatus(charId)
    return mnr_sql.single(GET_STATUS, { charId })
end

local SAVE_STATUS = 'INSERT INTO `char_status` (`charId`, `health`, `armour`, `hunger`, `thirst`, `stress`) VALUES (?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE `health` = VALUES(`health`), `armour` = VALUES(`armour`), `hunger` = VALUES(`hunger`), `thirst` = VALUES(`thirst`), `stress` = VALUES(`stress`)'
function database.saveStatus(charId, data)
    mnr_sql.prepare(SAVE_STATUS, { charId, data.health, data.armour, data.hunger, data.thirst, data.stress })
end

local GET_GROUPS = 'SELECT `slot`, `kind`, `name`, `grade`, `duty` FROM `char_groups` WHERE `charId` = ? ORDER BY `slot` ASC'
function database.getGroups(charId)
    return mnr_sql.query(GET_GROUPS, { charId })
end

local SAVE_GROUP = 'INSERT INTO `char_groups` (`charId`, `slot`, `kind`, `name`, `grade`, `duty`) VALUES (?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE `kind` = VALUES(`kind`), `name` = VALUES(`name`), `grade` = VALUES(`grade`), `duty` = VALUES(`duty`)'
function database.saveGroup(charId, slot, data)
    mnr_sql.prepare(SAVE_GROUP, { charId, slot, data.kind, data.name, data.grade, data.duty and 1 or 0 })
end

local DELETE_GROUP_SLOT = 'DELETE FROM `char_groups` WHERE `charId` = ? AND `slot` = ?'
function database.deleteGroupBySlot(charId, slot)
    mnr_sql.prepare(DELETE_GROUP_SLOT, { charId, slot })
end

local DELETE_GROUP = 'DELETE FROM `char_groups` WHERE `charId` = ? AND `name` = ?'
function database.deleteGroupByName(charId, name)
    mnr_sql.prepare(DELETE_GROUP, { charId, name })
end

local SET_GRADE = 'UPDATE `char_groups` SET `grade` = ? WHERE `charId` = ? AND `slot` = ?'
function database.setGrade(charId, slot, grade)
    mnr_sql.prepare(SET_GRADE, { grade, charId, slot })
end

local SET_DUTY = 'UPDATE `char_groups` SET `duty` = ? WHERE `charId` = ? AND `slot` = ?'
function database.setDuty(charId, slot, duty)
    mnr_sql.prepare(SET_DUTY, { duty and 1 or 0, charId, slot })
end

local GET_MONEY = 'SELECT `money`, `bank`, `black_money` FROM `char_money` WHERE `charId` = ? LIMIT 1'
function database.getMoney(charId)
    return mnr_sql.single(GET_MONEY, { charId })
end

local SAVE_MONEY = 'INSERT INTO `char_money` (`charId`, `money`, `bank`, `black_money`) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE `money` = VALUES(`money`), `bank` = VALUES(`bank`), `black_money` = VALUES(`black_money`)'
function database.saveMoney(charId, data)
    mnr_sql.prepare(SAVE_MONEY, { charId, data.money, data.bank, data.black_money })
end

local GET_DOCS = 'SELECT `type`, `issued`, `expiry` FROM `char_docs` WHERE `charId` = ?'
function database.getDocs(charId)
    local rows = mnr_sql.query(GET_DOCS, { charId }) or {}
    local result = {}
    for _, row in ipairs(rows) do
        result[row.type] = { issued = mnr.timestamp.unix(row.issued), expiry = row.expiry and mnr.timestamp.unix(row.expiry) or nil }
    end

    return result
end

local SAVE_DOC = 'INSERT INTO `char_docs` (`charId`, `type`, `issued`, `expiry`) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE `expiry` = VALUES(`expiry`)'
function database.addDoc(charId, docType, issued, expiry)
    mnr_sql.prepare(SAVE_DOC, { charId, docType, mnr.timestamp.string(issued, false), expiry and mnr.timestamp.string(expiry, false) or nil })
end

local DELETE_DOC = 'DELETE FROM `char_docs` WHERE `charId` = ? AND `type` = ?'
function database.removeDoc(charId, docType)
    mnr_sql.prepare(DELETE_DOC, { charId, docType })
end

return database