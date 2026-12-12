local ADAPTIVE_CARD = GetConvarBool('mnr:adaptiveCard', true) and GetResourceState('mnr_adaptivecard') == 'started'
local maxCharacters = GetConvarInt('mnr:maxCharacters', 2)

local config = require 'config.server'

local MnrGroups = require 'server.groups.registry'
local playersCache = require 'server.player.registry'
local utils = require 'server.player.utils'
local db = require 'server.player.database'
local MnrPlayer = require 'server.player.class'

GlobalState:set('MaxClients', GetConvarInt('sv_maxclients', 48), true)
GlobalState:set('OnlinePlayers', 0, true)

local function login(tempId, name, deferrals)
    deferrals.update(mnr.i18n('deferrals_checks_data', name))

    local ids, tks = utils.getIdentifiers(tempId)
    if not ids.license2 then
        Wait(0)
        deferrals.done(mnr.i18n('deferrals_missing_ids'))
        return
    end

    ---@todo create & update or load & update user
    if not userId then
        Wait(0)
        deferrals.done(mnr.i18n('deferrals_login_error'))
        return
    end

    ---@todo search if is banned
    if ban then
        Wait(0)
        deferrals.done(mnr.i18n('deferrals_banned_card'))
        return
    end

    playersCache.addQueue(tempId, userId)

    Wait(0)

    deferrals.done()
end

---@param name string The name of the connecting player
---@param deferrals FiveMConnectingDeferrals
local function onPlayerConnecting(name, _, deferrals)
    local tempId = source

    deferrals.defer()

    Wait(0)

    if GlobalState.OnlinePlayers >= GlobalState.MaxClients then
        deferrals.done(mnr.i18n('deferrals_server_full'))
        return
    end

    ---@todo implement logic for SERVER_LOCK
    if SERVER_LOCK then
        deferrals.done(mnr.i18n('deferrals_server_lock'))
        return
    end

    if ADAPTIVE_CARD then
        exports.mnr_adaptivecard:PresentCard(name, deferrals, function(accepted)
            if not accepted then
                return
            end

            login(tempId, name, deferrals)
        end)
        return
    end

    login(tempId, name, deferrals)
end

AddEventHandler('playerConnecting', onPlayerConnecting)

---@param tempId string
local function onPlayerJoining(tempId)
    local src = source
    local loginId = tonumber(tempId)
    local userId = playersCache.getQueue(loginId)

    if not userId then
        DropPlayer(src, 'Session error, please reconnect.')
        return
    end

    playersCache.addPlayer(src, MnrPlayer.new(userId, src))
    playersCache.addUserLink(src, userId)
    playersCache.removeQueue(loginId)

    GlobalState.OnlinePlayers += 1
end

AddEventHandler('playerJoining', onPlayerJoining)

-- Callback to get the characters and slots for a user
---@param source number
---@return number | boolean, table | boolean
mnr.rpc.handle('mnr_core:server:GetCharacters', function(source)
    local player = playersCache.getPlayer(source)
    if not player then
        return false, false
    end

    local userId = player.userId
    local slots = db.getUserSlots(userId) or maxCharacters
    local characters = db.getUserCharacters(userId, slots)

    return slots, characters
end)

-- Callback to validate character data and create a new character
---@param source number
---@param character table
---@param slot number
---@return number | false, string?
mnr.rpc.handle('mnr_core:server:CreateCharacter', function(source, character, slot)
    local player = playersCache.getPlayer(source)
    if not player then
        return false, 'no_player'
    end

    local userId = player.userId
    local slots = db.getUserSlots(userId) or maxCharacters
    local characters = db.getUserCharacters(userId, slots)

    if slot > slots or slot < 1 then
        return false, 'invalid_slot'
    end

    if characters[slot] then
        return false, 'slot_taken'
    end

    local data = utils.checkCharacter(character)
    if not data then
        return false, 'invalid_data'
    end

    local charId = db.addCharacter(userId, slot, data)
    if not charId then
        return false, 'creation_failed'
    end

    return charId, nil
end)

