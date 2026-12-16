-- A consumer that has no desktop data, then gains and loses an optional snapshot.
local now, side = 1800000000, "Alliance"
function time() return now end
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return side end
function RegionalUniqueNamesEnabled() return true end
Enum = {GameRule={PvPRuleset=1,RPRuleset=2,HardcoreRuleset=3}}
C_GameRules = {IsGameRuleActive=function() return false end}
local addon = {}
for _,name in ipairs({"Watchlist","Pricing","LocalHistory","Companion","PriceView","PriceHistory","PricingAPI"}) do
    assert(loadfile("ForeverMarketWatch/"..name..".lua"))("ForeverMarketWatch", addon)
end
local P, api = addon.Pricing, addon.PricingAPI
P.Init()
addon.Companion.Init()
addon.LocalHistory.Init()
local events, errors = {}, 0
function geterrorhandler() return function() errors = errors + 1 end end
local removeBroken = api.Subscribe(function() error("consumer failure") end)
local stop = api.Subscribe(function(reason, id, market)
    local quote = api.GetPrice(id or 1)
    assert(quote.market == market)
    events[#events+1] = {reason, id, quote}
end)
addon.NotifyPrices("ready")
assert(errors == 1 and #events == 1)
removeBroken()
assert(api.version == 1 and api.GetPrice(1).status == "Unknown")
assert(not api.GetPrice(0) and not api.GetPrice(1,"item:2") and not api.GetHistory(1,nil,90))
local function commit(source, id, price)
    local bucket = {}
    if price then P.Add(bucket,id,nil,price,4,false,false) else P.Empty(bucket,id) end
    assert(P.Commit(bucket,source,now,P.Market()))
end
commit("search", 1, 100)
local q = events[2][3]
assert(events[2][1]=="search" and events[2][2]==1 and q.ask==100 and q.quantity==4)
assert(q.sales24h==nil and q.average==100 and q.averageWindow==86400 and q.averageSource=="local")
q.ask=25
api.GetHistory(1)[1].price = 25
assert(api.GetPrice(1).ask==100 and api.GetHistory(1)[1].price==100)
now = now + 3600
commit("scan", 1, 200)
assert(#events==3 and events[3][1]=="scan" and events[3][2]==nil)
assert(api.GetPrice(1).average==150 and api.GetPrice(1).averageSamples==2)
now = now+1
FMWData = {market="US Normal Alliance",snapshot=now,items={
    [1]={name="Herb",ask=80,vol24=0,series={100,80}}, [2]={name="Ore",ask=70,series={90,70}}}}
addon.Companion.Init()
q = api.GetPrice(1)
assert(q.ask==80 and not q.quantity and q.sales24h==0 and q.average==150)
assert(api.GetPrice(2).average==80 and api.GetPrice(2).averageSource=="companion")
assert(#api.GetHistory(1,nil,1,"companion")==2)
assert(not api.GetPrice(1,{itemID=1,itemSuffix=17}).sales24h)
now = now+1
commit("search",1,nil)
q = api.GetPrice(1)
assert(q.empty and not q.ask and q.lastKnown==80)
now = now+7201
assert(api.GetPrice(2).stale and api.GetPrice(2).snapshotStale and not api.GetPrice(2).ask)
side = "Horde"
addon.NotifyPrices()
assert(#events==5 and events[5][1]=="market" and not events[5][3].sales24h and #api.GetHistory(1)==0)
stop()
side = "Alliance"
FMWData = nil
addon.Companion.Init()
addon.NotifyPrices()
assert(#events==5 and errors==1 and api.GetPrice(1).empty and not api.GetPrice(1).sales24h)
print("Shared price API partial data, events, averages, detached results and market transitions passed.")
