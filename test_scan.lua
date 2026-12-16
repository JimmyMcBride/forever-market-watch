-- Run from the repository root using Lua 5.1. Simulates the Forever replicate API.
local addon, now, shown, ready = {}, 1800000000, false, true
local requests, commits, total, invalid = 0, 0, 4
local timers, frame, faction = {}, {}, "Alliance"
local secret = {}
function issecretvalue(value) return value == secret end
function time() return now end
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return faction end
function UnitName() return "Tester", "TestRealm" end
UnitFullName = UnitName
function GetNormalizedRealmName() return "TestRealm" end
function GetRealmName() return "TestRealm" end
function RegionalUniqueNamesEnabled() return true end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function() return false end }
FMWSettings = {}
AuctionHouseFrame = { IsShown = function() return shown end }
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay, callback } end }
local function tick(delay)
    local queue = timers
    timers = {}
    for _, t in ipairs(queue) do
        if t[1] == delay then t[2]() else timers[#timers + 1] = t end
    end
end
function CreateFrame() return frame end
function frame:RegisterEvent(event) self[event] = true end
function frame:SetScript(event, handler) self[event] = handler end
local function event(name)
    assert(frame[name], name)
    frame:OnEvent(name)
end
local function open()
    shown = true
    event("AUCTION_HOUSE_SHOW")
    tick(0)
end
local function close()
    shown = false
    event("AUCTION_HOUSE_CLOSED")
end
function hooksecurefunc(target, name, hook)
    local fn = target[name]
    target[name] = function(...) fn(...); hook(...) end
end
C_AuctionHouse = {
    ReplicateItems = function() requests = requests + 1 end,
    GetNumReplicateItems = function() return total end,
    IsThrottledMessageSystemReady = function() assert(shown); return ready end,
    MakeItemKey = function(id) return { itemID = id } end,
    GetItemKeyInfo = function(key) return { isCommodity = key.itemID ~= 2 } end,
    GetReplicateItemLink = function(i) return i == 1 and "item:2" end,
    GetReplicateItemInfo = function(i)
        assert(i >= 0 and i < total)
        if invalid == i then return end
        -- Missing item data cannot invalidate a bid-only row. Hidden names
        -- do not prevent pricing when the item ID and buyout are available.
        if i == 2 then return nil, nil, nil, nil, nil, nil, nil, nil, nil, 0 end
        if i == 0 then return secret, nil, 2, 1, nil, 0, nil, 1, 1, 200, 0, nil, nil, secret, nil, 0, 1, false end
        local buyout = i == 3 and 8 or 200
        local owner = i == 3 and "Tester" or "Seller"
        local id = i == 1 and 2 or 1
        return "Item " .. id, nil, 2, 1, nil, 0, nil, 1, 1, buyout, 0, nil, nil, owner, nil, 0, id, true
    end,
}
local function load(name)
    assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", addon)
end
load("Pricing")
local P = addon.Pricing
P.Init()
load("Scan")
local scan = addon.Scan
scan.Init(function(committed) if committed then commits = commits + 1 end end)
local result = "REPLICATE_ITEM_LIST_UPDATE"

-- Off by default. Manual controls, account throttle and timeout.
assert(not scan.Start())
open()
assert(requests == 0 and scan.Status())
ready = false
assert(not scan.Start())
ready = true
assert(scan.Start() and scan.Busy() and not scan.Start() and requests == 1)
tick(45)
assert(not scan.Busy() and commits == 0)
assert(scan.Start())
event(result)
local last, count = P.LastScan()
assert(commits == 1 and last == now and count == 2 and not scan.Busy())
assert(not scan.Start() and select(2, scan.Status()):find("15:00", 1, true))
local quote = P.Get(1)
assert(quote.price == 100 and quote.units == 2 and quote.ownershipUnknown)
assert(P.Get(2).price == 100)
close()
now = now + 900

-- One auto attempt per opening, no delayed retry after throttling.
FMWSettings.autoScan = true
ready = false
open()
ready = true
tick(0)
assert(requests == 2)
close()
open()
open()
assert(requests == 3 and scan.Busy())
total = 400
event(result)
local available, _, progress = scan.Status()
assert(not available and progress > 0 and progress < 1 and commits == 1)
close()
tick(0)
assert(not scan.Busy() and commits == 1 and P.LastScan() == last)
now = now + 900

-- Invalid page, changed market and incomplete lists never replace valid data.
open()
invalid = 300
event(result)
tick(0)
assert(not scan.Busy() and commits == 1 and P.LastScan() == last)
invalid = nil
now = now + 900
local getRow = C_AuctionHouse.GetReplicateItemInfo
assert(scan.Start())
event(result)
C_AuctionHouse.GetReplicateItemInfo = function() error("auction data unavailable") end
tick(0)
assert(not scan.Busy() and commits == 1 and P.LastScan() == last)
C_AuctionHouse.GetReplicateItemInfo = getRow
now = now + 900
local getCount = C_AuctionHouse.GetNumReplicateItems
assert(scan.Start())
C_AuctionHouse.GetNumReplicateItems = function() error("client busy") end
event(result)
C_AuctionHouse.GetNumReplicateItems = getCount
assert(not scan.Busy() and commits == 1 and P.LastScan() == last)
assert(scan.Start())
event(result)
faction = "Horde"
tick(0)
faction = "Alliance"
assert(not scan.Busy() and commits == 1 and P.LastScan() == last)
now = now + 900
assert(scan.Start())
event(result)
total = 300
tick(0)
assert(not scan.Busy() and commits == 1 and P.LastScan() == last)
now = now + 900
close()

-- Coexistence: do not submit while Auctionator scans. Only reuse observed requests.
Auctionator = {}
AuctionatorIncrementalScanFrame = { doingFullScan = true }
local previous = requests
open()
tick(2.5)
assert(requests == previous and not scan.Start())
AuctionatorIncrementalScanFrame.doingFullScan = false
close()
open()
C_AuctionHouse.ReplicateItems()
tick(2.5)
assert(requests == previous + 1)
event(result)
now = now + 1
local bucket = {}
P.Add(bucket, 1, nil, 125, 3, false, false, "Item 1")
P.Commit(bucket, "search", now, P.Market())
tick(0)
assert(commits == 2 and P.LastScan() == now and P.Get(1).price == 125)
close()
FMWSettings.autoScan = false
now = now + 900
open()
tick(2.5)
assert(requests == previous + 1)
event(result)
assert(commits == 2 and not scan.Busy())
now = now + 900

-- Client placeholders must not spoil an otherwise complete scan. Retry
-- uncached items once, with one load per ID even if there are many listings.
local getInfo = C_AuctionHouse.GetItemKeyInfo
local loads, cached = {}, false
C_Item = {
    DoesItemExistByID = function(id) return id ~= 99 end,
    RequestLoadItemDataByID = function(id) loads[id] = (loads[id] or 0) + 1 end,
}
function C_AuctionHouse.GetItemKeyInfo(key)
    if cached and key.itemID == 42 then return { itemName = "Recovered", isCommodity = true } end
end
function C_AuctionHouse.GetReplicateItemInfo(i)
    local id = ({ 0, 99, 41, 42, 42, 43 })[i+1]
    return nil, nil, id == 41 and 0 or 5, 1, nil, 0, nil, 1, 1, 500, 0, nil, nil, nil, nil, 0, id, false
end
total = 6
assert(scan.Start())
event(result)
assert(scan.Busy() and commits == 2 and loads[42] == 1 and loads[43] == 1 and not loads[99])
cached = true
tick(1)
assert(not scan.Busy() and commits == 3 and select(2, P.LastScan()) == 2)
assert(P.Get(42).units == 10 and P.Get(42).name == "Recovered" and P.Cost(P.Get(42), 2) == 200)
assert(P.Get(43).price == 100 and P.Get(43).stackCost == nil and P.Cost(P.Get(43), 2) == nil)
assert(not P.Get(99) and not P.Get(41))
now = now + 900
total = 3
assert(scan.Start())
event(result)
assert(not scan.Busy() and commits == 3 and P.Get(42).price == 100)
now = now + 900
total = 6
assert(scan.Start())
event(result)
close()
tick(1)
assert(not scan.Busy() and commits == 3 and P.Get(42).price == 100)
C_AuctionHouse.GetItemKeyInfo = getInfo
C_Item = nil
now = now + 900
open()

-- Synthetic large scan. The timer loop yields between batches in the client.
total = 50000
function C_AuctionHouse.GetReplicateItemInfo(i)
    local id = 1000 + i % 5000
    return "Item " .. id, nil, 2, 1, nil, 0, nil, 1, 1, i + 20, 0, nil, nil, nil, nil, 0, id, true
end
assert(scan.Start())
collectgarbage("collect")
local start, memory = os.clock(), collectgarbage("count")
event(result)
local batches, slowest = 1, os.clock() - start
while scan.Busy() do
    local before = os.clock()
    tick(0)
    slowest = math.max(slowest, os.clock() - before)
    batches = batches + 1
    assert(batches <= total)
end
assert(commits == 4 and select(2, P.LastScan()) == 5000 and batches > 1)
print(("Full scan checks passed. %d listings in %d batches, %.1f ms CPU, %.1f ms largest step, %.1f MiB heap delta."):format(
    total, batches, (os.clock()-start)*1000, slowest*1000, (collectgarbage("count") - memory)/1024))

-- Silent replicate request: fall back to the paged AH summary, never invent
-- depth, mark absent items empty, or publish a canceled page.
close()
now = now + 901
local ah, pages, more, full = C_AuctionHouse, {}, 0, false
local function row(id, price, qty, owned)
    return {itemKey={itemID=id}, minPrice=price, totalQuantity=qty, containsOwnerItem=owned or false}
end
function ah.SendBrowseQuery(query) assert(query.searchString == "") end
function ah.GetBrowseResults() return pages end
function ah.HasFullBrowseResults() return full end
function ah.RequestMoreBrowseResults() more = more + 1 end
load("Scan")
scan = addon.Scan
scan.Init(function(done) if done then commits = commits + 1 end end)
local updated, added = "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
open()
assert(scan.Start())
tick(10)
assert(select(2,scan.Status()):find("summary"))
pages = {row(8001, 40, 23), row(8002, 25, 3, true)}
ready = false
event(updated)
tick(0)
assert(more == 0 and not P.Get(8001))
ready = true
event("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
tick(0)
assert(more == 1)
pages[3],full = row(8003, 60, 44),true
frame:OnEvent(added, {pages[3]})
tick(0)
local q = P.Get(8001)
assert(not scan.Busy() and q.price == 40 and q.total == 23 and not q.units and not P.Cost(q, 2))
assert(not P.Get(8002) and P.Get(8003).price == 60 and P.Get(1000).price == 10)
assert(commits == 5 and select(2,P.LastScan()) == 2)
now = now + 901
assert(scan.Start())
tick(10)
pages, full = {row(8001, 9, 2)}, false
event(updated)
ah.SendBrowseQuery({searchString=""})
tick(0)
assert(not scan.Busy() and more == 1 and P.Get(8001).price == 40)
assert(scan.Start())
tick(10)
event(updated)
close()
tick(0)
assert(not scan.Busy() and more == 1 and commits == 5)
open()
assert(scan.Start())
tick(10)
tick(20)
assert(not scan.Busy() and commits == 5)
print("Paged summary, ownership, interruption, timeout and throttle checks passed.")
-- A late listing event cannot overwrite an active summary or send a second query.
now = now + 901
assert(scan.Start())
tick(10)
event(result)
assert(scan.Busy())
pages, full = {row(8001, 55, 10)}, true
event(updated)
assert(not scan.Busy() and commits == 6 and P.Get(8001).price == 55)
assert(P.Get(8003).price == 60 and scan.Status())
assert(not scan.Start(true) and not scan.Busy())
local before = requests
ready = false
assert(not scan.Start())
ready = true
AuctionatorIncrementalScanFrame.doingFullScan = true
assert(not scan.Start())
AuctionatorIncrementalScanFrame.doingFullScan = false
assert(scan.Start() and requests == before)
event(updated)
assert(not scan.Busy() and commits == 7)
now = now + 901
assert(scan.Start())
tick(10)
pages, full = {row(8001, 65, 4)}, false
event(updated)
tick(0)
full = true
frame:OnEvent(added, {row(8002, 90, 1)})
assert(not scan.Busy() and commits == 7 and P.Get(8001).price == 55)
now = now + 901
ah.GetReplicateItemInfo = function() return nil end
assert(scan.Start())
event(result)
assert(scan.Busy() and select(2,scan.Status()):find("summary"))
event(updated)
assert(not scan.Busy() and commits == 8 and P.Get(8001).price == 65)
print("Late replicate and incomplete summary checks passed.")