-- Callback to select a character and load its data
---@param source number
---@param slot number
---@return boolean loaded
mnr.rpc.handle('mnr_core:server:SelectCharacter', function(source, slot)
    local player = playersCache.getPlayer(source)
    if not player or type(slot) ~= 'number' then
        return false
    end

    local success, err = player:loadChar(slot)
    if not success then
        ---@todo print of error
        return false
    end

    playersCache.addCharLink(source, player.charId)

    for _, data in ipairs(player.groups or {}) do
        if type(data) == 'table' then
            local group = MnrGroups.get(data.name)
            if group then
                group.online[player.charId] = source
            end
        end
    end

    return true
end)

local function onPlayerDropped(reason)
    local src = source

    GlobalState.OnlinePlayers -= 1

    local player = playersCache.getPlayer(src)
    if not player then
        return
    end

    player:saveChar()

    for _, data in ipairs(player.groups or {}) do
        if type(data) == 'table' then
            local group = MnrGroups.get(data.name)
            if group then
                group.online[player.charId] = nil
            end
        end
    end

    playersCache.removePlayer(src)

    TriggerEvent('mnr:server:OnPlayerDropped', src)
end

AddEventHandler('playerDropped', onPlayerDropped)

---@todo Make this function more modular integrating internal functions in class and call everything here
mnr.cronjob(('*/%d * * * *'):format(config.interval), function()
    for _, player in pairs(playersCache.getAllPlayers()) do
        player:degradeStatus()
    end
end)

-- Function to take data from specific fields/subfields of a player (What frameworks didn't done for years)
---@param source number The source of the player
---@param field string The field of player class (bio, money, etc.)
---@param sub? string The subfield of player class (firstname, bank, etc.)
---@return unknown | false value The value contained in the field/subfield
local function getPlayerData(source, field, sub)
    local src = source

    local player = playersCache.getPlayer(src)
    if not player then
        return false
    end

    if not sub then
        return player[field] and player[field] or false
    else
        return type(player[field]) == 'table' and player[field][sub] or false
    end
end

---@section PLAYER EXPORTS

exports('GetPlayerData', getPlayerData)

exports('GetPlayerByCharId', function(charId)
    return playersCache.getByCharId(charId)
end)

exports('GetPlayerByUserId', function(userId)
    return playersCache.getByUserId(userId)
end)

---@param src number
---@param moneyType string
---@return number
exports('GetPlayerMoney', function(src, moneyType)
    local player = playersCache.getPlayer(src)
    return player and player:getMoney(moneyType) or 0
end)

---@param src number
---@param moneyType string
---@param amount number
---@param operator? '+' | '-'
---@return boolean
exports('SetPlayerMoney', function(src, moneyType, amount, operator)
    local player = playersCache.getPlayer(src)

    return player and player:setMoney(moneyType, amount, operator) or false
end)

---@param src number
---@param cat string
---@param name string
---@param grade number
---@return boolean
exports('AddPlayerGroup', function(src, cat, name, grade)
    local player = playersCache.getPlayer(src)
    if not player then
        return false
    end

    return player:addGroup(cat, name, grade)
end)

---@param src number
---@param slot number
---@return boolean
exports('RemovePlayerGroup', function(src, slot)
    local player = playersCache.getPlayer(src)
    if not player then
        return false
    end

    return player:removeGroup(slot)
end)

---@param src number
---@param slot number
---@param grade number
---@return boolean
exports('SetPlayerGrade', function(src, slot, grade)
    local player = playersCache.getPlayer(src)
    if not player then
        return false
    end

    return player:setGrade(slot, grade)
end)

---@param src number
---@param slot number
---@param duty boolean
---@return boolean
exports('SetPlayerDuty', function(src, slot, duty)
    local player = playersCache.getPlayer(src)
    if not player then
        return false
    end

    return player:setDuty(slot, duty)
end)

---@param src number
---@param name string
---@param value number
---@param operator? '+' | '-'
---@return boolean
exports('SetPlayerStatus', function(src, name, value, operator)
    local player = playersCache.getPlayer(src)

    return player and player:setStatus(name, value, operator) or false
end)

---@param src number
---@param name string
---@return number | false
exports('GetPlayerStatus', function(src, name)
    local player = playersCache.getPlayer(src)
    if not player or not player.status then
        return false
    end

    return player.status[name]
end)

---@return table<number, MnrPlayer>
exports('GetOnlinePlayers', function()
    return playersCache.getAllPlayers()
end)

---@param src number
---@return boolean
exports('IsPlayerLoaded', function(src)
    local player = playersCache.getPlayer(src)
    return player ~= nil and player.charId ~= nil
end)