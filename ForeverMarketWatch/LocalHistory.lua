local _, FMW = ...
local P = FMW.Pricing
local Local = { revision = 0 }
FMW.LocalHistory = Local

local hour, day = 3600, 86400
local sessions, watched, pruneAt = {}, {}, 0

local function prune(now)
    -- Drop whole expired buckets. Keep the partial oldest bucket until its
    -- end crosses the rolling cutoff. Get filters its individual observations.
    for _, markets in ipairs({ FMWLocalHistory, sessions }) do
        for market, data in pairs(markets) do
            for slot in pairs(data.hourly) do
                if (slot + 1) * hour <= now - FMWSettings.historyHours * hour then data.hourly[slot] = nil end
            end
            for slot in pairs(data.daily) do
                if (slot + 1) * day <= now - FMWSettings.historyDays * day then data.daily[slot] = nil end
            end
            if not next(data.hourly) and not next(data.daily) then markets[market] = nil end
        end
    end
    pruneAt = (math.floor(now / hour) + 1) * hour
end

-- A full scan shares one timestamp across thousands of items. Store that once
-- and use per-item overrides for other checks. Negative timestamps mean scan,
-- positive timestamps mean search. False means a confirmed empty observation.
local function put(buckets, slot, key, price, stamp)
    local bucket = buckets[slot]
    if not bucket then
        bucket = { stamp = stamp, times = {}, prices = {} }
        buckets[slot] = bucket
    elseif bucket.prices[key] ~= nil then
        local old = bucket.times[key] or bucket.stamp
        if math.abs(old) > math.abs(stamp) or old == -stamp and old > 0 then return end
    end
    bucket.prices[key] = price
    bucket.times[key] = stamp ~= bucket.stamp and stamp or nil
end

local function watchKeys()
    local list = FMW.Watchlist.Decode(FMWWatchlist)
    local keys = {}
    for _, item in ipairs(list and list.items or FMWData and FMWData.watch_seed or {}) do
        if item.id then
            local link = FMWSettings.watchLinks and FMWSettings.watchLinks[item.id]
            keys[P.Key(item.id, link)] = true
        end
    end
    return keys
end

function Local.WatchesChanged()
    local nextKeys = watchKeys()
    local now = time()
    -- A new watch can adopt recent hourly observations without a second scan.
    for key in pairs(nextKeys) do
        if not watched[key] and FMWSettings.recordHistory then
            for _, markets in ipairs({ FMWLocalHistory, sessions }) do
                for _, data in pairs(markets) do
                    for _, bucket in pairs(data.hourly) do
                        local stamp = bucket.times[key] or bucket.stamp
                        if bucket.prices[key] ~= nil and math.abs(stamp) > now - FMWSettings.historyHours * hour then
                            put(data.daily, math.floor(math.abs(stamp) / day), key, bucket.prices[key], stamp)
                        end
                    end
                end
            end
        end
    end
    watched = nextKeys
    Local.revision = Local.revision + 1
end

function Local.Init()
    FMWLocalHistory = FMWLocalHistory or {}
    if FMWSettings.recordHistory == nil then FMWSettings.recordHistory = true end
    FMWSettings.historyHours = FMWSettings.historyHours or 24
    FMWSettings.historyDays = FMWSettings.historyDays or 30
    watched = watchKeys()
    prune(time())
end

function Local.Record(key, q, market, known)
    if not FMWSettings.recordHistory or (q.source ~= "scan" and q.source ~= "search") then return end
    if q.checked >= pruneAt then prune(q.checked) end
    local temporary = known == false or market:find("?", 1, true)
    local markets = temporary and sessions or FMWLocalHistory
    local data = markets[market]
    if not data then
        data = { hourly = {}, daily = {} }
        markets[market] = data
    end
    local stamp = q.source == "scan" and -q.checked or q.checked
    put(data.hourly, math.floor(q.checked / hour), key, q.price or false, stamp)
    if watched[key] then put(data.daily, math.floor(q.checked / day), key, q.price or false, stamp) end
    Local.revision = Local.revision + 1
end

function Local.Get(id, variant, days)
    local market, _, known = P.Market()
    local now = time()
    if now >= pruneAt then prune(now) end
    local data = (known and FMWLocalHistory or sessions)[market]
    local key = P.Key(id, variant)
    local interval = days == 1 and hour or day
    local start = now - days * day
    local result = {}
    if data then
        local buckets = interval == hour and data.hourly or data.daily
        local limit = interval == hour and FMWSettings.historyHours or FMWSettings.historyDays
        local cutoff = math.max(start, now - limit * interval)
        for slot = math.floor(cutoff / interval), math.floor(now / interval) do
            local bucket = buckets[slot]
            if bucket and bucket.prices[key] ~= nil then
                local stamp = bucket.times[key] or bucket.stamp
                local price = bucket.prices[key]
                if math.abs(stamp) > cutoff and math.abs(stamp) <= now then
                    result[#result + 1] = { checked = math.abs(stamp), price = price or nil,
                        empty = price == false, source = stamp < 0 and "scan" or "search" }
                end
            end
        end
    end
    return result, start, now, interval
end

function Local.Settings(parent, text, button, editBox)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    text(panel, 18, -80, 340):SetText("LOCAL PRICE HISTORY")
    local record
    local function state()
        record:SetText("Record local price history" .. (FMWSettings.recordHistory and "  |cff55dd88On|r" or "  Off"))
    end
    record = button(panel, "", 18, -103, 345, function()
        FMWSettings.recordHistory = not FMWSettings.recordHistory
        Local.revision = Local.revision + 1
        state()
    end)
    state()
    text(panel, 18, -148, 237):SetText("All items · hours (1–24)")
    text(panel, 18, -181, 237):SetText("Watched items · days (1–30)")
    local hours, days = editBox(panel, 270, -142, 90), editBox(panel, 270, -175, 90)
    hours:SetText(tostring(FMWSettings.historyHours))
    days:SetText(tostring(FMWSettings.historyDays))
    local note = text(panel, 18, -255, 740)
    button(panel, "Apply retention", 18, -213, 164, function()
        local h, d = tonumber(hours:GetText()), tonumber(days:GetText())
        if not (h and h >= 1 and h <= 24 and h % 1 == 0 and d and d >= 1 and d <= 30 and d % 1 == 0) then
            note:SetText("Enter whole numbers from 1 to 24 hours and 1 to 30 days.")
            return
        end
        FMWSettings.historyHours, FMWSettings.historyDays = h, d
        prune(time())
        Local.revision = Local.revision + 1
        note:SetText("Local history retention saved.")
    end)
    text(panel, 398, -107, 350):SetText("Each hour keeps the latest scan or item check. Watching an item also keeps one observation per day. Gaps mean no data was collected.")
    text(panel, 398, -180, 350):SetText("Shortening retention removes older observations. Turning off recording stops new points while existing history ages out.")
    text(panel, 18, -296, 740):SetText("Clearing removes local history in every market. Current prices, watchlists, transactions and companion data stay intact.")
    local confirm, cancel
    local function reset() confirm:Hide(); cancel:Hide() end
    button(panel, "Clear Local Price History", 18, -344, 223, function()
        confirm:Show()
        cancel:Show()
    end)
    confirm = button(panel, "Confirm clear", 260, -344, 140, function()
        FMWLocalHistory, sessions = {}, {}
        Local.revision = Local.revision + 1
        reset()
        note:SetText("Local price history cleared.")
    end)
    cancel = button(panel, "Cancel", 414, -344, 94, reset)
    panel:SetScript("OnHide", reset)
    reset()
    return panel
end
