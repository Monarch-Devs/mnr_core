local _groups = {}
local _categories = {}

---@class MnrGroupsRegistry
local registry = {}

function registry.add(name, group)
    _groups[name] = group

    if not _categories[group.cat] then
        _categories[group.cat] = {}
    end

    _categories[group.cat][name] = true
end

function registry.get(name)
    return _groups[name] or false
end

function registry.getAll()
    return _groups
end

function registry.getCategory(category)
    if not _categories[category] then
        return false
    end

    local result = {}
    for name in pairs(_categories[category]) do
        result[#result + 1] = _groups[name]
    end

    return result
end

return registry