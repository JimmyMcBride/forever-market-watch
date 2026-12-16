local _, FMW = ...
local LivePrice = {}
FMW.LivePrice = LivePrice

-- A request with a callback is ours. A passive request must never send queries or page results.
local pending, sending, changed
local events = {
    COMMODITY_SEARCH_RESULTS_UPDATED = "commodity",
    COMMODITY_SEARCH_RESULTS_ADDED = "commodity",
    ITEM_SEARCH_RESULTS_UPDATED = "item",
    ITEM_SEARCH_RESULTS_ADDED = "item",
}

local function finish(quote, message)
    local request = pending
    pending = nil
    if request and request.done then request.done(quote, message) end
end

local function notify()
    if LivePrice.OnStatus then LivePrice.OnStatus() end
    changed()
end

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function validKey(key)
    return not secret(key) and type(key) == "table" and not secret(key.itemID)
        and type(key.itemID) == "number" and key.itemID > 0 and not secret(key.itemLevel)
        and not secret(key.itemSuffix) and not secret(key.battlePetSpeciesID)
end

local function matchesItemKey(key, expected)
    return validKey(key) and key.itemID == expected.itemID and (key.itemLevel or 0) == (expected.itemLevel or 0)
        and (key.itemSuffix or 0) == (expected.itemSuffix or 0)
        and (key.battlePetSpeciesID or 0) == (expected.battlePetSpeciesID or 0)
end

-- Forever gives ordinary materials a fixed level (e.g. Elemental Air, 25).
-- Keep that key for the AH result APIs, but also update the ID-only watch.
local function fixedLevel(key, info)
    return (key.itemLevel or 0) > 0 and (key.itemSuffix or 0) == 0 and (key.battlePetSpeciesID or 0) == 0
        and info and not secret(info.isPet) and not info.isPet and info.isEquipment == false
end

local function validRow(row, request, exact)
    if secret(row) or type(row) ~= "table" or secret(row.quantity) or type(row.quantity) ~= "number"
        or row.quantity <= 0 or secret(row.containsOwnerItem) or secret(row.containsAccountItem)
        or secret(row.numOwnerItems) then return false end
    if request.commodity then
        return not secret(row.itemID) and (not row.itemID or row.itemID == request.key.itemID)
            and not secret(row.unitPrice) and type(row.unitPrice) == "number" and row.unitPrice > 0
    end
    -- Item listings may have bids only. Commodity rows always have a unit price.
    if secret(row.buyoutAmount) or secret(row.bidAmount) or secret(row.minBid) then return false end
    return ((type(row.buyoutAmount) == "number" and row.buyoutAmount > 0) or row.bidAmount or row.minBid)
        and not secret(row.itemKey) and not secret(row.itemLink)
        and (not row.itemKey or (validKey(row.itemKey) and row.itemKey.itemID == request.key.itemID))
        and (not exact or matchesItemKey(row.itemKey, request.key))
end

