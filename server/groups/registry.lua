local _groups = {}
local _kinds = {}

---@class MnrGroupsRegistry
local registry = {}

function registry.add(name, group)
    _groups[name] = group

    if not _kinds[group.kind] then
        _kinds[group.kind] = {}
    end

    _kinds[group.kind][name] = true
end

function registry.get(name)
    return _groups[name] or false
end

function registry.getAll()
    return _groups
end

function registry.getKind(kind)
    if not _kinds[kind] then
        return false
    end

    local result = {}
    for name in pairs(_kinds[kind]) do
        result[#result + 1] = _groups[name]
    end

    return result
end

return registry