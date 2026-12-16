-- No client required. Simulate account-wide SavedVariables, market switches and reloads.
local now, region, faction, player = 1800000000, 1, "Alliance", "Scout"
local rules, regional, connected, realm = {}, true, {}, "Home"
local zone, open = 1453, false
function time() return now end
function GetCurrentRegion() return region end
function UnitFactionGroup() return faction end
function UnitFullName() return player, realm end
function RegionalUniqueNamesEnabled() return regional end
function GetNormalizedRealmName() return realm end
function GetAutoCompleteRealms() return connected end
function GetBuildInfo() return "1.60.1", "", "", 16001 end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function(id) return rules[id] == true end }
C_Map = { GetBestMapForUnit = function() return zone end }
AuctionHouseFrame = { IsShown = function() return open end }
C_Item = {
    IsEquippableItem = function(id) return id == 10 end,
    GetDetailedItemLevelInfo = function() return 25 end,
}
FMWData = { market = "US Normal Alliance", snapshot = now - 1,
    items = { [1] = { ask = 400 }, [2] = { ask = 500 }, [10] = { ask = 300 } } }
FMWSettings = { tooltips = false }
local function reload()
    local addon = {}
    assert(loadfile("ForeverMarketWatch/Pricing.lua"))("ForeverMarketWatch", addon)
    addon.Pricing.Init()
    return addon.Pricing
end

local p = reload()
local function set(id, price, source, stamp)
    local rows = {}
    if price then p.Add(rows, id, nil, price, 1, false, false, "Item "..id)
    else p.Empty(rows, id) end
    assert(p.Commit(rows, source or "search", stamp or now, p.Market()))
end

-- Exact time ordering, including delayed scan completion and a confirmed zero-result search.
assert(not FMWSettings.autoScan and FMWSettings.passive and not FMWSettings.tooltips)
assert(p.Get(1).source == "snapshot" and not p.Get(3))
set(1, 200, "scan", now - 1)
assert(p.Get(1).source == "scan" and p.Get(1).price == 200)
assert(p.Get(2).empty and p.Get(2).lastPrice == 500)
set(1, 100, "search", now - 1)
set(1, 300, "scan", now - 1)
assert(p.Get(1).price == 100 and p.Get(1).limited)
set(1, 50)
set(1, 80, "scan", now - 1)
assert(p.Get(1).price == 50 and p.Get(1).checked == now)
now = now + 1
set(1, nil)
assert(p.Get(1).empty and p.Get(1).lastPrice == 50 and not p.Get(1).price)
now = now + 1
FMWData.snapshot = now
assert(p.Get(1).source == "snapshot" and p.Get(1).price == 400)
assert(not p.Get(1).limited and not p.Get(1).units)
assert(not p.Cost(p.Get(1), 1))
FMWData.items[1] = nil
assert(p.Get(1).empty)
set(1, 75, "scan")
assert(p.Get(1).status == "Fresh" and p.LastScan() == now)
now = now + 1800
assert(p.Get(1).status == "Aging")
now = now + 5400
assert(not p.Get(1).stale)
now, player = now + 1, "Alt"
p = reload()
assert(p.Get(1).status == "Stale" and p.Get(1).price == 75 and not p.Cost(p.Get(1), 1))
assert(p.Owned("Alt") and p.Owned("Scout-Home") and not p.Owned("Other"))
FMWSettings.maxHours, FMWSettings.freshMinutes = 4, 130
p = reload()
assert(p.Get(1).status == "Fresh" and p.Count() == 1 and p.LastScan() == now - 7201)
local _, id, name = p.Items()()
assert(id == 1 and name == "Item 1")