local function summarize(request)
    local ah, pricing = C_AuctionHouse, FMW.Pricing
    if request.market ~= pricing.Market() then return finish(nil, "Market changed. Try again.") end
    -- A full-results flag alone can accompany a missing result set, even with zero rows.
    if ah.HasSearchResults then
        local present = ah.HasSearchResults(request.key)
        if secret(present) or not present then return finish(nil, "Auction results unavailable. Try again.") end
    end
    local count, getResult, key = ah.GetNumItemSearchResults, ah.GetItemSearchResultInfo, request.key
    local id = key.itemID
    if request.commodity then
        count, getResult, key = ah.GetNumCommoditySearchResults, ah.GetCommoditySearchResultInfo, id
    end
    local bucket, ambiguous = {}, false
    local info = ah.GetItemKeyInfo(request.key)
    -- Forever includes a fixed level even on commodity keys. The result set,
    -- price tiers and watchlist all use the item ID for these auctions.
    local exact = not request.commodity and pricing.Key(id, request.key) ~= id
    local size = count(key)
    if secret(size) or type(size) ~= "number" or size < 0 or secret(info)
        or (info and (secret(info.isEquipment) or secret(info.itemName) or secret(info.isCommodity)
            or (info.isCommodity ~= nil and info.isCommodity ~= request.commodity))) then
        return finish(nil, "Auction results unavailable. Try again.")
    end
    local levelOnly, level = true, nil
    for index = 1, size do
        local row = getResult(key, index)
        if not validRow(row, request, exact) then
            return finish(nil, "Incomplete auction results. Try again.")
        end
        local available = row.quantity
        if row.containsAccountItem or row.containsOwnerItem then
            -- Commodity queries can combine our units with other sellers at the same price.
            if request.commodity and row.containsOwnerItem and not row.containsAccountItem and row.numOwnerItems then
                available = available - row.numOwnerItems
            else
                available = 0
            end
        end
        local price = request.commodity and row.unitPrice or (row.buyoutAmount and row.buyoutAmount / row.quantity)
        if available > 0 and price and price > 0 then
            local unknown = row.containsOwnerItem == nil or row.containsAccountItem == nil
            local variant = not request.commodity and row.itemKey or nil
            if not variant or not fixedLevel(variant, info) or (level and level ~= variant.itemLevel) then
                levelOnly = false
            else
                level = variant.itemLevel
            end
            if info and info.isEquipment and pricing.Key(id, variant) == id then
                variant = row.itemLink
                if pricing.Key(id, variant) == id then ambiguous = true end
            end
            pricing.Add(bucket, id, variant, price, available, not request.commodity, unknown, info and info.itemName)
        end
    end
    -- An exact search covers only that variant. It cannot replace a market-wide base-item price.
    local material = exact and fixedLevel(request.key, info)
    if exact and not material then bucket[id] = nil end
    if bucket[id] and levelOnly then bucket[id].allVariants = nil end
    if info and info.isEquipment and bucket[id] then bucket[id].allVariants = true end
    local wanted = request.link or request.key
    local target = request.commodity and id or pricing.Key(id, wanted)
    if target ~= id and ambiguous then return finish(nil, "Could not confirm the exact variant.") end
    if not bucket[target] then pricing.Empty(bucket, id, not request.commodity and wanted or nil) end
    if material and not bucket[id] then pricing.Empty(bucket, id) end
    if material and not bucket[pricing.Key(id, request.key)] then pricing.Empty(bucket, id, request.key) end
    if not pricing.Commit(bucket, "search", request.observed, request.market) then
        return finish(nil, "Auction data changed. Try again.")
    end
    finish(bucket[target])
    notify()
end

-- Match the Buy tab's item key. Cached browse rows identify the key only,
-- never the price or observation time.
local function buyKey(ah, id, info)
    if ah.GetBrowseResults then
        for _, row in ipairs(ah.GetBrowseResults()) do
            if not secret(row) and validKey(row.itemKey) and row.itemKey.itemID == id
                and fixedLevel(row.itemKey, info) then return row.itemKey end
        end
    end
    if C_Item and C_Item.GetItemInfo then
        local level = select(4, C_Item.GetItemInfo(id))
        if not secret(level) and type(level) == "number" and level > 0 then return ah.MakeItemKey(id, level) end
    end
end

-- A unique, complete browse result establishes a minimum, not depth at that price.
local function browseResult(request)
    local ah, pricing = C_AuctionHouse, FMW.Pricing
    local full = ah.HasFullBrowseResults()
    if secret(full) or not full or request.market ~= pricing.Market() then return end
    local results = ah.GetBrowseResults()
    if #results ~= 1 then return end
    local row = results[1]
    if secret(row) or not validKey(row.itemKey) or secret(row.minPrice) or secret(row.totalQuantity)
        or secret(row.containsOwnerItem) or row.containsOwnerItem ~= false
        or not row.minPrice or row.minPrice <= 0 or not row.totalQuantity or row.totalQuantity <= 0 then return end
    local key = row.itemKey
    local info = ah.GetItemKeyInfo(key)
    if secret(info) or not info or secret(info.isEquipment) or not fixedLevel(key, info)
        or secret(info.itemName) or not info.itemName then return end
    if request.done then
        if not matchesItemKey(key, request.key) then return end
    elseif info.itemName:lower() ~= request.name then return end
    local id = key.itemID
    local quote = { id=id, name=info.itemName, price=row.minPrice, total=row.totalQuantity,
        summary=true, ownershipUnknown=true }
    if pricing.Commit({[id]=quote}, "search", request.observed, request.market) then
        finish(quote)
        notify()
    end
end

local function fallback(request)
    local ah = C_AuctionHouse
    if pending ~= request or request.stage ~= "initial" or request.market ~= FMW.Pricing.Market()
        or not AuctionHouseFrame or not AuctionHouseFrame:IsShown() or (FMW.Scan and FMW.Scan.Busy())
        or not ah.IsThrottledMessageSystemReady() then return end
    sending = true
    local ok = pcall(ah.SearchForItemKeys, { request.key }, {})
    sending = false
    request.summaryRequested = ok
