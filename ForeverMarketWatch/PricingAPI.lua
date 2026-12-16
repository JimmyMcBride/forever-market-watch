local _, FMW = ...
local P = FMW.Pricing
local api = { version = 1 }
FMW.PricingAPI = api
local listeners, active = {}, nil

-- Consumers can only see detached values from the current market.
local function valid(id, variant)
    if type(id) ~= "number" or id < 1 or id > 2147483647 or id ~= math.floor(id) then return false end
    if variant == nil then return true end
    if type(variant) == "string" then return tonumber(variant:match("item:(%d+)")) == id end
    if type(variant) ~= "table" or variant.itemID ~= id then return false end
    for _, field in ipairs({"itemLevel", "itemSuffix", "battlePetSpeciesID"}) do
        local n = variant[field]
        if n ~= nil and (type(n) ~= "number" or math.abs(n) > 2147483647 or n ~= math.floor(n)) then return false end
    end
    return true
end

function api.GetHistory(id, variant, days, source)
    days = days or 1
    if not valid(id, variant) then return nil, "invalid item" end
    local range = ({[1]=1, [7]=2, [30]=3, [90]=4})[days]
    if not range then return nil, "invalid range" end
    if source == "companion" then
        if not P.SnapshotCompatible() or P.Key(id, variant) ~= id or not FMWData or (FMWData.snapshot or 0) <= 0 then
            return {}
        end
        local series = FMW.History.Series(id, range, FMWData, FMWPriceHistory, time())
        local rows = {}
        for i, point in ipairs(series) do
            rows[i] = { checked = point[1], price = point[2], source = "snapshot" }
        end
        return rows
    end
    if source and source ~= "local" or days == 90 then return nil, "invalid local history request" end
    local rows = FMW.LocalHistory.Get(id, variant, days)
    return rows
end

function api.GetPrice(id, variant)
    if not valid(id, variant) then return nil, "invalid item" end
    local market, label, verified = P.Market()
    local result = { market = market, marketLabel = label, verified = verified, status = "Unknown" }
    local q = P.Get(id, variant)
    if q then
        result.lastKnown = q.price or q.lastPrice
        if not q.stale and not q.empty then result.ask = q.price end
        result.quantity = q.units
        for _, field in ipairs({"checked", "source", "status", "stale", "empty", "total", "nextPrice",
            "nextUnits", "stack", "stackCost", "limited", "gap", "ownershipUnknown", "allVariants"}) do
            result[field] = q[field]
        end
    end
    local snapshot = P.Key(id, variant) == id and P.SnapshotCompatible() and FMWData
    local row = snapshot and snapshot.items[id]
    if row and snapshot.snapshot > 0 then
        result.snapshotTime = snapshot.snapshot
        result.sales24h = row.vol24
        result.snapshotStale = time() - snapshot.snapshot > FMWSettings.maxHours * 3600
    end
    -- Average one closing observation per populated hour. Keep the two series separate.
    local rows = api.GetHistory(id, variant, 1)
    local source = "local"
    if #rows == 0 and row then
        rows, source = api.GetHistory(id, variant, 1, "companion"), "companion"
    end
    local total, count, cutoff = 0, 0, time() - 86400
    for _, point in ipairs(rows) do
        if point.price and point.checked > cutoff then
            total, count = total + point.price, count + 1
        end
    end
    if count > 0 then
        result.average, result.averageSamples = total / count, count
        result.averageSource, result.averageWindow = source, 86400
    end
    return result
end

function api.Subscribe(callback)
    if type(callback) ~= "function" then return nil end
    listeners[callback] = true
    return function() listeners[callback] = nil end
end

-- A scan can invalidate absent items, so deliver one market-wide notification.
function FMW.NotifyPrices(reason, id)
    local market = P.Market()
    if not reason and market == active then return end
    active = market
    local callbacks = {}
    for callback in pairs(listeners) do callbacks[#callbacks+1] = callback end
    for _, callback in ipairs(callbacks) do
        if listeners[callback] then
            local ok, err = pcall(callback, reason or "market", id, market)
            if not ok and geterrorhandler then geterrorhandler()(err) end
        end
    end
end
