-- Run from the addon checkout. The optional argument is a local generated data directory.
local now, faction = os.time(), "Alliance"
function time() return now end
date = os.date
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return faction end
function RegionalUniqueNamesEnabled() return true end
function GetRealmName() return "Test" end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function() return false end }

local addon = {}
for _, name in ipairs({ "Watchlist", "Pricing", "Companion", "PriceView" }) do
    assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", addon)
end
local c, p = addon.Companion, addon.Pricing
p.Init()
local localQuotes = {}
p.Add(localQuotes, 1, nil, 55, 2, false, false, "Herb")
p.Commit(localQuotes, "search", now, p.Market())
local prices, prefs = FMWPrices, FMWSettings
FMWTransactions, FMWWatchlist = { "saved receipt" }, "1||"

local fields, selectAddress, box = {}, nil, {}
function CreateFrame() return { SetAllPoints = function() end } end
local function text(_, _, y)
    return { SetText = function(_, value) fields[y] = value end }
end
local function button(_, label, _, _, _, click)
    if label == "Select address" then selectAddress = click end
end
function box:SetMaxLetters(n) self.max = n end
function box:SetText(value) self.value = value end
function box:SetFocus() self.focus = true end
function box:HighlightText() self.highlight = true end
local function shows(value)
    for _, label in pairs(fields) do if label:find(value, 1, true) then return true end end
end
c.Init()
local panel = c.Settings({}, text, button, function() return box end)
assert(shows("No companion data loaded") and shows("Installer pending") and shows("/reload"))
selectAddress()
assert(box.value == "https://github.com/JimmyMcBride/forever-market-watch" and #box.value <= box.max)
assert(box.focus and box.highlight)
local function load(data, history)
    FMWData, FMWPriceHistory = data, history
    c.Init()
    panel:UpdateInfo()
    assert(prices == FMWPrices and prefs == FMWSettings and FMWTransactions[1] == "saved receipt")
    assert(FMWWatchlist == "1||" and p.Get(1).price == 55 and p.Get(1).source == "search")
end

local market = "US Normal Alliance"
local history = { [2] = { hourly = { { now - 100, 200 } } } }
-- A zero timestamp is the packaged empty placeholder. Preserve custom first-run seeds.
load({ snapshot = 0, market = market, items = {}, watch_seed = { { name = "Herb" } } }, history)
assert(not c.HasSnapshot() and #FMWData.watch_seed == 1 and next(FMWPriceHistory) == nil)
for _, bad in ipairs({
    false, "bad",
    { market = market, snapshot = now, items = false },
    { market = market, snapshot = now + 1, items = { [2] = { ask = 5 } } },
    { market = market, snapshot = 0/0, items = { [2] = { ask = 5 } } },
    { market = market, snapshot = now, items = { [2] = { ask = -1 } } },
    { market = "US Normal Horde", snapshot = now, items = { [2] = { ask = 5 } } },
    { snapshot = now, items = { [2] = { ask = 5 } } },
    { formatVersion = 2, snapshot = now, market = market, items = { [2] = { ask = 5 } } },
}) do
    load(bad, history)
    assert(not c.HasSnapshot() and not p.Get(2) and next(FMWPriceHistory) == nil)
    assert(shows("No companion data loaded") and shows("Sync again"))
end

-- Legacy Python snapshots lack catalog, watch_seed, series, cut and formatVersion.
load({ market = market, snapshot = now - 60, items = { [1] = { ask = 99 }, [2] = { name = "Ore", ask = 100 } },
    watch = { 2 }, missing_watch = { "Cloth" } }, history)
assert(c.HasSnapshot() and p.Get(2).price == 100 and FMWPriceHistory[2].hourly[1][2] == 200)
assert(#addon.Watchlist.Load(FMWData).items == 2)
assert(shows("1m ago") and shows(market))
faction = "Horde"
panel:UpdateInfo()
assert(not c.HasSnapshot() and not p.Get(2) and shows("Prices require"))
faction = "Alliance"
now = now + 7200
panel:UpdateInfo()
assert(c.HasSnapshot() and p.Get(2).stale and shows("Stale snapshot"))

-- Reject bad fields independently, keep real zero volume and preserve hourly gaps.
load({ formatVersion = 1, market = market, snapshot = now - 5, auction_cut = 5,
    items = { [2] = { ask = 3, name = "|Tbad|t", series = { 2, -1, 3 }, vol24 = 0,
        routeVol24 = -1, median = math.huge, change24 = -1.3 }, [3] = false, bad = {} },
    catalog = { [4] = "Cloth", [5] = false }, watch_seed = { { id = 2, name = "Ore" }, {} },
    farms = { { name = "Farm", net = 30 }, { name = "Bad", net = "NaN" } } },
    { [2] = { hourly = { { now - 60, 3 }, { now - 1, 3 }, "bad" }, daily = false } })
assert(shows("invalid entries") and #FMWData.farms == 1 and #FMWData.watch_seed == 1)
local row = FMWData.items[2]
assert(not FMWData.items[3] and not FMWData.auction_cut and not FMWData.catalog[5])
assert(row.name == "Item 2" and row.change24 == -1.3 and row.vol24 == 0 and row.series[2] == 0)
assert(not row.median and not row.routeVol24 and #FMWPriceHistory[2].hourly == 1)
load(FMWData, { market = "Other", [2] = history[2] })
assert(next(FMWPriceHistory) == nil and p.Get(2).price == 3)
load(nil, nil)
assert(not c.HasSnapshot() and not p.Get(2))

if arg and arg[1] then
    dofile(arg[1] .. "/MarketData.lua")
    dofile(arg[1] .. "/PriceHistoryData.lua")
    local total, points = 0, 0
    for _ in pairs(FMWData.items) do total = total + 1 end
    for id, series in pairs(FMWPriceHistory) do
        if type(id) == "number" then points = points + #series.hourly + #series.daily end
    end
    local started = os.clock()
    c.Init()
    local elapsed = os.clock() - started
    local count, kept = 0, 0
    for _ in pairs(FMWData.items) do count = count + 1 end
    for _, series in pairs(FMWPriceHistory) do kept = kept + #series.hourly + #series.daily end
    assert(c.HasSnapshot() and count == total and kept == points)
    print(("Verified %d installed items and %d history points in %.3fs."):format(count, kept, elapsed))
end
print("Companion validation, legacy import, local-data preservation and setup checks passed.")