end

local function advance()
    local request, ah = pending, C_AuctionHouse
    if not request or not request.done or not ah.IsThrottledMessageSystemReady() then return end
    if request.market ~= FMW.Pricing.Market() then return finish(nil, "Market changed. Try again.") end
    if request.stage == "start" then
        local info = ah.GetItemKeyInfo(request.key)
        if secret(info) or not info or secret(info.isCommodity) or secret(info.isEquipment) then return end
        request.commodity, request.stage, request.observed = info.isCommodity, "initial", time()
        local search = info.isEquipment and ah.SendSellSearchQuery or ah.SendSearchQuery
        local order = Enum.AuctionHouseSortOrder
        local sorts = {}
        if not info.isCommodity then
            sorts = { {sortOrder=order.Buyout, reverseSort=false}, {sortOrder=order.Bid, reverseSort=false} }
            if not info.isEquipment and not secret(info.isPet) and not info.isPet then
                local key = buyKey(ah, request.key.itemID, info)
                if key then request.key = key end
            end
        end
        if fixedLevel(request.key, info) and ah.SearchForItemKeys and ah.GetBrowseResults and ah.HasFullBrowseResults then
            C_Timer.After(5, function() fallback(request) end)
        end
        sending = true
        local ok = pcall(search, request.key, sorts, true)
        sending = false
        if not ok then finish(nil, "Auction request failed. Try again.") end
    elseif request.stage == "more" then
        request.stage = "page"
        local complete
        if request.commodity then
            complete = ah.RequestMoreCommoditySearchResults(request.key.itemID)
        else
            complete = ah.RequestMoreItemSearchResults(request.key)
        end
        if not secret(complete) and complete and pending == request then summarize(request) end
    end
end

local function observe(key, minLevel, maxLevel)
    if sending then return end
    finish(nil, "Search changed. Try again.")
    if not validKey(key) or secret(minLevel) or secret(maxLevel) or FMWSettings.passive == false or not AuctionHouseFrame
        or not AuctionHouseFrame:IsShown() or (minLevel or 0) > 0 or (maxLevel or 0) > 0 then return end
    local request = { key = C_AuctionHouse.MakeItemKey(key.itemID, key.itemLevel or 0, key.itemSuffix or 0, key.battlePetSpeciesID or 0),
        market = FMW.Pricing.Market(), observed = time(), stage = "initial" }
    pending = request
    C_Timer.After(15, function() if pending == request then pending = nil end end)
end

-- Blizzard includes every enabled quality in an ordinary unfiltered Buy search.
local function defaultFilters(filters)
    if not filters or not next(filters) then return true end
    local defaults = AUCTION_HOUSE_DEFAULT_FILTERS or {}
    local seen = {}
    for _, filter in ipairs(filters) do
        if secret(filter) then return false end
        if defaults[filter] then seen[filter] = true
        elseif not Enum.AuctionHouseFilter or filter ~= Enum.AuctionHouseFilter.ExactMatch then return false end
    end
    for filter, enabled in pairs(defaults) do
        if enabled and not seen[filter] then return false end
    end
    return true
end

-- Require a query before accepting events. Cached views, unsolicited updates and duplicate
-- notifications do not prove a fresh observation. Both Blizzard and Auctionator use these APIs.
local function hookQueries()
    local ah = C_AuctionHouse
    if not ah or not hooksecurefunc then return end
    local function hook(method, callback)
        if ah[method] then hooksecurefunc(ah, method, callback) end
    end
    hook("SendSearchQuery", function(key, _, _, low, high) observe(key, low, high) end)
    hook("SendSellSearchQuery", function(key) observe(key) end)
    hook("RefreshItemSearchResults", observe)
    hook("RefreshCommoditySearchResults", function(id) observe({ itemID = id }) end)
    hook("SearchForItemKeys", function() observe() end)
    hook("SearchForFavorites", function() observe() end)
    hook("SendBrowseQuery", function(query)
        if sending then return end
        observe()
        if not ah.GetBrowseResults or not ah.HasFullBrowseResults or FMWSettings.passive == false
            or not AuctionHouseFrame or not AuctionHouseFrame:IsShown() or secret(query) or not query
            or secret(query.searchString) or type(query.searchString) ~= "string" or query.searchString == ""
            or secret(query.minLevel) or secret(query.maxLevel) or (query.minLevel or 0) > 0
            or (query.maxLevel or 0) > 0 then return end
        if secret(query.filters) or secret(query.itemClassFilters)
            or not defaultFilters(query.filters) or (query.itemClassFilters and next(query.itemClassFilters)) then return end
        local request = {stage="browse", name=query.searchString:lower(), observed=time(), market=FMW.Pricing.Market()}
        pending = request
        C_Timer.After(15, function() if pending == request then pending = nil end end)
    end)
