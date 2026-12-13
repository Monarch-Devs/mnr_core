---@class MnrGroupsDatabase
local database = {}

local GET_GROUPS_NAMES = 'SELECT `name` FROM `groups`'
function database.getGroupsNames()
    local result = mnr_sql.query(GET_GROUPS_NAMES)

    if not result then
        return false
    end

    local groupNames = {}
    for _, row in ipairs(result) do
        groupNames[row.name] = true
    end

    return groupNames
end

local ADD_GROUP = 'INSERT INTO `groups` (`name`, `label`, `kind`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `label` = VALUES(`label`), `kind` = VALUES(`kind`)'
function database.addGroup(name, label, kind)
    mnr_sql.prepare(ADD_GROUP, { name, label, kind })
end

local DELETE_GROUP = 'DELETE FROM `groups` WHERE `name` = ?'
function database.deleteGroup(name)
    mnr_sql.prepare(DELETE_GROUP, { name })
end

local GET_GROUP_GRADES = 'SELECT `grade` FROM `group_grades` WHERE `group_name` = ?'
function database.getGroupGrades(name)
    local result = mnr_sql.query(GET_GROUP_GRADES, { name })
    if not result then
        return false
    end

    local grades = {}
    for _, row in ipairs(result) do
        grades[row.grade] = true
    end

    return grades
end

local ADD_GRADES = 'INSERT INTO `group_grades` (`group_name`, `grade`, `label`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `label` = VALUES(`label`)'
function database.addGrades(name, grades)
    local queries = {}

    for level, grade in pairs(grades) do
        queries[#queries + 1] = { query = ADD_GRADES, values = { name, level, grade.label } }
    end

    mnr_sql.transaction(queries)
end

local DELETE_GRADE = 'DELETE FROM `group_grades` WHERE `group_name` = ? AND `grade` = ?'
function database.deleteGrade(name, grade)
    mnr_sql.prepare(DELETE_GRADE, { name, grade })
end

local GET_CHAR_GROUPS = 'SELECT `char_id`, `grade` FROM `char_groups` WHERE `name` = ?'
function database.getCharGroups(name)
    return mnr_sql.query(GET_CHAR_GROUPS, { name })
end

local UPDATE_CHAR_GROUP_GRADE = 'UPDATE `char_groups` SET `grade` = ? WHERE `char_id` = ? AND `name` = ?'
function database.updateCharGroupGrade(charId, name, grade)
    mnr_sql.prepare(UPDATE_CHAR_GROUP_GRADE, { grade, charId, name })
end

local GET_FUNDS = 'SELECT `money`, `bank`, `black_money` FROM `group_funds` WHERE `name` = ? LIMIT 1'
function database.getFunds(name)
    return mnr_sql.single(GET_FUNDS, { name })
end

local SAVE_FUNDS = 'INSERT INTO `group_funds` (`name`, `money`, `bank`, `black_money`) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE `money` = VALUES(`money`), `bank` = VALUES(`bank`), `black_money` = VALUES(`black_money`)'
function database.saveFunds(name, data)
    mnr_sql.prepare(SAVE_FUNDS, { name, data.money, data.bank, data.black_money })
end

return database