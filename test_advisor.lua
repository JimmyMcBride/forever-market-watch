-- Exercise native loot and bag frames without loading Grind.
local frame, tooltipHook, priceChanged, quote, chord
local free, family, quest, incoming, stackSize = 0, 0, {}, 1, 20
local vendors = {[1]=10, [2]=100, [3]=30}
local function stack(id, n)
    return {itemID=id, hyperlink="item:"..id, stackCount=n, isBound=false}
end
local items = {stack(1,2), stack(3,1)}
C_Container = {
    GetContainerNumFreeSlots=function() return free, family end,
    GetContainerNumSlots=function() return #items end,
    GetContainerItemInfo=function(_,slot) return items[slot] end,
    GetContainerItemQuestInfo=function() return quest end,
}
C_Item = {
    GetItemInfo=function(link)
        local id = tonumber(link:match("item:(%d+)"))
        return "Item",link,1,nil,nil,nil,nil,stackSize,"",nil,vendors[id],7,0,0
    end,
    GetItemFamily=function() return 0 end,
}
NUM_BAG_SLOTS = 0
function GetTime() return 5 end
function time() return 10000 end
function GetNumLootItems() return 1 end
function GetLootSlotInfo() return nil,nil,incoming end
function GetLootSlotLink() return "item:2" end
function IsControlKeyDown() return chord end
IsAltKeyDown = IsControlKeyDown
function CreateFrame()
    frame = { RegisterEvent=function() end, UnregisterEvent=function() end,
        SetScript=function(self,key,fn) self[key]=fn end }
    return frame
end
function hooksecurefunc(_,key,fn) assert(key=="SetLootItem"); tooltipHook=fn end
GameTooltip={SetLootItem=function() end,Show=function() end,AddLine=function(self,line) self[#self+1]=line end}
local function button()
    local b = { IsVisible=function() return true end, IsMouseOver=function(self) return self.hover end }
    function b:CreateTexture()
        local edge = { SetPoint=function() end, SetWidth=function() end, SetHeight=function() end,
            Hide=function(self) self.shown=false end, Show=function(self) self.shown=true end,
            SetColorTexture=function(self,r,g) self.r,self.g=r,g end }
        self.edge=edge
        return edge
    end
    return b
end
local loot, first, second = button(), button(), button()
LootFrame = {ScrollBox={ForEachFrame=function(_,visit)
    visit({Item=loot, GetSlotIndex=function() return 1 end})
end}}
ContainerFrame1 = {size=2, IsShown=function() return true end,GetID=function() return 0 end}
ContainerFrame1Item1,ContainerFrame1Item2=first,second
first.GetID=function() return 1 end; second.GetID=function() return 2 end
ForeverMarketWatchAPI = {FormatCopper=function(n) return n.."c" end}
local addon = {PricingAPI={Subscribe=function(fn) priceChanged=fn end}, Pricing={
    Market=function() return "test", "Test", true end,
    Key=function(id) return id end,
    SnapshotCompatible=function() return true end,
    Get=function(id) if id==1 then return quote end end,
}}
local function event(name) frame:OnEvent(name) end
local function load()
    tooltipHook=nil
    assert(loadfile("ForeverMarketWatch/Advisor.lua"))("ForeverMarketWatch",addon)
    event("PLAYER_LOGIN")
end
local function offered()
    addon.Advisor.Build()
    return ForeverMarketWatchAPI.GetLootOffers("item:1")
end
FMWSettings={maxHours=2}
load()
assert(offered())
loot.hover=true
event("LOOT_OPENED"); frame:OnUpdate(.1)
assert(loot.edge.shown and first.edge.r==1 and second.edge.g==1)
tooltipHook(GameTooltip,1)
assert(#GameTooltip==3 and GameTooltip[3]:find("80c"))
local matches=offered()
assert(matches["item:2"].price==100 and matches["item:2"].quantity==1)
matches["item:2"].price=0
assert(ForeverMarketWatchAPI.GetLootOffers("item:1")["item:2"].price==100)
loot.hover=false; frame:OnUpdate(.1)
assert(not first.edge.shown and loot.edge.shown)
first.hover=true; chord=true; event("MODIFIER_STATE_CHANGED"); event("MODIFIER_STATE_CHANGED")
assert(not offered() and FMWSettings.lootAdvisor.protected[1])
chord=false; event("MODIFIER_STATE_CHANGED"); chord=true; event("MODIFIER_STATE_CHANGED")
assert(offered())
event("LOOT_CLOSED")
assert(not loot.edge.shown and not frame.OnUpdate and not ForeverMarketWatchAPI.GetLootOffers("item:1"))
free=1; assert(not offered()); free=0
items[1].stackCount=10; assert(not offered()); items[1].stackCount=2
items[2]=stack(2,19); assert(not offered()); items[2]=stack(2,20); assert(offered())
quest.questID=42; assert(not offered()); quest={}
items[1].isBound=true; assert(not offered()); items[1].isBound=false
items[1].isLocked=true; assert(not offered()); items[1].isLocked=false
vendors[1]=nil; assert(not offered()); vendors[1]=10
FMWSettings.lootAdvisor.minGain=1; assert(not offered()); FMWSettings.lootAdvisor.minGain=0
quote={price=100}; assert(not offered())
quote.stale=true; assert(offered())
quote.stale=false; quote.allVariants=true; assert(offered())
quote.allVariants=nil
FMWData={snapshot=time(),items={[1]={vol24=0}}}; assert(offered())
FMWData.items[1].vol24=100; assert(not offered())
FMWSettings.lootAdvisor.enabled=false; priceChanged(); assert(not offered())
ForeverGrindDB={settings={advisor=false,minGain=2,protected={[3]=true},marketWatch=false,ahCut=9}}
FMWSettings={}; load()
local saved=FMWSettings.lootAdvisor
assert(not saved.enabled and saved.minGain==2 and saved.protected[3] and not saved.marketWatch and saved.ahCut==9)
saved.minGain=3; saved.protected[3]=nil; load()
assert(FMWSettings.lootAdvisor.minGain==3 and ForeverGrindDB.settings.protected[3])
C_AddOns={GetAddOnMetadata=function() return "0.5.0" end}
load(); assert(not tooltipHook)
print("Standalone Loot Advisor, bag highlights, protection, pricing, settings migration and old Grind handoff passed.")