-- Faction, region, ruleset, neutral house, uncertain identity and connected realms.
local home = p.Market()
faction = "Horde"
assert(not p.Get(1) and not p.SnapshotCompatible())
assert(not p.Commit({}, "scan", now, home) and not p.LastScan())
set(1, 20)
faction = "Alliance"
assert(p.Get(1).price == 75)
region = 3
assert(not p.Get(1) and not p.SnapshotCompatible())
region, rules[1] = 1, true
assert(not p.Get(1) and not p.SnapshotCompatible())
rules[1], open, zone = nil, true, 1446
assert(not p.Get(1) and not p.SnapshotCompatible())
set(1, 33)
faction = "Horde"
assert(p.Get(1).price == 33)
faction, zone = "Alliance", nil
assert(not select(3, p.Market()) and not p.Get(1))
set(1, 66)
assert(p.Get(1).price == 66)
p = reload()
assert(not p.Get(1))
zone, open = 1453, false
assert(p.Get(1).price == 75)
FMWData.market = "US Normal Horde"
assert(not p.SnapshotCompatible() and not p.Get(2))
FMWData = nil
regional, connected = false, { "Home", "Other" }
set(1, 77)
connected, realm = { "Other", "Home" }, "Other"
assert(p.Get(1).price == 77)
realm = "Unverified"
assert(not p.Get(1))
regional, realm = true, "Home"
assert(p.Get(1).price == 75)

-- Compare tier quantities before rounding. Never extrapolate beyond available stock.
local rows = {}
p.Add(rows, 3, nil, 1000, 40, false)
p.Add(rows, 3, nil, 100, 1, false)
p.Add(rows, 3, nil, 1000, 40, false, true)
p.Add(rows, 3, nil, 1100, 300, false)
p.Add(rows, 4, nil, 200, 10, false)
p.Add(rows, 4, nil, 100, 1, false)
p.Add(rows, 5, nil, 100, 1, false)
p.Add(rows, 5, nil, 199, 1, false)
p.Add(rows, 6, nil, 500/3, 3, true)
p.Add(rows, 6, nil, 1000/6, 6, true)
p.Add(rows, 7, nil, 2500000, 1, true)
p.Commit(rows, "search", now, home)
local q = p.Get(3)
assert(q.units == 1 and q.nextUnits == 80 and q.gap and q.ownershipUnknown and not q.limited)
assert(p.Cost(q, 10) == 9100)
local cost, units = p.Cost(q, 500)
assert(not cost and units == 381)
assert(p.Get(4).gap and not p.Get(5).gap)
assert(p.Get(6).units == 9 and p.Get(6).stackCost == 500)
cost, units = p.Cost(p.Get(6), 2)
assert(cost == 500 and units == 3)
assert(p.Get(7).limited)
FMWSettings.gapThreshold = 3
assert(not p.Get(4).gap and p.Get(3).gap)
FMWSettings.showGap, FMWSettings.showLimited = false, false
p = reload()
assert(not p.Get(3).gap and not p.Get(7).limited and p.Get(7).price == 2500000)

-- A broad result must never stand in for an exact suffix or level.
now = now + 1
rows = {}
local boots = { itemID = 10, itemLevel = 25, itemSuffix = -42 }
p.Add(rows, 10, boots, 700, 1, true)
p.Add(rows, 10, "item:10::::::-43", 300, 1, true)
p.Add(rows, 10, "item:10::::::0", 450, 1, true)
p.Commit(rows, "scan", now, home)
assert(p.Get(10).allVariants and p.Get(10).price == 300)
assert(p.Get(10, "item:10::::::-42").price == 700)
assert(p.Get(10, {itemLevel = 25}).price == 450 and not p.Get(10, {itemLevel = 26}))
assert(p.Get(3).empty and p.Get(3).lastPrice == 100)
now = now + 1
FMWData = {market = "US Normal Alliance", snapshot = now, items = { [10] = { ask = 20 } }}
assert(p.Get(10).price == 20 and p.Get(10, boots).price == 700)
rows = {}
p.Add(rows, 10, nil, 300, 1, true)
p.Commit(rows, "scan", now, home)
assert(p.Get(10, boots).price == 700)
-- A completed scan also establishes absence for items with no previous local quote.
now = now + 1
set(1, 225, "scan")
local late = {}
p.Add(late, 90, nil, 25, 2, false)
p.Add(late, 91, nil, 35, 1, false)
FMWData.items[91] = { ask = 40 }
local before = p.Count()
assert(not p.Commit(late, "search", now - 1, home))
assert(p.Count() == before and not p.Get(90))
assert(p.Get(91).empty and p.Get(91).source == "scan")
assert(p.Commit(late, "search", now, home) == 2)
assert(p.Get(90).price == 25 and p.Get(91).price == 35)
print("Pricing checks passed for freshness, persistence, market isolation, variants and supply.")
