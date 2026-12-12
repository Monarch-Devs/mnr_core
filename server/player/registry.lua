local _queue = {}
local _players = {}
local _users = {}
local _characters = {}

---@class MnrPlayersRegistry
local registry = {}

function registry.addQueue(loginId, userId)
    _queue[loginId] = userId
end

function registry.getQueue(loginId)
    return _queue[loginId]
end

function registry.removeQueue(loginId)
    _queue[loginId] = nil
end

function registry.addPlayer(src, player)
    _players[src] = player
end

function registry.getPlayer(src)
    return _players[src]
end

function registry.getAllPlayers()
    return _players
end

function registry.removePlayer(src)
    local player = _players[src]
    if not player then return end

    _users[player.userId] = nil

    if player.charId then
        _characters[player.charId] = nil
    end

    _players[src] = nil
end

function registry.addCharLink(src, charId)
    _characters[charId] = src
end

function registry.addUserLink(src, userId)
    _users[userId] = src
end

function registry.getByUserId(userId)
    local src = _users[userId]

    return src and _players[src] or false
end

function registry.getByCharId(charId)
    local src = _characters[charId]

    return src and _players[src] or false
end

return registry