local ADAPTIVE_CARD = GetConvarBool('mnr:adaptiveCard', true) and GetResourceState('mnr_adaptivecards') == 'started'
local maxCharacters = GetConvarInt('mnr:maxCharacters', 2)

local config = require 'config.server'

local MnrGroups = require 'server.groups.registry'

local utils = require 'server.player.utils'
local MnrPlayer = require 'server.player.class'
local database = require 'server.player.database'
local registry = require 'server.player.registry'
local verifier = require 'server.player.verifier'

GlobalState:set('MaxClients', GetConvarInt('sv_maxclients', 48), true)
GlobalState:set('OnlinePlayers', 0, true)                                   ---@todo consider #GetPlayers()

local function login(tempId, name, deferrals)
    deferrals.update(mnr.i18n('deferrals_checks_data', name))

    local success, result = xpcall(function()
        local ids, tks = utils.getIdentifiers(tempId)

        return verifier.connect(ids, tks)
    end, debug.traceback)

    Wait(0)

    if not success then
        deferrals.done(mnr.i18n('deferrals_login_error'))
        return
    end

    if not result.ok then
        deferrals.done(mnr.i18n(result.reason, table.unpack(result.args or {})))
        return
    end

    registry.addQueue(tempId, result.userId)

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
        exports.mnr_adaptivecards:PresentCard(name, deferrals, function(accepted)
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
    local userId = registry.getQueue(loginId)

    if not userId then
        DropPlayer(src, 'Session error, please reconnect.')
        return
    end

    registry.addPlayer(src, MnrPlayer.new(userId, src))
    registry.addUserLink(src, userId)
    registry.delQueue(loginId)

    ---@todo Notify client about login to stop loadingscreen and start multicharacter

    GlobalState.OnlinePlayers += 1
end

AddEventHandler('playerJoining', onPlayerJoining)

-- Callback to get the characters and slots for a user
---@param source number
---@return number | boolean, table | boolean
mnr.rpc.handle('mnr_core:server:GetCharacters', function(source)
    local player = registry.getPlayer(source)
    if not player then
        return false, false
    end

    local userId = player.userId
    local slots = database.getUserSlots(userId) or maxCharacters
    local characters = database.getUserCharacters(userId, slots)

    return slots, characters
end)

-- Callback to validate character data and create a new character
---@param source number
---@param character table
---@param slot number
---@return number | false, string?
mnr.rpc.handle('mnr_core:server:CreateCharacter', function(source, character, slot)
    local player = registry.getPlayer(source)
    if not player then
        return false, 'no_player'
    end

    local userId = player.userId
    local slots = database.getUserSlots(userId) or maxCharacters
    local characters = database.getUserCharacters(userId, slots)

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

    local charId = database.addCharacter(userId, slot, data)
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
    local player = registry.getPlayer(source)
    if not player or type(slot) ~= 'number' then
        return false
    end

    local success, err = player:loadChar(slot)
    if not success then
        ---@todo print of error
        return false
    end

    registry.addCharLink(source, player.charId)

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

    local player = registry.getPlayer(src)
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

    registry.removePlayer(src)

    TriggerEvent('mnr:server:OnPlayerDropped', src)
end

AddEventHandler('playerDropped', onPlayerDropped)

---@todo Make this function more modular integrating internal functions in class and call everything here
mnr.cronjob(('*/%d * * * *'):format(config.interval), function()
    for _, player in pairs(registry.getAllPlayers()) do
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

    local player = registry.getPlayer(src)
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
    return registry.getByCharId(charId)
end)

exports('GetPlayerByUserId', function(userId)
    return registry.getByUserId(userId)
end)

---@param src number
---@param moneyType string
---@return number
exports('GetPlayerMoney', function(src, moneyType)
    local player = registry.getPlayer(src)
    return player and player:getMoney(moneyType) or 0
end)

---@param src number
---@param moneyType string
---@param amount number
---@param operator? '+' | '-'
---@return boolean
exports('SetPlayerMoney', function(src, moneyType, amount, operator)
    local player = registry.getPlayer(src)

    return player and player:setMoney(moneyType, amount, operator) or false
end)

---@param src number
---@param kind string
---@param name string
---@param grade number
---@return boolean
exports('AddPlayerGroup', function(src, kind, name, grade)
    local player = registry.getPlayer(src)
    if not player then
        return false
    end

    return player:addGroup(kind, name, grade)
end)

---@param src number
---@param slot number
---@return boolean
exports('RemovePlayerGroup', function(src, slot)
    local player = registry.getPlayer(src)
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
    local player = registry.getPlayer(src)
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
    local player = registry.getPlayer(src)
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
    local player = registry.getPlayer(src)

    return player and player:setStatus(name, value, operator) or false
end)

---@param src number
---@param name string
---@return number | false
exports('GetPlayerStatus', function(src, name)
    local player = registry.getPlayer(src)
    if not player or not player.status then
        return false
    end

    return player.status[name]
end)

---@return table<number, MnrPlayer>
exports('GetOnlinePlayers', function()
    return registry.getAllPlayers()
end)

---@param src number
---@return boolean
exports('IsPlayerLoaded', function(src)
    local player = registry.getPlayer(src)
    return player ~= nil and player.charId ~= nil
end)