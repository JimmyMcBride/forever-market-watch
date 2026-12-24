-- Exercise actual panel handlers and round-trip the value WoW saves.
local addon = {}
local standalone = os.getenv("FMW_TEST_STANDALONE")
if not standalone then
assert(loadfile("ForeverMarketWatch/Watchlist.lua"))("ForeverMarketWatch", addon)
for _, name in ipairs({"Pricing", "Companion", "LocalHistory", "Alerts", "Scan", "PriceView", "PricingAPI"}) do
    assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", addon)
end
assert(loadfile("ForeverMarketWatch/LivePrice.lua"))("ForeverMarketWatch", addon)
assert(loadfile("ForeverMarketWatch/PriceHistory.lua"))("ForeverMarketWatch", addon)
end
local watch = addon.Watchlist

local frames = {}
StaticPopupDialogs = {}
CANCEL = "Cancel"
local popup
function StaticPopup_Show(which, name, group, data)
    popup = { dialog = assert(StaticPopupDialogs[which]), name = name, group = group, data = data }
    function popup:Hide() popup = nil end
end
local function decide(index)
    local dialog = popup.dialog
    assert(dialog.selectCallbackByIndex and dialog.hideOnEscape and dialog.button3 == CANCEL)
    local callback = dialog["OnButton"..index]
    if not callback then return end
    callback(popup, popup.data, "clicked")
    if index ~= 3 then popup = nil end
end
local methods = {}
local mt = { __index = methods }
function CreateFrame(kind, name, parent, template)
    local frame = setmetatable({ kind = kind, template = template, name = name, parent = parent, scripts = {}, shown = true, enabled = true }, mt)
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
for _, name in ipairs({ "SetWidth", "SetHeight", "SetJustifyH", "SetTextColor", "SetWordWrap",
    "ClearAllPoints", "SetAutoFocus", "SetMaxLetters", "SetFrameStrata", "SetMovable", "EnableMouse", "RegisterForDrag",
    "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetNormalFontObject", "SetHighlightFontObject",
    "SetDisabledFontObject", "SetFontObject", "SetTextInsets", "SetOrientation", "SetThumbTexture", "EnableMouseWheel",
    "SetScrollChild", "SetFrameLevel", "SetColorTexture", "SetAllPoints", "SetThickness",
    "SetStartPoint", "SetEndPoint", "SetHitRectInsets" }) do methods[name] = function() end end
function methods:GetRegions() end
function methods:HookScript(event, handler)
    local previous = self.scripts[event]
    self.scripts[event] = function(...) if previous then previous(...) end; handler(...) end
end
function methods:SetMinMaxValues(_, maximum) self.maximum = maximum end
function methods:GetVerticalScroll() return self.offset or 0 end
function methods:SetVerticalScroll(offset)
    if self.offset == offset then return end
    self.offset = offset
    if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, offset) end
end
function methods:SetValue(value)
    value = math.max(0, math.min(value, self.maximum))
    if value == self.position then return end
    self.position = value
    self.scripts.OnValueChanged(self, value)
end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:GetSize() return self.width or 784, self.height or 467 end
function methods:SetParent(parent) self.parent = parent end
function methods:SetScale(scale) self.scale = scale end
function methods:GetFrameLevel() return 10 end
function methods:GetFrameStrata() return "MEDIUM" end
function methods:IsObjectType(kind) return self.kind == kind end
function methods:SetPoint(...) self.point = { ... } end
function methods:CreateFontString() return CreateFrame("Label", nil, self) end
function methods:SetTexture(path) self.texture = path end
function methods:SetVertexColor(r,g,b) self.rgb = {r,g,b} end
function methods:SetRotation(angle) self.angle = angle end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function methods:CreateLine() return CreateFrame("Line", nil, self) end
function methods:SetShown(shown)
    if self.shown ~= shown then
        self.shown = shown
        local script = self.scripts[shown and "OnShow" or "OnHide"]
        if script then script(self) end
    end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:IsShown() return self.shown and (not self.parent or self.parent:IsShown()) end
methods.IsVisible = methods.IsShown
function methods:SetEnabled(enabled) self.enabled = enabled end
function methods:GetScript(name) return self.scripts[name] end
function methods:SetScript(name, script) self.scripts[name] = script end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:RegisterEvent(event)
    self.events = self.events or {}
    self.events[event] = true
end
function methods:SetText(value)
    self.value = value
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.value or "" end
function methods:SetFocus() self.focus = true end
function methods:ClearFocus() self.focus = false end
function methods:HasFocus() return self.focus end
function methods:IsMouseOver() return true end
function methods:GetEffectiveScale() return 1 end
function methods:GetLeft() return 0 end

