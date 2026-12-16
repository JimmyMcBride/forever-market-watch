local _, FMW = ...
local P = {}
FMW.Pricing = P

local defaults = {
    autoScan = false, passive = true, freshMinutes = 30, maxHours = 2,
    showFreshness = true, showSource = true, showGap = true, showLimited = true, gapThreshold = 2,
}
local sessions, owners = {}, {}
local regions = { "US", "KR", "EU", "TW", "CN" }
local function plain(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

-- Forever groups auctions by regional ruleset. For realm-based clients share only
-- when the reported connected list includes this realm.
local function realmPool()
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        -- Other game editions may also have regionally unique names.
        local interface = GetBuildInfo and select(4, GetBuildInfo())
        if not interface or (interface >= 16000 and interface < 20000) then return "regional" end
    end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then realm = GetRealmName and GetRealmName() end
    if not realm or realm == "" then return end
    local realms = GetAutoCompleteRealms and GetAutoCompleteRealms()
    if type(realms) == "table" and #realms > 1 then
        local names, found = {}, false
        for i, name in ipairs(realms) do
            names[i] = name
            if name == realm then found = true end
        end
        if found then
            table.sort(names)
            return table.concat(names, "+")
        end
    end
    return realm
end

local function ruleset()
    local r = Enum and Enum.GameRule
    local active = C_GameRules and C_GameRules.IsGameRuleActive
    if not active or not r or not r.PvPRuleset or not r.RPRuleset or not r.HardcoreRuleset then return end
    local pvp, rp, hc = active(r.PvPRuleset), active(r.RPRuleset), active(r.HardcoreRuleset)
    if pvp == nil or rp == nil or hc == nil then return end
    if hc or (C_GameRules.IsHardcoreActive and C_GameRules.IsHardcoreActive()) then return "Hardcore" end
    if rp and pvp then return "RP-PvP" end
    if rp then return "RP" end
    return pvp and "PvP" or "Normal"
end

-- Booty Bay, Gadgetzan and Everlook share a neutral house. The NPC may
-- not be accessible throughout an interaction, so check the zone too.
local neutralNPC = { [8661]=true, [9857]=true, [9858]=true, [15677]=true, [15681]=true }
local neutralZone = { [1434]=true, [1446]=true, [1452]=true }
local function house()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then
        local guid = UnitGUID and plain(UnitGUID("npc"))
        local npc = guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        local zone = C_Map and C_Map.GetBestMapForUnit and plain(C_Map.GetBestMapForUnit("player"))
        if neutralNPC[npc] or neutralZone[zone] then return "Neutral" end
        if C_Map and C_Map.GetBestMapForUnit and not zone and not npc then return end
    end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction == "Alliance" or faction == "Horde" then return faction end
end

function P.Market()
    local region = GetCurrentRegion and regions[GetCurrentRegion()]
    local rules, pool, side = ruleset(), realmPool(), house()
    local known = region and rules and pool and side
    local label = (region or "?") .. " " .. (rules or "?") .. " " .. (side or "?")
    if pool and pool ~= "regional" then label = label .. " · " .. pool end
    local key = table.concat({region or "?", rules or "?", side or "?", pool or "?"}, "|")
    if not known then label = label .. " (session only)" end
    return key, label, not not known
end

function P.SnapshotCompatible()
    if not GetCurrentRegion or GetCurrentRegion() ~= 1 or house() ~= "Alliance" then
        return false, "Prices require a US Alliance character at a faction house."
    end
    if not realmPool() or ruleset() ~= "Normal" then
        return false, "Prices require a verified Normal ruleset."
    end
    if FMWData and FMWData.market and FMWData.market ~= "US Normal Alliance" then
        return false, "Snapshot does not match this market."
    end
    return true
end

local function marketData(expected)
    local key, _, known = P.Market()
    if expected and expected ~= key then return end
    local markets = known and FMWPrices.markets or sessions
    if not markets[key] then markets[key] = { quotes = {}, catalog = {}, count = 0 } end
    return markets[key]
end

function P.Init()
    FMWSettings = FMWSettings or {}
    for k,v in pairs(defaults) do
        local current = FMWSettings[k]
        if type(current) ~= type(v) or (type(v) == "number" and current <= 0) then FMWSettings[k] = v end
    end
    FMWPrices = FMWPrices or {}
    FMWPrices.markets = FMWPrices.markets or {}
    FMWPrices.characters = FMWPrices.characters or {}
    local name, realm
    if UnitFullName then name, realm = UnitFullName("player") end
    name = name or (UnitName and UnitName("player"))
    local pool, rules, region = realmPool(), ruleset(), GetCurrentRegion and GetCurrentRegion()
    owners = {}
    if pool and rules and region then
        local scope = region .. "/" .. pool .. "/" .. rules
        owners = FMWPrices.characters[scope] or {}
        FMWPrices.characters[scope] = owners
    end
    if name and name ~= "" then
        owners[name] = true
        if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() end
        if realm and realm ~= "" then owners[name .. "-" .. realm] = true end
    end
end

function P.Owned(owner)
    return owners[owner] == true
end

local function equipment(id)
    if C_Item and C_Item.IsEquippableItem then return C_Item.IsEquippableItem(id) end
    if C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, slot = C_Item.GetItemInfoInstant(id)
        return slot and slot ~= "" and slot ~= "INVTYPE_NON_EQUIP"
    end
end

function P.Key(id, variant)
    if not variant then return id end
    local level, suffix, pet
    if type(variant) == "table" then
        level, suffix, pet = variant.itemLevel, variant.itemSuffix, variant.battlePetSpeciesID
    elseif type(variant) == "string" then
        suffix = tonumber(variant:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)"))
        if (suffix and suffix ~= 0) or equipment(id) then
            level = C_Item and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(variant)
        end
    end
    level, suffix, pet = level or 0, suffix or 0, pet or 0
    if level == 0 and suffix == 0 and pet == 0 then return id end
    return id .. ":" .. level .. ":" .. suffix .. ":" .. pet
end

-- Aggregate equal unit prices before rounding. For indivisible stacks retain
-- quantities by stack size, never an auction ID, seller or raw listing.
local function add(bucket, key, id, price, qty, whole, unknown, name)
    local q = bucket[key]
    if not q then
        q = { id = id, total = 0, tiers = {}, name = name }
        bucket[key] = q
    end
    q.total = q.total + qty
    if unknown then q.ownershipUnknown = true end
    local tier = q.tiers[price]
    if not tier then
        tier = {}
        q.tiers[price] = tier
        if not q.price or price < q.price then
            q.nextPrice, q.nextUnits = q.price, q.units
            q.price, q.units, q.stack, q.stackCost = price, 0, nil, nil
        elseif not q.nextPrice or price < q.nextPrice then
            q.nextPrice, q.nextUnits = price, 0
        end
    end
    local size = whole and qty or 1
    tier[size] = (tier[size] or 0) + qty / size
    if price == q.price then
        q.units = q.units + qty
        if not q.stack or size < q.stack then
            q.stack = size
            q.stackCost = size > 1 and math.floor(price * size + 0.5) or nil
        end
    elseif price == q.nextPrice then
        q.nextUnits = q.nextUnits + qty
    end
end

function P.Add(bucket, id, variant, price, quantity, whole, unknown, name)
    if not price or price <= 0 or not quantity or quantity <= 0 then return end
    local key = P.Key(id, variant)
    add(bucket, id, id, price, quantity, whole, unknown, name)
    if key == id and whole then bucket[id].unspecified = true end
    if key ~= id then
        bucket[id].allVariants = true
        add(bucket, key, id, price, quantity, whole, unknown, name)
    end
end

function P.Empty(bucket, id, variant)
    bucket[P.Key(id, variant)] = { id = id, empty = true, units = 0, total = 0 }
end

local priority = { search = 3, scan = 2, snapshot = 1 }
local function newer(old, source, stamp)
    return not old or stamp > old.checked or (stamp == old.checked and priority[source] >= priority[old.source])
end

function P.Commit(bucket, source, observed, market, summary)
    market = market or P.Market()
    local db = marketData(market)
    local now = time()
    if not db or observed <= 0 or observed > now then return end
    -- A complete scan supersedes earlier responses, even for an unseen item
    -- with no entry to compare. An equal-time search still wins the tie.
    if db.scanObserved and db.scanObserved > observed then return end
    local updated, itemID = 0, nil
    local function publish(key, quote)
        db.quotes[key] = quote
        if FMW.LocalHistory then FMW.LocalHistory.Record(key, quote, market) end
        if FMW.Alerts then FMW.Alerts.Check(key, quote, market) end
    end
    -- Market() can also supply its label as the fifth argument. Only an
    -- explicit summary flag opts out of full-scan absence handling.
    if source == "scan" and summary ~= true then
        db.scanObserved = observed
        -- The producer calls Commit only after a complete scan. A row without a
        -- resolved variant cannot prove that a particular suffix disappeared.
        for key, old in pairs(db.quotes) do
            local broad = bucket[old.id]
            if not bucket[key] and (not broad or not broad.unspecified) and newer(old, source, observed) then
                publish(key, { id = old.id, name = old.name, checked = observed, source = "scan",
                    empty = true, units = 0, total = 0, lastPrice = old.price or old.lastPrice })
            end
        end
    end
    for key, q in pairs(bucket) do
        q.source, q.checked = source, observed
        local old = db.quotes[key]
        if newer(old, source, observed) then
            if q.empty then
                if old then q.lastPrice = old.price or old.lastPrice end
                local item = key == q.id and FMWData and FMWData.items and FMWData.items[key]
                if item and item.ask and P.SnapshotCompatible() and type(FMWData.snapshot) == "number"
                    and FMWData.snapshot <= observed and newer(old, "snapshot", FMWData.snapshot) then
                    q.lastPrice = item.ask
                end
            end
            publish(key, q)
            itemID = q.id
            -- Exact searches may have no base-item observation. Include the
            -- item in the catalog without pricing every variant as this one.
            if db.catalog[q.id] == nil then db.count = db.count + 1 end
            db.catalog[q.id] = q.name or db.catalog[q.id] or false
            if key == q.id or not bucket[q.id] then updated = updated + 1 end
        end
    end
    if source == "scan" then db.lastScan, db.updated = now, updated end
    if FMW.NotifyPrices and (source == "scan" or updated > 0) then
        FMW.NotifyPrices(source, source == "search" and itemID or nil)
    end
    return updated
end

function P.LastScan()
    local db = marketData()
    return db.lastScan, db.updated
end

function P.Count()
    return marketData().count
end

function P.Items()
    local catalog = marketData().catalog
    local id
    return function()
        id = next(catalog, id)
        if id then return id, id, catalog[id] or nil end
    end
end

function P.Get(id, variant)
    local key = P.Key(id, variant)
    local db = marketData()
    local saved = db.quotes[key]
    local now, q = time(), {}
    local item = key == id and FMWData and FMWData.items and FMWData.items[id]
    if item and type(item.ask) == "number" and item.ask > 0 and P.SnapshotCompatible()
        and type(FMWData.snapshot) == "number" and FMWData.snapshot > 0 and FMWData.snapshot <= now
        and newer(saved, "snapshot", FMWData.snapshot) then
        q.name = item.name
        if db.scanObserved and db.scanObserved >= FMWData.snapshot then
            q.empty, q.lastPrice, q.source, q.checked = true, item.ask, "scan", db.scanObserved
        else
            q.price, q.source, q.checked = item.ask, "snapshot", FMWData.snapshot
            q.total, q.ownershipUnknown = item.listed, true
        end
    elseif saved then
        for k, v in pairs(saved) do q[k] = v end
    else return end
    if key == id and equipment(id) then q.allVariants = true end
    local age = now - q.checked
    q.stale = age < 0 or age > FMWSettings.maxHours * 3600
    q.status = q.stale and "Stale" or (age < FMWSettings.freshMinutes * 60 and "Fresh" or "Aging")
    q.limited = FMWSettings.showLimited and q.total == 1
    q.gap = FMWSettings.showGap and q.nextPrice ~= nil and q.nextPrice >= q.price * FMWSettings.gapThreshold
    return q
end

local function sortedKeys(map)
    local keys = {}
    for key in pairs(map) do keys[#keys+1] = key end
    table.sort(keys)
    return keys
end

function P.Cost(q, count)
    if not q or q.empty or q.stale or q.allVariants or not q.tiers or count <= 0 then return nil, 0 end
    local cost, bought = 0, 0
    for _, price in ipairs(sortedKeys(q.tiers)) do
        for _, size in ipairs(sortedKeys(q.tiers[price])) do
            local stacks = math.min(math.ceil((count-bought)/size), q.tiers[price][size])
            bought = bought + stacks * size
            cost = cost + stacks * size * price
            if bought >= count then return math.floor(cost + 0.5), bought end
        end
    end
    return nil, bought
end