end

function LivePrice.Attach(frame, refresh)
    changed = refresh
    hookQueries()
    frame:RegisterEvent("AUCTION_HOUSE_SHOW")
    frame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
    frame:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    frame:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    frame:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR")
    frame:RegisterEvent("ITEM_KEY_ITEM_INFO_RECEIVED")
    for event in pairs(events) do frame:RegisterEvent(event) end
    frame:SetScript("OnEvent", function(_, event, key, auctionID)
        if secret(key) or secret(auctionID) then return finish(nil, "Auction results unavailable.") end
        if event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
            if event == "AUCTION_HOUSE_CLOSED" then finish() end
            -- Let Blizzard show or hide its frame before checking availability.
            C_Timer.After(0, notify)
            return
        end
        local request = pending
        if not request then return end
        if not request.done and FMWSettings.passive == false then return finish() end
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            if request.stage == "browse" or (request.summaryRequested and request.stage == "initial") then
                browseResult(request)
            end
            return
        end
        if event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" or event == "AUCTION_HOUSE_SHOW_ERROR" then
            return finish(nil, "Auction request failed. Try again.")
        end
        if request.stage == "browse" then return end
        if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
            if event ~= "ITEM_KEY_ITEM_INFO_RECEIVED" or key == request.key.itemID then advance() end
            return
        end
        if request.stage ~= "initial" and request.stage ~= "page" then return end

        local ah = C_AuctionHouse
        local complete
        if events[event] == "commodity" and key == request.key.itemID and request.commodity ~= false
            and (request.key.itemSuffix or 0) == 0 and (request.key.battlePetSpeciesID or 0) == 0 then
            if (request.key.itemLevel or 0) ~= 0 then
                local info = ah.GetItemKeyInfo(request.key)
                if secret(info) or not info or secret(info.isCommodity) or not info.isCommodity
                    or secret(info.isEquipment) or not fixedLevel(request.key, info) then return end
            end
            request.commodity = true
            complete = ah.HasFullCommoditySearchResults(key)
        elseif events[event] == "item" and not request.commodity and not auctionID and validKey(key) then
            if not matchesItemKey(key, request.key) then
                if not request.done or request.stage ~= "initial" or key.itemID ~= request.key.itemID
                    or (request.key.itemLevel or 0) ~= 0 then return end
                local info = ah.GetItemKeyInfo(key)
                if secret(info) or not info or secret(info.isEquipment) or not fixedLevel(key, info) then return end
                request.key = key
            end
            request.commodity = false
            complete = ah.HasFullItemSearchResults(key)
        else
            return
        end
        if secret(complete) then return finish(nil, "Auction results unavailable.") end
        if complete then
            summarize(request)
        elseif request.done then
            request.stage = "more"
            C_Timer.After(0, advance)
        end
    end)
end

function LivePrice.CanCheck()
    if not C_AuctionHouse then return false, "Live prices are unavailable on this client." end
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then
        return false, "Open the Auction House to check a live price."
    end
    if FMW.Scan and FMW.Scan.Busy() then return false, "Full scan in progress." end
    if pending and pending.done then return false, "Waiting for the Auction House…" end
    return true
end

function LivePrice.Cancel()
    if pending and pending.done then finish() end
end

function LivePrice.CancelPassive()
    if pending and not pending.done then pending = nil end
end

function LivePrice.Check(id, done, link)
    if secret(id) or secret(link) or not id or not LivePrice.CanCheck() then return end
    local request = { key = C_AuctionHouse.MakeItemKey(id), stage = "start", done = done,
        market = FMW.Pricing.Market(), link = link }
    pending = request
    C_Timer.After(15, function()
        if pending ~= request then return end
        if request.stage == "start" then
            finish(nil, "Auction House or item info not ready. Try again.")
        elseif request.stage == "initial" then
            finish(nil, request.summaryRequested and "No matching listings or AH summary received."
                or "No matching auction results received. Try again.")
        else
            finish(nil, "Incomplete auction pages. Try again.")
        end
    end)
    advance()
end
