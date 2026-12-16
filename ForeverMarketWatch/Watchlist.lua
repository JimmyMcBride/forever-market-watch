local _, FMW = ...
local Watchlist = {}
FMW.Watchlist = Watchlist

-- SavedVariables writes this versioned string as plain ASCII. The companion reads it as data.
local function hex(text)
    return (text:gsub(".", function(byte) return string.format("%02x", byte:byte()) end))
end

local function unhex(text)
    if text == "" or #text % 2 ~= 0 or text:find("[^0-9a-f]") then return end
    return (text:gsub("..", function(pair) return string.char(tonumber(pair, 16)) end))
end

function Watchlist.Key(item)
    return item.id or string.lower(item.name)
end

function Watchlist.Encode(list)
    local items, groups = {}, {}
    for i, item in ipairs(list.items) do
        items[i] = (item.id or 0) .. "," .. hex(item.name)
    end
    for i, group in ipairs(list.groups) do
        local parts = { hex(group.name) }
        for position, item in ipairs(list.items) do
            if group.members[Watchlist.Key(item)] then parts[#parts + 1] = position end
        end
        groups[i] = table.concat(parts, ",")
    end
    return "1|" .. table.concat(items, ";") .. "|" .. table.concat(groups, ";")
end

function Watchlist.Decode(value)
    if type(value) ~= "string" then return end
    local items, groups = value:match("^1|([0-9a-f,;]*)|([0-9a-f,;]*)$")
    if not items then return end
    local list = { items = {}, groups = {} }
    for entry in items:gmatch("[^;]+") do
        local id, name = entry:match("^(%d+),([0-9a-f]+)$")
        if not id then return end
        id, name = tonumber(id), unhex(name)
        if not name then return end
        list.items[#list.items + 1] = { id = id > 0 and id or nil, name = name }
    end
    for entry in groups:gmatch("[^;]+") do
        local name, indices = entry:match("^([0-9a-f]+)(.*)$")
        name = name and unhex(name)
        if not name then return end
        local group = { name = name, members = {} }
        for index in indices:gmatch(",(%d+)") do
            local item = list.items[tonumber(index)]
            if not item then return end
            group.members[Watchlist.Key(item)] = true
        end
        list.groups[#list.groups + 1] = group
    end
    -- Refuse incomplete or noncanonical values without overwriting a valid watchlist.
    if Watchlist.Encode(list) == value then return list end
end

function Watchlist.Find(list, key)
    for index, item in ipairs(list.items) do
        if Watchlist.Key(item) == key then return index end
    end
end

function Watchlist.Add(list, item, group)
    local key = Watchlist.Key(item)
    local index = Watchlist.Find(list, key)
    -- An old unresolved watch by name may now have a real item ID.
    local oldKey = string.lower(item.name)
    local existing = item.id and Watchlist.Find(list, oldKey)
    if existing then
        if index then
            table.remove(list.items, existing)
        else
            list.items[existing] = item
        end
        for _, savedGroup in ipairs(list.groups) do
            if savedGroup.members[oldKey] then
                savedGroup.members[oldKey], savedGroup.members[key] = nil, true
            end
        end
    elseif not index then
        list.items[#list.items + 1] = item
    end
    if group then group.members[key] = true end
end

function Watchlist.Remove(list, key, group)
    if group then
        group.members[key] = nil
        return
    end
    local index = Watchlist.Find(list, key)
    if index then table.remove(list.items, index) end
    for _, savedGroup in ipairs(list.groups) do savedGroup.members[key] = nil end
end

function Watchlist.Load(data, saved)
    local list = Watchlist.Decode(saved)
    if list then
        local names, resolved = {}, {}
        local function remember(id, name)
            local key = name:lower()
            if names[key] == nil then names[key] = id elseif names[key] ~= id then names[key] = false end
        end
        for id, quote in pairs(data.items) do remember(id, quote.name) end
        for id, name in pairs(data.catalog or {}) do remember(id, name) end
        for _, item in ipairs(list.items) do
            local id = not item.id and names[item.name:lower()]
            if id then resolved[#resolved + 1] = { id = id, name = item.name } end
        end
        for _, item in ipairs(resolved) do Watchlist.Add(list, item) end
        return list
    end
    list = { items = {}, groups = {} }
    if data.watch_seed then
        for _, item in ipairs(data.watch_seed) do Watchlist.Add(list, item) end
    else
        for _, id in ipairs(data.watch or {}) do
            local quote = data.items[id]
            Watchlist.Add(list, { id = id, name = quote and quote.name or "Item " .. id })
        end
        for _, name in ipairs(data.missing_watch or {}) do Watchlist.Add(list, { name = tostring(name) }) end
    end
    return list
end
