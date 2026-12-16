-- Replay the search calls used by the native AH and Auctionator. No Market Watch window is open.
local addon, now, faction = {}, 1700000000, "Alliance"
local open, full, rows, requests, changes = true, true, {}, 0, 0
local frame, timers = { events = {} }, {}
function frame:RegisterEvent(event) self.events[event] = true end
function frame:SetScript(name, callback) self[name] = callback end
local function fire(event, ...)
    assert(frame.events[event], event)
    frame:OnEvent(event, ...)
end
function time() return now end
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return faction end
function RegionalUniqueNamesEnabled() return true end
Enum = { AuctionHouseSortOrder = { Price = 0, Buyout = 4, Bid = 3 }, GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function() return false end }
C_Timer = { After = function(delay, callback)
    if delay == 0 then callback() else timers[#timers + 1] = callback end
end }
FMWSettings = {}
FMWData = { snapshot = 0, items = {} }
AuctionHouseFrame = { IsShown = function() return open end }
function hooksecurefunc(target, name, callback)
    local fn = target[name]
    target[name] = function(...) fn(...); callback(...) end
end
local function query() requests = requests + 1 end
local function result(_, index) return rows[index] end
local function makeKey(id, level, suffix, pet)
    return { itemID = id, itemLevel = level or 0, itemSuffix = suffix or 0, battlePetSpeciesID = pet or 0 }
end
C_AuctionHouse = {
    SendSearchQuery = query, SendSellSearchQuery = query, SendBrowseQuery = query, SearchForItemKeys = query,
    RefreshItemSearchResults = query, RefreshCommoditySearchResults = query,
    RequestMoreItemSearchResults = query, RequestMoreCommoditySearchResults = query,
    IsThrottledMessageSystemReady = function() return true end,
    HasFullCommoditySearchResults = function() return full end, HasFullItemSearchResults = function() return full end,
    GetNumCommoditySearchResults = function() return #rows end, GetNumItemSearchResults = function() return #rows end,
    GetCommoditySearchResultInfo = result, GetItemSearchResultInfo = result, MakeItemKey = makeKey,
    GetItemKeyInfo = function(key)
        return { isEquipment = key.itemID == 10, isCommodity = key.itemID ~= 10, itemName = "Name" .. key.itemID }
    end,
}
for _, file in ipairs({ "Pricing", "LivePrice" }) do
    assert(loadfile("ForeverMarketWatch/" .. file .. ".lua"))("ForeverMarketWatch", addon)
end
local ah, p, live = C_AuctionHouse, addon.Pricing, addon.LivePrice
p.Init()
live.Attach(frame, function() changes = changes + 1 end)
local herb, boots, bear, eagle = makeKey(1), makeKey(10), makeKey(10, 0, 42), makeKey(10, 0, 43)
local commodity, item = "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED"

-- Unsolicited or partial results never trigger a write or page request.
rows = { { itemID = 1, unitPrice = 100, quantity = 8 } }
fire(commodity, 1)
assert(changes == 0)
ah.SendSearchQuery(herb, {}, false)
full = false
fire(commodity, 1)
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(changes == 0 and requests == 1)
full = true
fire("COMMODITY_SEARCH_RESULTS_ADDED", 1)
local quote = p.Get(1)
assert(quote.price == 100 and quote.units == 8 and quote.checked == now)
now = now + 10
fire(commodity, 1)
assert(changes == 1 and p.Get(1).checked == now - 10)
ah.RefreshCommoditySearchResults(1)
fire(commodity, 1)
assert(changes == 2 and requests == 2 and p.Get(1).checked == now)
assert(FMWData.items[1] == nil)
rows[1].containsOwnerItem, rows[1].containsAccountItem, rows[1].numOwnerItems = true, false, 2
ah.RefreshCommoditySearchResults(1)
fire(commodity, 1)
assert(p.Get(1).units == 6)

-- A superseding search invalidates late events. Exact results never overwrite broad prices.
now = now + 10
ah.SendSearchQuery(herb, {}, false)
ah.SendSearchQuery(bear, {}, true)
fire(commodity, 1)
rows = { { itemKey = bear, quantity = 1, buyoutAmount = 200 } }
fire(item, eagle)
fire(item, bear, 123)
assert(changes == 3)
fire(item, bear)
assert(p.Get(10, bear).price == 200 and not p.Get(10) and not p.Get(10, eagle))
now = now + 10
ah.SendSellSearchQuery(boots, {}, true)
rows[2] = { itemKey = eagle, quantity = 1, buyoutAmount = 300 }
fire(item, boots)
assert(p.Get(10).price == 200 and p.Get(10, eagle).price == 300)
now = now + 10
ah.RefreshItemSearchResults(eagle)
rows = { { itemKey = eagle, quantity = 1, buyoutAmount = 90 } }
fire(item, eagle)
assert(p.Get(10, eagle).price == 90 and p.Get(10).price == 200)

-- Filtered or canceled queries, mismatches, dropped messages and timeouts preserve prior quotes.
local saved = changes
ah.SendSearchQuery(bear, {}, true, 1, 10)
fire(item, bear)
ah.SendSearchQuery(bear, {}, true)
fire(item, bear) -- wrong row key
ah.SendSearchQuery(herb, {}, false)
ah.SendBrowseQuery({})
rows = {}
fire(commodity, 1)
ah.SendSearchQuery(herb, {}, false)
fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
fire(commodity, 1)
ah.SendSearchQuery(herb, {}, false)
for _, callback in ipairs(timers) do callback() end
fire(commodity, 1)
ah.SendSearchQuery(herb, {}, false)
faction = "Horde"
fire(commodity, 1)
faction = "Alliance"
assert(changes == saved and p.Get(1).price == 100)

-- An opt-out cancels an existing observation even after immediate re-enable.
ah.SendSearchQuery(herb, {}, false)
FMWSettings.passive = false
live.CancelPassive()
FMWSettings.passive = true
fire(commodity, 1)
assert(changes == saved)

-- A malformed or unreadable row invalidates the whole result, not just the affected listing.
local masked = {}
function issecretvalue(v) return v == masked end
for _, invalid in ipairs({ { quantity = 1 }, { quantity = masked, unitPrice = 10 },
    { quantity = 2, unitPrice = masked }, { quantity = 2, unitPrice = 10, containsOwnerItem = masked },
    { quantity = 1, unitPrice = 10, itemID = 123 } }) do
    rows = { { quantity = 3, unitPrice = 90 }, invalid }
    ah.RefreshCommoditySearchResults(1)
    fire(commodity, 1)
    assert(changes == saved and p.Get(1).price == 100)
end
ah.SendSearchQuery(bear, {}, false)
fire(item, { itemID = 10, itemSuffix = masked })
assert(changes == saved)
rows = {}

-- A spurious complete event with no cached result set must not erase the last quote.
local hasResults = false
ah.HasSearchResults = function(key)
    assert(key.itemID == 1 or key.itemID == 10)
    return hasResults
end
ah.SendSearchQuery(herb, {}, false)
fire(commodity, 1)
local failure
live.Check(10, function(q, message) assert(not q); failure = message end)
fire(item, boots)
assert(failure and changes == saved and p.Get(1).price == 100 and p.Get(10).price == 200)
hasResults = true

-- A confirmed empty result supersedes a listing. Disabled observers leave manual checks intact.
now = now + 10
ah.SendSearchQuery(herb, {}, false)
fire(commodity, 1)
assert(p.Get(1).empty)
FMWSettings.passive = false
rows = { { quantity = 1, unitPrice = 99 } }
ah.SendSearchQuery(herb, {}, false)
fire(commodity, 1)
assert(p.Get(1).empty)
now = now + 10
live.Check(1, function(q) assert(q.price == 99) end)
fire(commodity, 1)
assert(p.Get(1).price == 99)
local empty
rows = { { itemKey = bear, quantity = 1, bidAmount = 50 } }
live.Check(10, function(q) empty = q end)
fire(item, boots)
assert(empty.empty and not empty.price and empty.units == 0 and empty.checked == now)
FMWSettings.passive = true
now = now + 10
rows = { { itemKey = bear, quantity = 1, buyoutAmount = 200 }, { itemKey = eagle, quantity = 1, buyoutAmount = 300 } }
local manual
live.Check(10, function(q) manual = q end, "item:10::::::43")
fire(item, boots)
assert(manual and manual.price == 300)
rows = { { itemKey = boots, quantity = 1, buyoutAmount = 120 } }
live.Check(10, function(q) manual = q end, "item:10::::::43")
fire(item, boots)
assert(not manual and p.Get(10, eagle).price == 300, "A broad result must not imply an exact variant is unavailable")
-- Even a suffix-free equipment level remains a separate variant.
local gear = makeKey(10, 25)
local broad = p.Get(10).price
rows = { {itemKey=gear, quantity=1, buyoutAmount=15} }
ah.SendSearchQuery(gear, {}, false)
fire(item, gear)
assert(p.Get(10, gear).price == 15 and p.Get(10).price == broad)

-- Forever includes the fixed item level in stackable material searches.
local air = makeKey(7069, 25)
local oldInfo = ah.GetItemKeyInfo
ah.GetItemKeyInfo = function(key)
    if key.itemID == 7069 then return { isEquipment=false, isCommodity=false, itemName="Elemental Air" } end
    return oldInfo(key)
end
ah.HasSearchResults = function(key) return key.itemID == 7069 end
now = now + 10
FMWData.snapshot, FMWData.items[7069] = now - 60, {ask=13599}
rows = { {itemKey=air, quantity=3, buyoutAmount=39900} }
local before = requests
ah.SendSearchQuery(air, {}, false)
fire(item, air)
assert(requests == before + 1 and p.Get(7069).price == 13300 and p.Get(7069).source == "search")
assert(p.Get(7069, air).price == 13300 and FMWData.items[7069].ask == 13599)
now = now + 1
assert(p.Cost(p.Get(7069), 3) == 39900)
local checked, sent
local buy = ah.SendSearchQuery
ah.SendSearchQuery = function(key, sorts, ...)
    sent = key
    assert(sorts[1].sortOrder == 4 and sorts[2].sortOrder == 3)
    return buy(key, sorts, ...)
end
local browse = {itemKey=air, minPrice=13300, totalQuantity=340, containsOwnerItem=false}
ah.GetBrowseResults = function() return {browse} end
ah.HasFullBrowseResults = function() return full end
live.Check(7069, function(q) checked = q end)
assert(sent.itemID == 7069 and sent.itemLevel == 25 and requests == before + 2)
fire(item, makeKey(7069, 25, 14))
assert(not checked)
rows[1].buyoutAmount = 39600
fire(item, air)
assert(checked and checked.price == 13200 and checked.units == 3 and p.Get(7069).price == 13200)
-- Without a browse row, the cached item level still identifies the buy query.
ah.GetBrowseResults = function() return {} end
C_Item = {GetItemInfo=function() return "Elemental Air", nil, 1, 25 end}
now = now + 1
checked = nil
live.Check(7069, function(q) checked = q end)
assert(sent.itemLevel == 25)
fire(item, sent)
assert(checked and checked.price == 13200 and p.Cost(checked, 3) == 39600)
-- A suffix-specific observation must never reprice the unsuffixed material.
local special = makeKey(7069, 25, 14)
rows = { {itemKey=special, quantity=1, buyoutAmount=12} }
ah.SendSearchQuery = buy
ah.SendSearchQuery(special, {}, false)
fire(item, special)
assert(p.Get(7069, special).price == 12 and p.Get(7069).price == 13200)
rows = {}
ah.RefreshItemSearchResults(air)
fire(item, air)
assert(p.Get(7069).empty and p.Get(7069, air).empty)

-- Exact name searches can stop at the browse list. No additional traffic is allowed.
ah.GetBrowseResults = function() return {browse} end
local updated = "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"
local function browseName(name)
    ah.SendBrowseQuery({searchString=name})
    fire(updated)
end
before = requests
now = now + 1
browseName("Elemental")
full = false
browseName("Elemental Air")
full, browse.containsOwnerItem = true, true
browseName("Elemental Air")
browse.containsOwnerItem = false
FMWSettings.passive = false
browseName("Elemental Air")
FMWSettings.passive = true
assert(p.Get(7069).empty)
browseName("elemental air")
local quote = p.Get(7069)
assert(requests == before + 5 and quote.summary and quote.price == 13300 and not quote.units)
assert(not p.Cost(quote, 1) and quote.total == 340)
browse.minPrice = 13000
fire(updated)
assert(p.Get(7069).price == 13300)
-- A silent manual item query can fall back once to a fresh single-key summary.
now = now + 1
timers, checked = {}, nil
live.Check(7069, function(q) checked = q end)
assert(not checked)
timers[2]()
fire(updated)
assert(checked and checked.price == 13000 and checked.summary and requests == before + 7)
-- Changing views must cancel a scheduled fallback before it touches the AH.
timers = {}
live.Check(7069, function(q) assert(not q) end)
live.Cancel()
timers[2]()
assert(requests == before + 8)
-- Live Forever trace: 7069:25:0:0 is a commodity, with ID-only reply events.
ah.GetItemKeyInfo = function() return {isCommodity=true,isEquipment=false,isPet=false,itemName="Elemental Air"} end
ah.MakeItemKey = function(id, level, suffix, pet)
    return makeKey(id, level or (id == 7069 and 25 or 0), suffix, pet)
end
now = now + 1
rows = {{itemID=7069, quantity=538, unitPrice=13599}}
ah.SendSearchQuery(air, {}, false)
fire(commodity, 7069)
assert(p.Get(7069).price == 13599 and p.Get(7069).units == 538 and not p.Get(7069).empty)
local afterAir = changes
fire(commodity, 7069)
assert(changes == afterAir, "Duplicate commodity notification must not write a second quote")
now = now + 1
checked = nil
rows[1].unitPrice = 13300
live.Check(7069, function(q) checked=q end)
fire(commodity, 7069)
assert(checked and checked.price == 13300 and p.Get(7069).price == 13300 and p.Get(7069).checked == now)
ah.SendSearchQuery(special, {}, false)
fire(commodity, 7069)
assert(p.Get(7069, special).price == 12)
now = now + 1
rows = {}
ah.RefreshCommoditySearchResults(7069)
fire(commodity, 7069)
assert(p.Get(7069).empty and p.Get(7069).lastPrice == 13300)
now = now + 1
AUCTION_HOUSE_DEFAULT_FILTERS = {[6]=true,[7]=true,[8]=true,[9]=true,[10]=true,[11]=true,[12]=true}
browse.minPrice = 13599
ah.SendBrowseQuery({searchString="elemental air",filters={6,7,8,9,10,11,12}})
fire(updated)
assert(p.Get(7069).summary and p.Get(7069).price == 13599)
browse.minPrice = 1
ah.SendBrowseQuery({searchString="elemental air",filters={6,7}})
fire(updated)
assert(p.Get(7069).price == 13599)
ah.SendSearchQuery(herb, {}, true)
open = false
fire("AUCTION_HOUSE_CLOSED")
rows = {}
fire(commodity, 1)
assert(p.Get(1).price == 99)
print("Passive and manual live price checks passed.")