function strtrim(value) return (value:gsub("^%s+", ""):gsub("%s+$", "")) end
local clock = 100 * 86400
function time() return clock end
function GetCursorPosition() return 550, 0 end
date = os.date
local auctionOpen, auctionReady, auctionCached, auctionComplete = false, true, true, true
local auctionRows, queriedKey, queryType, pageRequests = {}, nil, nil, 0
local timers = {}
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay, callback } end }
local function runTimers(delay)
    local queued = timers
    timers = {}
    for _, timer in ipairs(queued) do
        if timer[1] == delay then timer[2]() else timers[#timers + 1] = timer end
    end
end
local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
    runTimers(0)
end
AuctionHouseFrame = { IsShown = function() return auctionOpen end }
Enum = { AuctionHouseSortOrder = { Price = 1 } }

function GetCurrentRegion() return 1 end
function RegionalUniqueNamesEnabled() return true end
function GetRealmName() return "Test" end
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
C_GameRules = { IsGameRuleActive = function() return false end }
function UnitFactionGroup() return "Alliance" end
local scans, summaries = 0, 0
C_AuctionHouse = {
    SendBrowseQuery = function(query)
        assert(query.searchString == "")
        summaries = summaries + 1
    end,
    GetBrowseResults = function()
        return {{ itemKey = {itemID=13463}, minPrice=155, totalQuantity=8, containsOwnerItem=false }}
    end,
    HasFullBrowseResults = function() return true end,
    RequestMoreBrowseResults = function() error("unexpected page") end,
    ReplicateItems = function() scans = scans + 1 end,
    GetNumReplicateItems = function() return 2 end,
    GetReplicateItemInfo = function(i)
        return "Dreamfoil", nil, i == 0 and 1 or 80, nil, nil, nil, nil, nil, nil,
            i == 0 and 100 or 80000, nil, nil, nil, "Seller", nil, 0, 13463
    end,
    MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
    GetItemKeyInfo = function(key)
        if auctionCached then return { isCommodity = key.itemID == 13463, isEquipment = key.itemID == 8170 } end
    end,
    IsThrottledMessageSystemReady = function() return auctionReady end,
    SendSearchQuery = function(key, _, separateOwned)
        assert(separateOwned)
        queriedKey, queryType = key, "search"
    end,
    SendSellSearchQuery = function(key, _, separateOwned)
        assert(separateOwned)
        queriedKey, queryType = key, "sell search"
    end,
    HasFullCommoditySearchResults = function() return auctionComplete end,
    HasFullItemSearchResults = function() return auctionComplete end,
    GetNumCommoditySearchResults = function() return #auctionRows end,
    GetNumItemSearchResults = function() return #auctionRows end,
    GetCommoditySearchResultInfo = function(_, index) return auctionRows[index] end,
    GetItemSearchResultInfo = function(_, index) return auctionRows[index] end,
    RequestMoreCommoditySearchResults = function(id)
        assert(id == queriedKey.itemID)
        pageRequests = pageRequests + 1
        return false
    end,
    RequestMoreItemSearchResults = function(key)
        assert(key == queriedKey)
        pageRequests = pageRequests + 1
        return false
    end,
}
local shiftDown, bagClick = false, nil
function IsShiftKeyDown() return shiftDown end
function HandleModifiedItemClick() end
StackSplitFrame = {
    OpenStackSplitFrame = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end,
}
function hooksecurefunc(target, method, callback)
    if target == "HandleModifiedItemClick" then bagClick = method; return end
    if method == "InsertLink" then LinkHook = callback; return end
    local original = target[method]
    target[method] = function(self, ...) original(self, ...); callback(self, ...) end
end
ChatFrameUtil = { InsertLink = function() end }
UISpecialFrames, SlashCmdList, tinsert = {}, {}, table.insert
FMWData = {
    market = "US Normal Alliance", snapshot = time(),
    items = { [8170] = { name = "Rugged Leather", ask = 130, listed = 11 },
        [13463] = { name = "Dreamfoil", ask = 300, listed = 20, vol24 = 5, change24 = -10, series = { 280, 0, 290, 300 } } },
    catalog = { [1234] = "Rare Recipe" },
    watch_seed = { { id = 8170, name = "Rugged Leather" }, { name = "An unresolved old watch" } },
}
FMWData.items[601] = { name = "Sort Test amber", ask = 100, change24 = -50, listed = 10, vol24 = 20 }
FMWData.items[602] = { name = "Sort Test Bravo", ask = 200, change24 = 10, listed = 900, vol24 = 100 }
FMWData.items[603] = { name = "Sort Test copper", ask = 200, change24 = 0, listed = 1, vol24 = 0 }
FMWData.items[604] = { name = "Sort Test Delta", ask = 50, listed = 10 }
FMWData.catalog[605] = "Sort Test Echo"
for n = 1, 35 do
    FMWData.items[700 + n] = { name = string.format("Page Test %02d", n), ask = 1000 - n }
end
FMWPriceHistory = { [13463] = {
    hourly = { { time() - 3 * 86400, 500 } },
    daily = { { time() - 70 * 86400, 900 }, { time() - 86400, 290 } },
} }
GameTooltipMoneyFormat = {}
MoneyFormatterPresets = { CompactWithZero = GameTooltipMoneyFormat }
MoneyFormatterUtil = { FormatMoney = function(value, config)
    assert(config == GameTooltipMoneyFormat)
    return value .. " copper"
end }
local legend
GameTooltip = {
    SetOwner = function() legend = {} end,
    SetText = function(_, value) legend[1] = value end,
    AddLine = function(_, value) legend[#legend + 1] = value end,
    Show = function() end,
    Hide = function() legend = nil end,
}
local choices
MenuUtil = { CreateContextMenu = function(_, populate)
    choices = {}
    populate(nil, {
        SetScrollMode = function() end,
        CreateTitle = function() end,
        CreateButton = function(_, name, handler)
            local choice = { handler = handler, enabled = true, SetEnabled = methods.SetEnabled }
            choices[name] = choice
            return choice
        end,
    })
end }
if standalone then
    FMWData, FMWPriceHistory = nil, nil
    for name in io.lines("ForeverMarketWatch/ForeverMarketWatch.toc") do
        if name:match("%.lua$") then assert(loadfile("ForeverMarketWatch/" .. name))("ForeverMarketWatch", addon) end
    end
    watch = addon.Watchlist
else
    assert(loadfile("ForeverMarketWatch/MarketWatch.lua"))("ForeverMarketWatch", addon)
assert(loadfile("ForeverMarketWatch/Advisor.lua"))("ForeverMarketWatch", addon)
end
fire("ADDON_LOADED", "ForeverMarketWatch")

local function visible(kind, label)
    for _, frame in ipairs(frames) do
        if frame.kind == kind and frame:IsShown() and (not label or frame:GetText() == label) then return frame end
    end
end

local function click(label)
    local frame = assert(visible("Button", label), "Missing button " .. label)
    assert(frame.enabled, "Disabled button " .. label)
    frame.scripts.OnClick(frame)
end

local function createGroup(name)
    click("New group")
    for _, frame in ipairs(frames) do
        if frame.kind == "EditBox" and frame:HasFocus() and frame:IsShown() then frame:SetText(name) end
    end
    click("Create")
    assert(visible("Label", "0 watched · Page 1 of 1"), "New group should start empty")
end

local function saved() return assert(watch.Decode(FMWWatchlist)) end
if standalone then
    fire("PLAYER_LOGIN")
    local oldPrint, report = print
    print = function(message) report = message end
    C_AddOns = { GetAddOnMetadata = function() return "0.6.1" end }
    GetBuildInfo = function() return "build", "private", "date", 16001 end
    FMWSettings.secret = "private"
    SlashCmdList.FOREVERMARKETWATCH("diagnostics")
    assert(report == "FMW 0.6.1 interface=16001 market=verified snapshot=none scan=idle auto=off browse=on history=on tips=on Auctionator=absent", report)
    C_AddOns.GetAddOnMetadata = function() return "0.6.1-private" end
    SlashCmdList.FOREVERMARKETWATCH("diagnostics")
    assert(not report:find("private", 1, true))
    print, C_AddOns, GetBuildInfo, FMWSettings.secret = oldPrint, nil, nil, nil
    SlashCmdList.FOREVERMARKETWATCH("")
    assert(not visible("Label", "Listed / sold") and not visible("Label", "24h change"))
    assert(not visible("Button", "Reload UI"))
    click("Forever Companion (optional)")
    click("Reload UI")
    assert(popup.dialog.button2 == CANCEL)
    popup = nil
    assert(visible("Label", "No companion data loaded"))
    click("Watchlist")
    click("X")
    assert(not visible("Button", "Forever Companion (optional)"))
    createGroup("Supplies")
    SlashCmdList.FOREVERMARKETWATCH("add |Hitem:13463::::::::|h[Dreamfoil]|h")
    assert(saved().groups[1].members[13463] and visible("Label", "Unknown"))
    click("Price settings")
    click("Alerts")
    assert(visible("Button", "Dreamfoil") and visible("Button", "Save alert"))
    click("Companion")
    assert(visible("Label", "No companion data loaded"))
    click("History")
    assert(visible("Button", "Clear Local Price History"))
    click("Watchlist")
    auctionOpen = true
    fire("AUCTION_HOUSE_SHOW")
    auctionRows = {{quantity=4, unitPrice=225}}
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(13463), {}, true)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 13463)
    assert(visible("Label", "225 copper"))
    local api = ForeverMarketWatchAPI.Pricing
    assert(api.GetPrice(13463).ask == 225 and #api.GetHistory(13463,nil,30)==1)
    local price = visible("Label","225 copper").parent
    price.scripts.OnClick(price)
    assert(visible("Button", "Local") and not visible("Button", "90D"))
    click("30D")
    addon.History.Hide()
    click("Price settings")
    click("History")
    click("Clear Local Price History")
    click("Cancel")
    assert(#api.GetHistory(13463)==1)
    click("Clear Local Price History")
    click("Confirm clear")
    assert(#api.GetHistory(13463)==0 and api.GetPrice(13463).ask==225 and saved().groups[1].members[13463])
    print("Clean TOC, first use, local-only browsing, history, alerts and optional setup passed.")
    return
end
SlashCmdList.FOREVERMARKETWATCH("")
assert(visible("Label", "Rugged Leather") and visible("Label", "An unresolved old watch"))
assert(visible("Label", "|cffaaaaaa11 / --|r") and not visible("Label", "|cffaaaaaa--|r"))
local supplyHeading = assert(visible("Label", "Listed / sold")).parent
supplyHeading.scripts.OnEnter(supplyHeading)
assert(legend[1] == "Listed / estimated sales" and #legend == 8)
assert(legend[4] == "|cff55dd88Up to 1 day of supply|r")
supplyHeading.scripts.OnLeave(supplyHeading)
assert(not legend)
createGroup("Raid Potion Mats")
local search = assert(visible("EditBox"))
assert(FMWPanel.template == "BasicFrameTemplateWithInset" and search.template == "InputBoxTemplate")
assert(visible("Button", "Watchlist").template == "UIPanelButtonTemplate")
assert(visible("ScrollFrame").template == "UIPanelScrollFrameTemplate")
-- Companion may only have a placeholder for an item known by the local AH.
FMWData.items[279537] = {name = "Item 279537", ask = 12400}
local innards = {}
addon.Pricing.Add(innards, 279537, nil, 1400, 1, false, false, "Rotheap Innards")
addon.Pricing.Commit(innards, "search", clock, addon.Pricing.Market())
for _, term in ipairs({"rothea", "Rotheap Innard", "279537"}) do
    search:SetText(term)
    assert(visible("Label", "Rotheap Innards |cff9da7b3#279537|r"), term)
    assert(visible("Label", "1 matches · Page 1 of 1"))
end
assert(FMWData.items[279537].name == "Item 279537")
local bag = {
    IsBagAndSlot = function() return true end,
    IsEqualToBagAndSlot = function(_, id, slot) return id == 0 and slot == 3 end,
}
local bagButton = { GetBagID = function() return 0 end, GetID = function() return 3 end }
local dreamfoil = "|cff1eff00|Hitem:13463::::::::|h[Dreamfoil]|h|r"
search:SetText("old query")
bagClick(dreamfoil, bag)
assert(search:GetText() == "old query")
shiftDown = true
bagClick(dreamfoil, nil)
bagClick(dreamfoil, { IsBagAndSlot = function() return false end })
bagClick(nil, bag)
assert(search:GetText() == "old query")
bagClick(dreamfoil, bag)
assert(search:GetText() == "Dreamfoil" and not search:HasFocus())
StackSplitFrame:OpenStackSplitFrame(20, bagButton)
assert(not StackSplitFrame.shown, "bag search should dismiss stack splitting")
bagClick(dreamfoil, bag)
StackSplitFrame:OpenStackSplitFrame(20, { GetBagID = function() return 1 end, GetID = bagButton.GetID })
assert(StackSplitFrame.shown, "another bag slot should still split")
bagClick(dreamfoil, bag)
runTimers(0)
StackSplitFrame:OpenStackSplitFrame(20, bagButton)
assert(StackSplitFrame.shown, "later splits should still work")
assert(visible("Label", "Dreamfoil |cff9da7b3#13463|r"))
shiftDown = false
search:SetText("dReaM")
assert(visible("Label", "Dreamfoil |cff9da7b3#13463|r"))
assert(visible("Label", "|cffff7777-10.0%|r"))
assert(visible("Label", "|cffffa24d20 / 5|r"))
click("Add")
createGroup("Herbs")
search:SetText("Dreamfoil")
click("Add")
search:SetText("")
local list = saved()
assert(#list.items == 3 and list.groups[1].members[13463] and list.groups[2].members[13463])
assert(watch.Encode(list) == FMWWatchlist)
local twoGroups = FMWWatchlist

click("Raid Potion Mats")
click("Remove")
assert(popup.name == "Dreamfoil" and popup.group == "Raid Potion Mats")
assert(popup.dialog.button1 == "Group Only" and popup.dialog.button2 == "Stop Watching")
decide(3)
assert(not popup, "Cancel should close the removal dialog")
assert(FMWWatchlist == twoGroups)
click("Remove")
decide(1)
assert(not saved().groups[1].members[13463] and saved().groups[2].members[13463])
click("Herbs")
click("Remove")
decide(1)
assert(watch.Find(saved(), 13463))
for _, name in ipairs({"Raid Potion Mats", "Herbs"}) do
    click(name)
    search:SetText("Dreamfoil")
    click("Add")
    search:SetText("")
end
click("Remove")
decide(2)
assert(not watch.Find(saved(), 13463))
assert(not saved().groups[1].members[13463] and not saved().groups[2].members[13463])
search:SetText("Dreamfoil")
click("Add")
click("All Watched")
search:SetText("Dreamfoil")
click("Stop Watching")
assert(not watch.Find(saved(), 13463))

search:SetText("rare recipe")
assert(visible("Label", "Rare Recipe |cff9da7b3#1234|r"))
assert(visible("Label", "Unknown"))
search:SetFocus()
LinkHook("|Hitem:9999::::::::|h[Unknown Recipe]|h")
assert(visible("Label", "Unknown Recipe |cff9da7b3#9999|r"))
search.scripts.OnEnterPressed(search)
assert(watch.Find(saved(), 9999))
assert(visible("Label", "Unknown Recipe"))
SlashCmdList.FOREVERMARKETWATCH("add |Hitem:9998::::::::|h[Another Recipe]|h")
assert(watch.Find(saved(), 9998))

local function choose(name)
    local button = assert(choices[name])
    assert(button.enabled)
    button.handler()
end

local function openHistory(result)
    local label = assert(visible("Label", result))
    label.parent.scripts.OnClick(label.parent)
end

search:SetText("Rugged Leather")
click("Add to group")
choose("Herbs")
assert(saved().groups[2].members[8170])
assert(not visible("Button", "Add to group"))

search:SetText("Dreamfoil")
openHistory("Dreamfoil |cff9da7b3#13463|r")
assert(visible("Button", "24H") and visible("Line"))
local data, _, _, interval = addon.History.Series(13463, 1, FMWData, FMWPriceHistory, time())
assert(#data == 3 and interval == 3600, "Missing hours must be gaps")
data = addon.History.Series(13463, 2, FMWData, FMWPriceHistory, time())
assert(#data == 4 and data[1][2] == 500)
data = addon.History.Series(13463, 3, FMWData, FMWPriceHistory, time())
assert(#data == 2)
click("90D")
data = addon.History.Series(13463, 4, FMWData, FMWPriceHistory, time())
assert(#data == 3 and data[1][2] == 900 and data[#data][2] == 300)
for _, frame in ipairs(frames) do
    if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 0.1) end
end
assert(visible("Label", os.date("!%b %d, %Y", time()) .. "   ·   300 copper"))
local liveButton = assert(visible("Button", "Check Live Price"))
assert(not liveButton.enabled and visible("Label", "Open the Auction House to check a live price."))
auctionOpen, auctionReady, auctionCached = true, false, false
fire("AUCTION_HOUSE_SHOW")
click("Check Live Price")
assert(not queriedKey and not liveButton.enabled and visible("Label", "Waiting for the Auction House…"))
auctionReady = true
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(not queriedKey)
auctionCached = true
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 8170)
assert(not queriedKey)
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 13463)
assert(queriedKey.itemID == 13463 and queryType == "search")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 8170)
assert(not liveButton.enabled)
auctionReady, auctionComplete = false, false
auctionRows = { { quantity = 4, unitPrice = 255 } }
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 13463)
assert(pageRequests == 0 and not liveButton.enabled)
auctionReady = true
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(pageRequests == 1 and not liveButton.enabled)
auctionComplete = true
auctionRows = {
    { quantity = 4, unitPrice = 255 }, { quantity = 5, unitPrice = 255 },
    { quantity = 2, unitPrice = 200, containsOwnerItem = true }, { quantity = 10, unitPrice = 270 },
}
fire("COMMODITY_SEARCH_RESULTS_ADDED", 13463)
local checked = "Checked " .. date("%b %d, %H:%M:%S", time())
assert(liveButton.enabled and visible("Label", checked))
assert(addon.Pricing.Get(13463).units == 9 and addon.Pricing.Get(13463).price == 255)
assert(FMWData.items[13463].ask == 300, "A live quote must leave the hourly snapshot intact")
click("Watch")
assert(visible("Button", "Watching") and not visible("Button", "Watching").enabled)
assert(watch.Find(saved(), 13463))
addon.History.Hide()

search:SetText("Rare Recipe")
openHistory("Rare Recipe |cff9da7b3#1234|r")
assert(visible("Label", "No quotes in this range"))
click("Add to group")
choose("Raid Potion Mats")
assert(saved().groups[1].members[1234] and watch.Find(saved(), 1234))
assert(visible("Button", "Watching"))
assert(not visible("Label", checked))
click("Check Live Price")
auctionRows = { { quantity = 1, bidAmount = 200 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", queriedKey)
assert(liveButton.enabled and visible("Label", checked))
addon.History.Hide()

search:SetText("Rugged Leather")
openHistory("Rugged Leather |cff9da7b3#8170|r")
click("Check Live Price")
assert(queryType == "sell search")
auctionRows = {
    { quantity = 3, buyoutAmount = 900 }, { quantity = 2, buyoutAmount = 600 },
    { quantity = 1, buyoutAmount = 100, containsAccountItem = true }, { quantity = 1, bidAmount = 10 },
}
local differentVariant = C_AuctionHouse.MakeItemKey(8170)
differentVariant.itemSuffix = 42
fire("ITEM_SEARCH_RESULTS_UPDATED", differentVariant)
assert(not liveButton.enabled)
auctionComplete = false
fire("ITEM_SEARCH_RESULTS_UPDATED", queriedKey)
assert(pageRequests == 2 and not liveButton.enabled)
auctionComplete = true
fire("ITEM_SEARCH_RESULTS_ADDED", queriedKey)
assert(visible("Label", checked))
click("Check Live Price")
runTimers(15)
assert(liveButton.enabled and visible("Label", "No matching auction results received. Try again."))
click("Check Live Price")
auctionOpen = false
fire("AUCTION_HOUSE_CLOSED")
fire("ITEM_SEARCH_RESULTS_UPDATED", queriedKey)
assert(not liveButton.enabled and visible("Label", "Open the Auction House to check a live price."))
addon.History.Hide()

-- Existing entries persist even if unpriced at migration and when a quote arrives later.
FMWData.items[777] = { name = "An unresolved old watch", ask = 200 }
local loaded = watch.Load(FMWData, FMWWatchlist)
assert(watch.Find(loaded, 777) and not watch.Find(loaded, "an unresolved old watch"))
assert(#watch.Load(FMWData, "1||").items == 0)
assert(not watch.Decode("1|4402,6869|72616964,2"))

local function sortBy(label)
    for _, frame in ipairs(frames) do
        if frame.kind == "Label" and frame:IsShown() and frame:GetText():find(label, 1, true) == 1 then
            frame.parent.scripts.OnClick(frame.parent)
            return
        end
    end
    error("Missing sort header " .. label)
end

local function rowNames()
    local names = {}
    for _, frame in ipairs(frames) do
        local owner = frame.parent
        if frame.kind == "Label" and frame:IsShown() and owner.kind == "Button" and owner.point[2] == 4 then
            names[#names + 1] = (frame:GetText():gsub(" |cff9da7b3#%d+|r$", ""))
        end
    end
    return names
end

local function assertSort(...)
    local expected = "Sort Test " .. table.concat({ ... }, ", Sort Test ")
    local actual = table.concat(rowNames(), ", ")
    assert(actual == expected, "Expected " .. expected .. ", got " .. actual)
end

local function checkArrow(title, angle)
    local label = assert(visible("Label", title))
    local count = 0
    for _, f in ipairs(frames) do
        if f.texture == "Interface\\Buttons\\Arrow-Down-Up" and f:IsShown() then
            assert(f.parent == label.parent and f.angle == angle)
            count = count + 1
        end
    end
    assert(count == 1, "Only the active header should show an arrow")
end

local function checkDots()
    for _, f in ipairs(frames) do
        if f.texture == "Interface\\Common\\CommonMaskCircle" and f:IsShown() then
            assert(f.width == 8 and f.height == 8 and f.rgb[2] > f.rgb[1])
            local view = addon.PriceView
            view.Indicator(f, {status="Aging"})
            assert(f.rgb[1] == 1 and f.rgb[2] == 140/255 and f.rgb[3] == 26/255)
            view.Indicator(f, {status="Stale"})
            assert(f.rgb[1] == 1 and f.rgb[2] == 119/255)
            view.Indicator(f, nil)
            assert(not f:IsShown())
            FMWSettings.showFreshness = false
            view.Indicator(f, {status="Fresh"})
            assert(not f:IsShown())
            FMWSettings.showFreshness = true
            return
        end
    end
    error("Missing price dot")
end

local reloads, inCombat = 0, false
C_UI = { Reload = function() reloads = reloads + 1 end }
InCombatLockdown = function() return inCombat end
click("Reload UI")
assert(popup.dialog.button1 == "Reload UI" and reloads == 0)
inCombat = true
popup.dialog.OnAccept()
assert(reloads == 0)
inCombat = false
click("Reload UI")
popup.dialog.OnAccept()
assert(reloads == 1)
popup = nil
local beforeSort = FMWWatchlist
checkArrow("Item / price history", math.pi)
checkDots()
search:SetText("Sort Test")
assertSort("amber", "Bravo", "copper", "Delta", "Echo")
sortBy("Item / price history")
checkArrow("Item / price history", 0)
assertSort("Echo", "Delta", "copper", "Bravo", "amber")
sortBy("Lowest ask")
assertSort("Delta", "amber", "Bravo", "copper", "Echo")
sortBy("Lowest ask")
assertSort("Bravo", "copper", "amber", "Delta", "Echo")
sortBy("24h change")
assertSort("Bravo", "copper", "amber", "Delta", "Echo")
sortBy("24h change")
assertSort("amber", "copper", "Bravo", "Delta", "Echo")
sortBy("Listed / sold")
assertSort("amber", "Bravo", "copper", "Delta", "Echo")
sortBy("Listed / sold")
assertSort("copper", "Bravo", "amber", "Delta", "Echo")
assert(FMWWatchlist == beforeSort, "Sorting must preserve watch data")

search:SetText("Page Test")
sortBy("Lowest ask")
assert(#rowNames() == 30 and rowNames()[1] == "Page Test 35" and rowNames()[30] == "Page Test 06")
click("Next")
assert(#rowNames() == 5 and rowNames()[1] == "Page Test 05")
sortBy("Lowest ask")
assert(visible("Label", "35 matches · Page 1 of 2") and rowNames()[1] == "Page Test 01")

createGroup("Sort group")
SlashCmdList.FOREVERMARKETWATCH("add |Hitem:601::::::::|h[Sort Test amber]|h")
SlashCmdList.FOREVERMARKETWATCH("add |Hitem:603::::::::|h[Sort Test copper]|h")
SlashCmdList.FOREVERMARKETWATCH("add |Hitem:602::::::::|h[Sort Test Bravo]|h")
assertSort("Bravo", "copper", "amber")
sortBy("Listed / sold")
assertSort("amber", "Bravo", "copper")
sortBy("Listed / sold")
assertSort("copper", "Bravo", "amber")
local stored = saved().items
assert(stored[#stored - 2].id == 601 and stored[#stored - 1].id == 603 and stored[#stored].id == 602)

frames = {}
for _, name in ipairs({"Pricing", "Companion", "LocalHistory", "Alerts", "Scan", "PriceView", "PricingAPI"}) do
    assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", addon)
end
assert(loadfile("ForeverMarketWatch/LivePrice.lua"))("ForeverMarketWatch", addon)
assert(loadfile("ForeverMarketWatch/PriceHistory.lua"))("ForeverMarketWatch", addon)
assert(loadfile("ForeverMarketWatch/MarketWatch.lua"))("ForeverMarketWatch", addon)
assert(loadfile("ForeverMarketWatch/Advisor.lua"))("ForeverMarketWatch", addon)
fire("ADDON_LOADED", "ForeverMarketWatch")
fire("PLAYER_LOGIN")
assert(loadfile("ForeverMarketWatch/Transactions.lua"))("ForeverMarketWatch", addon)
assert(loadfile("ForeverMarketWatch/TransactionsView.lua"))("ForeverMarketWatch", addon)
if os.getenv("FMW_TEST_EUI") then
    EllesmereUI = {}
    assert(not addon.PriceView.Ellesmere())
    EllesmereUI.RegisterPlugin = function() end
end
SlashCmdList.FOREVERMARKETWATCH("")
checkArrow("Listed / sold", 0)
click("Sort group")
assertSort("copper", "Bravo", "amber")

if EllesmereUI then
    assert(FMWPanel.template == "BackdropTemplate" and visible("EditBox").template == "BackdropTemplate")
    assert(visible("Button", "Watchlist").template == "BackdropTemplate")
    local scroll = assert(visible("ScrollFrame"))
    scroll.scripts.OnScrollRangeChanged(scroll, 0, 100)
    local bar = assert(visible("Slider"))
    scroll.scripts.OnMouseWheel(scroll, -1)
    assert(scroll.offset == 26)
    bar:SetValue(100)
    assert(scroll.offset == 100)
    scroll:SetVerticalScroll(0)
    assert(bar.position == 0)
    scroll.scripts.OnScrollRangeChanged(scroll, 0, 0)
    assert(not bar:IsShown())
end

-- The same panel and settings follow the player into and out of the Auction House.
local ah = CreateFrame("Frame", "AuctionHouseFrame")
ah.Tabs = { CreateFrame("Button", nil, ah), CreateFrame("Button", nil, ah) }
function ah:SetTitle(value) self.title = value end
function ah:SetDisplayMode(mode)
    self.displayMode = mode
    for _, key in ipairs(mode) do if self[key] then self[key]:Show() end end
end
function PanelTemplates_TabResize() end
function PanelTemplates_SelectTab(tab) tab.active = true end
function PanelTemplates_DeselectTab(tab) tab.active = false end

local libPath = os.getenv("FMW_TEST_AH_LIB")
if libPath then
    local lib = {}
    LibStub = setmetatable({ NewLibrary = function() return lib end }, { __call = function() return lib end })
    assert(loadfile(libPath))()
end
assert(loadfile("ForeverMarketWatch/AuctionTab.lua"))("ForeverMarketWatch", addon)
fire("AUCTION_HOUSE_SHOW")
local marketTab = assert(visible("Button", "Market Watch"))
assert(not marketTab.active and FMWPanel:IsShown())
click("Market Watch")
assert(marketTab.active and not FMWPanel:IsShown() and ah.title == "Market Watch")
assert(#ah.Tabs == 2 and visible("Button", "Sort group"))

click("Farming")
assert(visible("Label", "Add measured yields/hour to farms.json and run the companion."))
click("Tooltips on")
assert(FMWSettings.tooltips == false and visible("Button", "Tooltips off"))
click("Tooltips off")
assert(FMWSettings.tooltips == true)
assert(ForeverMarketWatchAPI.RegisterPage("fixture", "Fixture extension", function(parent)
    local label = parent:CreateFontString()
    label:SetText("Embedded extension")
end))
assert(ForeverMarketWatchAPI.OpenPage("fixture"))
local extension = assert(visible("Label", "Embedded extension"))
shiftDown = true
local previousQuery = search:GetText()
bagClick(dreamfoil, bag)
assert(search:GetText() == previousQuery)
StackSplitFrame:OpenStackSplitFrame(20, bagButton)
assert(StackSplitFrame.shown, "hidden search should allow stack splitting")
assert(extension.parent.parent.scale < 1 and extension.parent.parent.parent.parent == ah)

SlashCmdList.FOREVERMARKETWATCH("")
search = assert(visible("EditBox"))
search:SetText("old query")
bagClick(dreamfoil, bag)
shiftDown = false
assert(search:GetText() == "Dreamfoil")
openHistory("Dreamfoil |cff9da7b3#13463|r")
assert(FMWPriceHistoryPanel.parent.parent.parent == ah)
if EllesmereUI then
    assert(FMWPriceHistoryPanel.template == "BackdropTemplate")
    assert(FMWPriceHistoryPanel.parent.parent.template == "BackdropTemplate")
end
click("Check Live Price")
auctionRows = { { quantity = 3, unitPrice = 300 } }
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 13463)
assert(visible("Label", checked))
click("Check Live Price")
ah:SetDisplayMode({ "Buy" })
assert(not marketTab.active and not visible("Button", "Watchlist") and not FMWPriceHistoryPanel:IsShown())
assert(addon.LivePrice.CanCheck(), "Leaving the tab must cancel the outstanding quote")

click("Market Watch")
assert(marketTab.active and visible("Label", "Dreamfoil |cff9da7b3#13463|r"))
fire("AUCTION_HOUSE_CLOSED")
ah:Hide()
SlashCmdList.FOREVERMARKETWATCH("farm")
assert(FMWPanel:IsShown() and visible("Label", "Add measured yields/hour to farms.json and run the companion."))
ah:Show()
fire("AUCTION_HOUSE_SHOW")
assert(visible("Button", "Market Watch") == marketTab, "Reopening should not add a second tab")

local serverTime, player, character = time(), "Player-1", "Banker"
local inbox, allMail = {}, nil
function GetServerTime() return serverTime end
function UnitGUID(unit) if unit == "npc" then return nil end; assert(unit == "player"); return player end
function UnitFullName() return character, "Forever" end
function GetInboxNumItems() return #inbox, allMail or #inbox end
function GetInboxInvoiceInfo(index)
    local mail = assert(inbox[index])
    if mail.unread then return end
    return mail.kind, mail.name, nil, mail.price, nil, mail.deposit, mail.cut, nil, nil, nil, mail.quantity
end
function GetInboxHeaderInfo(index)
    local mail = assert(inbox[index])
    local days = mail.cachedDays or (mail.expires - serverTime) / 86400
    return nil, nil, "Auction House", mail.subject or mail.name, mail.money or 0, mail.cod or 0,
        days, nil, nil, mail.returned, nil, nil, nil, mail.attachmentCount, mail.link
end

local expiry = serverTime + 20 * 86400
local bought = { kind = "buyer", name = "Dreamfoil", quantity = 20, price = 6000, expires = expiry,
    link = "|Hitem:13463::::::::|h[Dreamfoil]|h" }
local sold = { kind = "seller", name = "Rugged Leather", quantity = 5, price = 5000, money = 4850,
    deposit = 100, cut = 250, expires = expiry + 1 }
local pending = { kind = "seller_temp_invoice", name = "Rugged Leather", price = 5000, expires = expiry }
local expired = { name = "Returned auction", expires = expiry }
local bad = { kind = "seller", name = "Wrong total", price = 5000, money = 123, deposit = 100,
    cut = 250, expires = expiry }
inbox = { bought, bought, sold, pending, expired, bad }

click("Market Watch")
click("Transactions")
assert(visible("Label", "Open your mailbox to import auction purchases and sales."))
fire("MAIL_SHOW")
fire("MAIL_INBOX_UPDATE")
local ledger = FMWTransactions.characters[player]
assert(#ledger.entries == 3, "Existing inbox import must preserve identical receipts and skip unfinished sales")
assert(ledger.entries[1].itemID == 13463 and ledger.entries[1].gross == 6000 and ledger.entries[1].quantity == 20)
assert(ledger.entries[3].fee == 250 and ledger.entries[3].deposit == 100 and ledger.entries[3].payout == 4850)
assert(visible("Label", "3 transactions · Page 1 of 1"))
assert(visible("Label", "Spent  1g 20s 00c     ·     Received  0g 48s 50c"))
local saleRow = assert(visible("Label", "Rugged Leather")).parent
saleRow.scripts.OnEnter(saleRow)
assert(legend[3] == "Auction cut  0g 02s 50c" and legend[4] == "Returned deposit  0g 01s 00c")
saleRow.scripts.OnLeave(saleRow)

fire("MAIL_CLOSED")
serverTime = serverTime + 70
bought.cachedDays = 20  -- With a cached inbox, expiration countdowns need not advance between reads.
inbox = { sold, bought, bought, pending, expired, bad }
fire("MAIL_SHOW")
fire("MAIL_INBOX_UPDATE")
assert(#ledger.entries == 3, "Reopening and reordering cached mail must not duplicate transactions")
bought.cachedDays = nil
sold.unread = true
fire("MAIL_INBOX_UPDATE")
sold.unread = false
runTimers(1)
assert(#ledger.entries == 3, "Temporarily unavailable invoice fields must not duplicate a known payout")
sold.money = 0
fire("MAIL_INBOX_UPDATE")
assert(#ledger.entries == 3 and ledger.entries[3].payout == 4850, "Collecting payout must preserve the recorded sale")

inbox, allMail = { sold }, 6
fire("MAIL_INBOX_UPDATE")
inbox, allMail = { sold, bought, bought }, nil
fire("MAIL_INBOX_UPDATE")
assert(#ledger.entries == 3, "Partial inbox results must retain markers for hidden pages")

inbox = { sold, bought }
fire("MAIL_INBOX_UPDATE")
inbox = { sold, bought, bought }
fire("MAIL_INBOX_UPDATE")
assert(#ledger.entries == 4, "A new identical trade after collection must count")

fire("MAIL_CLOSED")
player, character = "Player-2", "Crafter"
inbox = { bought }
fire("MAIL_SHOW")
assert(#FMWTransactions.characters[player].entries == 1)
assert(visible("Label", "5 transactions · Page 1 of 1"))
click("All characters")
choose("Crafter-Forever")
assert(visible("Label", "1 transactions · Page 1 of 1"))
click("Crafter-Forever")
choose("All characters")
click("Sales")
assert(visible("Label", "1 transactions · Page 1 of 1") and not visible("Label", "Dreamfoil"))
click("Purchases")
assert(visible("Label", "4 transactions · Page 1 of 1") and not visible("Label", "Rugged Leather"))
assert(visible("EditBox")):SetText("13463")
assert(visible("Label", "4 transactions · Page 1 of 1"))
assert(visible("EditBox")):SetText("unmatched item")
assert(visible("Label", "No transactions match these filters."))

fire("MAIL_CLOSED")
for index, frame in ipairs(frames) do
    if frame.events and frame.events.MAIL_SHOW then table.remove(frames, index); break end
end
assert(loadfile("ForeverMarketWatch/Transactions.lua"))("ForeverMarketWatch", addon)
fire("MAIL_SHOW")
assert(#FMWTransactions.characters[player].entries == 1, "A reloaded capture module must use saved mail markers")

-- Exercise the real settings, scan, depth estimate and passive update UI together.
assert(scans == 0 and not FMWSettings.autoScan and FMWSettings.passive)
click("Price settings")
click("Loot Advisor")
click("Loot Advisor  |cff55dd88On|r")
assert(not FMWSettings.lootAdvisor.enabled)
click("Loot Advisor  Off")
click("Use AH estimates  |cff55dd88On|r")
assert(not FMWSettings.lootAdvisor.marketWatch)
local threshold = assert(visible("EditBox", "0"))
threshold:SetText("4.5")
click("Apply values")
assert(FMWSettings.lootAdvisor.minGain == 4.5)
click("Prices")
click("Scan when opening the Auction House  Off")
assert(FMWSettings.autoScan)
click("Scan when opening the Auction House  |cff55dd88On|r")
click("Update prices while browsing  |cff55dd88On|r")
assert(not FMWSettings.autoScan and not FMWSettings.passive)
local gap = assert(visible("EditBox", "2"))
local fresh = assert(visible("EditBox", "30"))
fresh:SetText("999")
click("Apply values")
assert(FMWSettings.freshMinutes == 30)
fresh:SetText("20")
click("Apply values")
assert(FMWSettings.freshMinutes == 20)
-- A listing response before /reload can leave a cooldown without a saved scan.
clock = clock + 2
FMWSettings.lastReplicate = clock - 661
click("Watchlist")
click("Scan AH")
assert(scans == 0 and summaries == 1 and not visible("Button", "Scan AH").enabled)
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(addon.Pricing.Get(13463).price == 155 and visible("Button", "Scan AH").enabled)
assert(FMWSettings.lastReplicate == clock - 661)
clock = clock + 240
FMWData = nil
click("Scan AH")
assert(scans == 1 and not visible("Button", "Scan AH").enabled)
assert(not visible("Button", "Reload UI").enabled)
fire("REPLICATE_ITEM_LIST_UPDATE")
assert(not addon.Scan.Busy() and addon.Pricing.LastScan() == clock)
do
    local vendor = 150
    C_Item = { GetItemInfo = function(id)
        if id == 13463 then return "Dreamfoil", nil,nil,nil,nil,nil,nil,nil,nil,nil, vendor end
    end }
    local function tick()
        for _, f in ipairs(frames) do
            if f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f, .1) end
        end
    end
    click("Vendor deals")
    tick()
    assert(visible("Label", "50 copper") and visible("Label", "150 copper"))
    assert(visible("Label", "1") and not visible("Label", "81"))
    openHistory("Dreamfoil")
    assert(visible("Button", "Check Live Price"))
    addon.History.Hide()
    for _, value in ipairs({100, 99, 0}) do
        vendor = value
        SlashCmdList.FOREVERMARKETWATCH("vendor")
        tick()
        assert(not visible("Label", "Dreamfoil"))
    end
    local oldData = FMWData
    clock = clock + 1
    FMWData = { snapshot = clock, items = {} }
    for id = 1, 11 do FMWData.items[id] = { ask = id, listed = 999 } end
    local cold = true
    C_Item.GetItemInfo = function(id)
        if id == 1 and cold then cold = false; return end
        if id <= 11 then return "Deal " .. id, nil,nil,nil,nil,nil,nil,nil,nil,nil, 200 end
        return "Other", nil,nil,nil,nil,nil,nil,nil,nil,nil, 0
    end
    click("Recheck")
    for i = 1, 15 do tick() end
    assert(visible("Label", "Deal 1") and not visible("Label", "Deal 11"))
    assert(visible("Label", "--") and not visible("Label", "999"))
    click("Next")
    assert(visible("Label", "Deal 11") and not visible("Label", "Deal 1"))
    FMWData.snapshot = clock - 7500
    click("Recheck")
    tick()
    assert(not visible("Label", "Deal 1") and not visible("Label", "Deal 11"))
    FMWData = oldData
    C_Item = nil
    click("Watchlist")
end
search:SetText("Dreamfoil")
openHistory("Dreamfoil |cff9da7b3#13463|r")
assert(visible("Label", "Large price gap"))
local quantity = assert(visible("EditBox", "1"))
quantity:SetText("10")
assert(visible("Label", "Buy 10 for 9100 copper"))
quantity:SetText("82")
assert(visible("Label", "Insufficient supply · 81 available"))
addon.History.Hide()
local function browse()
    clock = clock + 1
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(13463), {}, true)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 13463)
end
auctionRows = { { quantity = 1, unitPrice = 175 } }
browse()
assert(addon.Pricing.Get(13463).price == 100)
SlashCmdList.FOREVERMARKETWATCH("settings")
click("Update prices while browsing  Off")
click("Watchlist")
browse()
local price = assert(visible("Label", "175 copper")).parent
price.scripts.OnEnter(price)
assert(table.concat(legend, " "):find("Limited supply", 1, true))
price.scripts.OnLeave(price)
auctionRows = {}
browse()
assert(visible("Label", "No listings"))
clock = clock + 7500
for _, f in ipairs(frames) do
    if f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f, 1) end
end
assert(visible("Label", "Previously empty"))

local bear = "|Hitem:91234::::::-12:|h[Hat of the Bear]|h"
SlashCmdList.FOREVERMARKETWATCH("add " .. bear)
SlashCmdList.FOREVERMARKETWATCH("add |Hitem:91234::::::-13:|h[Hat of the Eagle]|h")
assert(FMWSettings.watchLinks[91234] == "item:91234::::::-12:")

if arg[1] then
    local exported = assert(io.open(arg[1], "w"))
    exported:write('FMWWatchlist = "' .. twoGroups .. '"\n')
    exported:close()
end
print("Watchlist, price history, live quotes, auction transactions, native tab, and SavedVariables checks passed.")
