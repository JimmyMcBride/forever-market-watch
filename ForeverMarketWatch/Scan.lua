local _, FMW = ...
local P = FMW.Pricing
local Scan = {}
FMW.Scan = Scan

local request, opening, changed, notice
local sending = false
local function open()
    return AuctionHouseFrame and AuctionHouseFrame:IsShown()
end

function Scan.Busy()
    return request ~= nil
end

local function supported()
    local ah = C_AuctionHouse
    return ah and ah.ReplicateItems and ah.GetNumReplicateItems and ah.GetReplicateItemInfo
end

local function plain(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function canBrowse()
    local ah = C_AuctionHouse
    return ah.SendBrowseQuery and ah.GetBrowseResults and ah.HasFullBrowseResults and ah.RequestMoreBrowseResults
end

local function cooldown()
    local last, now = FMWSettings.lastReplicate, time()
    if type(last) == "number" and last <= now and now - last < 900 then
        return last + 900 - now
    end
end

function Scan.Status()
    if not supported() then return false, "Full scans unavailable on this client." end
    if request then
        if request.summary then return false, ("Reading AH summary: %d results…"):format(request.rows) end
        if not request.total then
            return false, ("Waiting for auction listings… %ds"):format(math.max(0, time() - request.observed))
        end
        if request.retry then return false, "Checking uncached items…" end
        return false, ("Processing %d / %d listings"):format(request.done, request.total), request.done / request.total
    end
    if not open() then return false, "Visit an auctioneer to scan." end
    if (AuctionatorFullScanFrame and AuctionatorFullScanFrame.inProgress)
        or (AuctionatorIncrementalScanFrame and AuctionatorIncrementalScanFrame.doingFullScan) then
        return false, "Auctionator is scanning."
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
        return false, "Auction House busy. Try again shortly."
    end
    if FMW.LivePrice and not FMW.LivePrice.CanCheck() then
        return false, "Waiting for a price check."
    end
    -- The full-listing cooldown does not block ordinary AH browse queries.
    local left = cooldown()
    if left then
        local remaining = ("%d:%02d"):format(math.floor(left / 60), left % 60)
        if canBrowse() then
            return true, (notice or "") .. "Scan AH uses summary. Full scan in " .. remaining
        end
        return false, (notice or "") .. "Next scan in " .. remaining
    end
    return true, notice or "Ready to scan."
end

local function stop(message)
    request, notice = nil, message
    changed()
end

-- A full browse query exposes minima and total supply, not individual auctions.
-- Stage pages separately so a search, a closed AH or a missing page cannot
-- turn partial results into a market-wide absence claim.
local function sendPage()
    local r, ah = request, C_AuctionHouse
    if not r or not r.pending then return end
    if not open() or P.Market() ~= r.market then return stop("Scan interrupted.") end
    if ah.IsThrottledMessageSystemReady and not ah.IsThrottledMessageSystemReady() then return end
    r.pending = nil
    sending = true
    local ok
    if r.rows == 0 then
        r.first = true
        ok = pcall(ah.SendBrowseQuery, {searchString="", sorts={}, filters={}, itemClassFilters={}})
    else
        ok = pcall(ah.RequestMoreBrowseResults)
    end
    sending = false
    if not ok then stop("AH summary unavailable. Try again.") end
end

local function queuePage(r)
    local token = {}
    r.pending, r.page = true, token
    C_Timer.After(20, function()
        if request and request.page == token then stop("AH summary timed out. Try again.") end
    end)
    C_Timer.After(0, function()
        if request and request.page == token then sendPage() end
    end)
    changed()
end

local function startSummary(r)
    if request ~= r or not r.own or r.total or r.summary or not canBrowse() then return end
    if r.searchChanged or (AuctionatorIncrementalScanFrame and AuctionatorIncrementalScanFrame.doingFullScan) then
        return stop("Search changed. Try Scan AH again.")
    end
    r.summary, r.rows, r.observed = {}, 0, time()
    queuePage(r)
    sendPage()
end

local function readPage(r, first, added)
    local ah = C_AuctionHouse
    if r.pending or first ~= (r.first == true) or not open() or P.Market() ~= r.market then return false end
    r.first = nil
    local rows = first and ah.GetBrowseResults() or added
    if not rows or #rows == 0 then return false end
    for _, row in ipairs(rows) do
        local key, price, qty = row.itemKey, plain(row.minPrice), plain(row.totalQuantity)
        local id = plain(key.itemID)
        if not id or not price or not qty then return false end
        -- If our own auction is in the group we cannot tell whose ask is lowest.
        if id > 0 and price > 0 and qty > 0 and plain(row.containsOwnerItem) == false then
            local name = C_Item and C_Item.GetItemNameByID and plain(C_Item.GetItemNameByID(id))
            local function add(k)
                local q = r.summary[k] or {id=id, name=name, price=price, total=0, summary=true, ownershipUnknown=true}
                q.price, q.total = math.min(q.price, price), q.total + qty
                r.summary[k] = q
            end
            add(id)
            local variant = P.Key(id, key)
            if variant ~= id then
                add(variant)
                r.summary[id].allVariants = true
            end
        end
    end
    r.rows = r.rows + #rows
    local full = plain(ah.HasFullBrowseResults())
    if full == nil then return false end
    if not full then queuePage(r); return true end
    if #ah.GetBrowseResults() ~= r.rows or not next(r.summary) then return false end
    local count = P.Commit(r.summary, "scan", r.observed, r.market, true)
    if not count then return false end
    request, notice = nil, ("AH summary: %d items updated. "):format(count)
    changed(true)
    return true
end

local function begin(own)
    -- Keep only a token alive through the timeout, not the staged listings.
    local token = {}
    request, notice = { market = P.Market(), observed = time(), token = token, own = own }, nil
    if own and canBrowse() then
        C_Timer.After(10, function()
            if request and request.token == token then startSummary(request) end
        end)
    end
    C_Timer.After(45, function()
        if request and request.token == token and not request.total and not request.summary then stop("Scan timed out. Try again.") end
    end)
    changed()
end

function Scan.Start(automatic)
    if not Scan.Status() then return false end
    if cooldown() then
        if automatic then return false end
        request, notice = {own = true, market = P.Market()}, nil
        startSummary(request)
        return request ~= nil
    end
    begin(true)
    sending = true
    local ok = pcall(C_AuctionHouse.ReplicateItems)
    sending = false
    if not ok then
        if request and canBrowse() then startSummary(request) else stop("Scan failed. Try again.") end
    end
    return ok or request ~= nil
end

local function collect(current, index)
    local ah = C_AuctionHouse
    -- Replicate indices start at zero. Buyout is the cost of the entire listing.
    local name, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, fullName, sale, id, loaded =
        ah.GetReplicateItemInfo(index)
    name, owner, fullName = plain(name), plain(owner), plain(fullName)
    buyout, sale = plain(buyout), plain(sale)
    local seller = fullName ~= "" and fullName or owner
    if buyout == 0 or sale == 1 or (seller and P.Owned(seller)) then return true end
    id, count = plain(id), plain(count)
    -- Zero-sized and nonexistent entries are client placeholders. An unreadable
    -- required field is different: we cannot establish a complete result.
    if id == 0 or count == 0 then return true end
    if not id or id < 0 or not count or count < 0 or not buyout or buyout < 0 then return false end
    local commodity = current.commodities[id]
    if commodity == nil then
        if C_Item and C_Item.DoesItemExistByID and plain(C_Item.DoesItemExistByID(id)) == false then return true end
        local info = ah.GetItemKeyInfo and ah.MakeItemKey and ah.GetItemKeyInfo(ah.MakeItemKey(id))
        if plain(info) then commodity = plain(info.isCommodity) end
        current.commodities[id] = commodity
        if not name and plain(info) then name = plain(info.itemName) end
    end
    local link = not commodity and ah.GetReplicateItemLink and plain(ah.GetReplicateItemLink(index)) or nil
    if not current.retry and (commodity == nil or (not commodity and not link and plain(loaded) == false)) then
        current.deferred[#current.deferred + 1] = index
        if not current.requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
            current.requested[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
        return true
    end
    if commodity == nil then
        -- A valid unit quote is still useful. Don't infer stack rules, variant
        -- availability or a bulk purchase cost from missing metadata.
        current.uncertain[id] = true
        link = nil
    end
    P.Add(current.bucket, id, link, buyout / count, count, commodity == false, not seller or seller == "", name)
    return true
end

-- Resolve client data before publishing. Restricted data or an invalidated
-- result set must not leave a half-written scan or a stuck progress bar.
local function readBatch(current)
    if not open() or P.Market() ~= current.market or plain(C_AuctionHouse.GetNumReplicateItems()) ~= current.total then
        return false
    end
    local limit = current.retry and #current.deferred or current.total
    for _ = 1, 250 do
        if current.done == limit then break end
        local index = current.retry and current.deferred[current.done + 1] or current.done
        if not collect(current, index) then return false end
        current.done = current.done + 1
    end
    return true
end

local function interrupted(current, message)
    if current.own and canBrowse() and open() and P.Market() == current.market then
        -- Discard the failed listing batch before staging an independent summary.
        request = {own = true, market = current.market}
        return startSummary(request)
    end
    stop(message)
end

local function batch(current)
    if request ~= current then return end
    local ok, complete = pcall(readBatch, current)
    if not ok or not complete then return interrupted(current, "Scan interrupted. ") end
    if current.done < (current.retry and #current.deferred or current.total) then
        changed()
        C_Timer.After(0, function() batch(current) end)
        return
    end
    if not current.retry and #current.deferred > 0 then
        current.retry, current.done = true, 0
        changed()
        C_Timer.After(1, function() batch(current) end)
        return
    end
    if not next(current.bucket) then return interrupted(current, "No usable scan data. ") end
    for id in pairs(current.uncertain) do
        local q = current.bucket[id]
        q.unspecified, q.stack, q.stackCost, q.tiers = true, nil, nil, nil
    end
    local updated = P.Commit(current.bucket, "scan", current.observed, current.market)
    if not updated then return stop("Scan discarded. ") end
    request, notice = nil, ("%d items updated. "):format(updated)
    changed(true)
end

function Scan.Init(callback)
    if changed then return end
    changed = callback
    if not supported() then return end
    local events = CreateFrame("Frame")
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:RegisterEvent("AUCTION_HOUSE_CLOSED")
    events:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    if canBrowse() then
        events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
        events:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
        if hooksecurefunc then
            for _, method in ipairs({"SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery",
                "SearchForFavorites", "SearchForItemKeys", "RefreshItemSearchResults", "RefreshCommoditySearchResults"}) do
                if C_AuctionHouse[method] then
                    hooksecurefunc(C_AuctionHouse, method, function()
                        if sending or not request then return end
                        if request.summary then return stop("Search changed. Try Scan AH again.") end
                        request.searchChanged = true
                    end)
                end
            end
        end
    end
    events:SetScript("OnEvent", function(_, event, added)
        if event == "AUCTION_HOUSE_SHOW" then
            if opening then return end
            opening, notice = {}, nil
            local token = opening
            if FMWSettings.autoScan then
                -- Let Auctionator start its own full or delayed incremental scan first.
                C_Timer.After(Auctionator and 2.5 or 0, function()
                    if opening == token and FMWSettings.autoScan then Scan.Start(true) end
                end)
            end
            changed()
        elseif event == "AUCTION_HOUSE_CLOSED" then
            opening = nil
            stop(nil)
        elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
            sendPage()
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            if not request or not request.summary then return end
            local ok, accepted = pcall(readPage, request, event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", added)
            if not ok or not accepted then stop("AH summary interrupted. Try again.") end
        elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
            local ok, total = pcall(C_AuctionHouse.GetNumReplicateItems)
            if request and request.summary then
                if ok and plain(total) and total > 0 then FMWSettings.lastReplicate = time() end
                return
            end
            if request and request.own and not request.total and canBrowse() and (not ok or not plain(total) or total <= 0) then
                return startSummary(request)
            end
            if not ok or not plain(total) or total <= 0 then return stop("No scan data. Try again.") end
            FMWSettings.lastReplicate = time()
            if not request then return changed() end
            if request.total then return stop("Listings replaced. ") end
            request.total, request.done, request.bucket, request.commodities = total, 0, {}, {}
            request.deferred, request.requested, request.uncertain = {}, {}, {}
            batch(request)
        end
    end)
    -- Reuse an external scan only when we witnessed its request at this house.
    if hooksecurefunc then
        hooksecurefunc(C_AuctionHouse, "ReplicateItems", function()
            if sending or not open() then return end
            if request then return stop("Overlapping scans. ") end
            begin()
        end)
    end
end
