local _groups = {}
local _categories = {}

---@class MnrGroups
local MnrGroups = {}

function MnrGroups.add(name, group)
    _groups[name] = group

    if not _categories[group.cat] then
        _categories[group.cat] = {}
    end

    _categories[group.cat][name] = true
end

function MnrGroups.get(name)
    return _groups[name] or false
end

function MnrGroups.getAll()
    return _groups
end

function MnrGroups.getCat(cat)
    if not _categories[cat] then
        return false
    end

    local result = {}
    for name in pairs(_categories[cat]) do
        result[#result + 1] = _groups[name]
    end

    return result
end

return MnrGroups