local hide = 249428
local juice = 1645
local vendorPrices = { [hide] = 250, [juice] = 100, [200] = 0, [500] = 5000 }
local slots = { { itemID = hide, stackCount = 2 }, { itemID = hide, stackCount = 5 },
    { itemID = hide, stackCount = 1 }, { itemID = juice, stackCount = 19 }, { itemID = 500, stackCount = 2 } }
local market = { snapshot = 900, items = { [hide] = { ask = 300, median = 10450 }, [501] = { median = 0 } } }
local faction = "Alliance"
local itemCallback, sellPriceCallback
Enum = { TooltipDataType = { Item = 0 }, TooltipDataLineType = { SellPrice = 11 } }
TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn) assert(kind == Enum.TooltipDataType.Item); itemCallback = fn end,
    AddLinePreCall = function(kind, fn) assert(kind == Enum.TooltipDataLineType.SellPrice); sellPriceCallback = fn end,
}
SELL_PRICE = "Sell Price"
GameTooltip_AddHighlightLine = function(tooltip, text) tooltip:AddLine(text) end
GameTooltipMoneyFormat = {}
MoneyFormatterPresets = { CompactWithZero = {} }
local gold, silver, copperIcon = "|A:coin-gold:14:14:2:0|a", "|A:coin-silver:14:14:2:0|a", "|A:coin-copper:14:14:2:0|a"
MoneyFormatterUtil = {
    FormatMoney = function(copper, config)
        if copper == 0 then
            assert(config == MoneyFormatterPresets.CompactWithZero)
            return "0" .. copperIcon
        end
        assert(config == GameTooltipMoneyFormat)
        local parts = {}
        for _, denomination in ipairs({ { math.floor(copper / 10000), gold },
            { math.floor(copper / 100) % 100, silver }, { copper % 100, copperIcon } }) do
            if denomination[1] > 0 then parts[#parts + 1] = denomination[1] .. denomination[2] end
        end
        return table.concat(parts, " ")
    end,
}
SlashCmdList = {}
time = function() return 1000 end
UnitFactionGroup = function() return faction end
C_Container = { GetContainerItemInfo = function(bag, slot)
    assert(bag == 0)
    return slots[slot]
end }
C_Item = {
    GetItemInfo = function(id)
        if vendorPrices[id] == nil then return end
        return nil, nil, nil, nil, nil, nil, nil, 20, nil, nil, vendorPrices[id]
    end,
    GetItemLocation = function(guid) return guid == "known-stack" and slots[2] or nil end,
    DoesItemExist = function(location) return location == slots[2] end,
    GetStackCount = function(location) return location.stackCount end,
}


function GetCurrentRegion() return 1 end
function RegionalUniqueNamesEnabled() return true end
function GetRealmName() return "Test" end
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
C_GameRules = { IsGameRuleActive = function() return false end }
local addon = {}
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
for _, name in ipairs({"Pricing", "PriceView", "MarketWatch"}) do
    assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", addon)
end
addon.Pricing.Init()
assert(itemCallback and sellPriceCallback, "The tooltip callbacks were not registered")
FMWData = market

local function render(id, slot, price, options)
    options = options or {}
    local data = { id = id, guid = options.guid }
    local info = { tooltipData = data, getterName = slot and "GetBagItem" or "GetHyperlink",
        getterArgs = slot and { 0, slot } or { "item:" .. id } }
    local lines, prices = {}, {}
    local tooltip = {
        isShopping = options.shopping,
        AddLine = function(_, text) lines[#lines + 1] = text end,
        AddDoubleLine = function(_, label, value) prices[label] = value; lines[#lines + 1] = label end,
        GetProcessingTooltipInfo = function() return info end,
    }
    tooltip:AddLine("Item description")
    if price and not sellPriceCallback(tooltip, { price = price, maxPrice = options.maxPrice }) then
        tooltip:AddLine("Native Sell Price")
    end
    itemCallback(tooltip, data)
    return lines, prices
end

local lines, prices = render(hide, 1, 500)
local hideStack = "Sell Price: 2" .. silver .. " 50" .. copperIcon .. " / 5" .. silver
local largerStack = "Sell Price: 2" .. silver .. " 50" .. copperIcon .. " / 12" .. silver .. " 50" .. copperIcon
assert(lines[2] == hideStack)
assert(lines[4]:find("^Forever Market Watch") and lines[5] == "Lowest ask (each)")
assert(prices["Lowest ask (each)"] == "3" .. silver)
assert(prices["Listing median (each)"] == "1" .. gold .. " 4" .. silver .. " 50" .. copperIcon)
local _, incompletePrices = render(501)
assert(incompletePrices["Lowest ask (each)"] == "Unknown" and incompletePrices["Listing median (each)"] == "0" .. copperIcon)
assert(not prices["Vendor price (each)"] and not prices["Vendor stack (2)"])

local supplyCases = {
    { 100, 100, "55dd88", "100 / 100" },
    { 101, 100, "ffdb55", "101 / 100" },
    { 200, 100, "ffdb55", "200 / 100" },
    { 201, 100, "ffa24d", "201 / 100" },
    { 400, 100, "ffa24d", "400 / 100" },
    { 401, 100, "ff7777", "401 / 100" },
    { 200, 0, "ff7777", "200 / 0" },
    { 200, nil, "aaaaaa", "200 / --" },
    { nil, 100, "aaaaaa", "-- / 100" },
}
for _, case in ipairs(supplyCases) do
    market.items[hide].listed, market.items[hide].vol24 = case[1], case[2]
    local _, result = render(hide, 1, 500)
    assert(result["Listed / inferred 24h sales"] == "|cff" .. case[3] .. case[4] .. "|r", case[4])
end

assert(render(hide, 2, 1250)[2] == largerStack)
assert(render(hide, 3, 250)[2] == "Native Sell Price")
assert(render(hide, 4, 500)[2] == "Native Sell Price")
assert(render(hide, nil, 1250, { guid = "known-stack" })[2] == largerStack)
assert(render(hide, nil, 500)[2] == "Native Sell Price")
assert(render(hide, 1, 750)[2] == "Native Sell Price")
assert(render(hide, 1, 500, { maxPrice = 1000 })[2] == "Native Sell Price")
assert(render(hide, 1, 500, { shopping = true })[2] == "Native Sell Price")
lines = render(juice, 4, 1900)
assert(#lines == 2 and lines[2] == "Sell Price: 1" .. silver .. " / 19" .. silver)
assert(render(500, 5, 10000)[2] == "Sell Price: 50" .. silver .. " / 1" .. gold)
assert(#render(200) == 1 and #render(300) == 1)

faction = "Horde"
lines = render(hide, 1, 500)
assert(#lines == 2 and lines[2] == hideStack)
FMWData = nil
assert(render(hide, 1, 500)[2] == hideStack)
local bucket = {}
addon.Pricing.Add(bucket, hide, nil, 25, 1, false, false)
addon.Pricing.Commit(bucket, "search", time(), addon.Pricing.Market())
lines, prices = render(hide)
assert(prices["Lowest ask (each)"] == "25" .. copperIcon)
local function tooltipText() return table.concat((render(hide)), " ") end
assert(tooltipText():find("Item search") and tooltipText():find("Fresh") and tooltipText():find("Limited supply"))
FMWSettings.showSource = false
assert(not tooltipText():find("Item search") and tooltipText():find("Fresh"))
FMWSettings.showFreshness, FMWSettings.showLimited = false, false
assert(not tooltipText():find("Fresh") and not tooltipText():find("Limited supply"))
time = function() return 8201 end
lines, prices = render(hide)
assert(prices["Lowest ask (each)"] == "Last known 25" .. copperIcon)
FMWSettings.tooltips = false
assert(render(hide, 1, 500)[2] == "Native Sell Price")
print("Native Sell Price placement, unit and stack prices, and market-only tooltip section passed.")
