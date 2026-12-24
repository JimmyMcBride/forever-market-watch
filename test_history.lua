-- Local history model, chart, settings and a 30-day synthetic SavedVariables benchmark.
local day, hour = 86400, 3600
local now, faction = 20000 * day + 10, "Alliance"
function time() return now end
function GetCurrentRegion() return 1 end
function RegionalUniqueNamesEnabled() return true end
function UnitFactionGroup() return faction end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function() return false end }
date, tinsert, UISpecialFrames = os.date, table.insert, {}
FMWWatchlist = "1||"
FMWTransactions = { sentinel = true }

local FMW, P, L
local function reload()
    FMW = {}
    for _, name in ipairs({ "Watchlist", "Pricing", "LocalHistory", "PriceView", "PriceHistory" }) do
        assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", FMW)
    end
    P, L = FMW.Pricing, FMW.LocalHistory
    P.Init()
    L.Init()
end
reload()
local function watch(ids)
    local list = { items = {}, groups = {} }
    for _, id in ipairs(ids) do list.items[#list.items + 1] = { id = id, name = "Item" .. id } end
    FMWWatchlist = FMW.Watchlist.Encode(list)
    L.WatchesChanged()
end
local function publish(id, price, source, variant)
    local bucket = {}
    if price then P.Add(bucket, id, variant, price, 5, false)
    else P.Empty(bucket, id, variant) end
    assert(P.Commit(bucket, source or "search", now, P.Market()))
end
assert(FMWSettings.recordHistory and FMWSettings.historyHours == 24 and FMWSettings.historyDays == 30)
publish(1, 100, "scan")
now = now + 10
publish(1, 200)
publish(1, 250, "scan")
local rows = L.Get(1, nil, 1)
assert(#rows == 1 and rows[1].price == 200 and rows[1].checked == now and rows[1].source == "search")
rows[1].price = 5
assert(L.Get(1, nil, 1)[1].price == 200)
assert(#L.Get(1, nil, 7) == 0)
watch({1})
assert(L.Get(1, nil, 7)[1].price == 200)
now = now + 2 * hour
publish(1, nil)
rows = L.Get(1, nil, 1)
assert(#rows == 2 and rows[2].empty and rows[2].price == nil)
assert(L.Get(1, nil, 7)[1].empty)
now = now + day * 2
reload()
assert(#L.Get(1, nil, 1) == 0 and L.Get(1, nil, 7)[1].empty)
publish(1, 300)
watch({})
now = now + day
publish(1, 450)
rows = L.Get(1, nil, 7)
assert(#rows == 2 and rows[2].price == 300)
faction = "Horde"
assert(#L.Get(1, nil, 1) == 0)
publish(1, 650)
faction = nil
publish(1, 700)
assert(L.Get(1, nil, 1)[1].price == 700)
reload()
assert(#L.Get(1, nil, 1) == 0)
faction = "Alliance"
assert(L.Get(1, nil, 1)[1].price == 450)
local link = "item:2::::::-42"
FMWSettings.watchLinks = { [2] = link }
watch({1, 2})
publish(2, 50, "search", link)
publish(2, 80, "search", "item:2::::::-43")
assert(L.Get(2, link, 1)[1].price == 50 and L.Get(2, link, 7)[1].price == 50)
assert(#L.Get(2, "item:2::::::-43", 7) == 0)

-- Exercise chart controls, gap drawing, hover labels and settings using the real handlers.
local widgets = {}
local methods = {}
local function noop() end
function CreateFrame(kind, name, parent)
    local frame = setmetatable({ kind = kind, scripts = {}, shown = true }, {__index = methods})
    widgets[#widgets+1] = frame
    return frame
end
for name in ("SetPoint SetSize SetFrameStrata SetFrameLevel SetMovable EnableMouse RegisterForDrag SetWidth SetJustifyH " ..
    "SetWordWrap SetTextColor SetAutoFocus SetMaxLetters SetAllPoints SetColorTexture SetThickness SetStartPoint " ..
    "SetEndPoint ClearAllPoints"):gmatch("%S+") do methods[name] = noop end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:SetText(v) self.value = v end
function methods:GetText() return self.value end
function methods:CreateFontString() return CreateFrame("Label") end
function methods:CreateTexture() return CreateFrame("Texture") end
function methods:CreateLine() return CreateFrame("Line") end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v end
function methods:IsShown() return self.shown end
methods.IsVisible = methods.IsShown
function methods:SetEnabled(v) self.enabled = v end
function methods:IsMouseOver() return true end
function methods:GetLeft() return 0 end
function methods:GetEffectiveScale() return 1 end
function GetCursorPosition() return 550, 0 end
local function find(kind, value)
    for _, w in ipairs(widgets) do
        if w.shown and w.kind == kind and (not value or w.value == value) then return w end
    end
end
local function click(label)
    local w = assert(find("Button", label), label)
    assert(w.enabled ~= false)
    w.scripts.OnClick(w)
end
FMW.LivePrice = { CanCheck = function() return false, "No AH" end }
FMW.History.Show({id = 1, name = "Item1"}, {isWatched = function() return true end, format = tostring})
assert(find("Button", "Local") and not find("Button", "90D") and not find("Button", "Companion"))
now = now + 2 * hour
publish(1, 500, "scan")
FMW.History.RefreshPrice()
assert(not find("Line"), "must not connect across a missing hour")
assert(find("Label", "Latest  500   |   +11.1%   |   Low  450   High  500"))
local function hover(origin)
    for _, w in ipairs(widgets) do
        if w.scripts.OnUpdate then w.scripts.OnUpdate(w, .1) end
    end
    assert(find("Label", date("!%b %d, %H:%M UTC", now) .. "   ·   " .. origin))
end
hover("500   ·   Full scan")
now = now + hour
publish(1, 520)
FMW.History.RefreshPrice()
assert(find("Line"))
publish(1, nil)
FMW.History.RefreshPrice()
assert(not find("Line"))
hover("No listings   ·   Item search")
FMWData = { market = "US Normal Alliance", snapshot = now, items = { [1] = {ask = 999} } }
FMWPriceHistory = { [1] = { daily = {{now - 2*day, 655}} } }
FMW.History.Show({id = 1, name = "Item1"}, {isWatched = function() return true end, format = tostring})
assert(find("Button", "90D"))
click("Local")
assert(not find("Button", "90D") and #L.Get(1, nil, 1) == 3)
click("7D")
click("30D")
click("Companion")
click("90D")
assert(FMWData.items[1].ask == 999 and FMWPriceHistory[1].daily[1][2] == 655)

local function control(_, title, _, _, _, fn)
    local widget = CreateFrame("Button")
    widget:SetText(title)
    widget:SetScript("OnClick", fn)
    return widget
end
L.Settings({}, function() return CreateFrame("Label") end, control, function() return CreateFrame("Box") end)
click("Record local price history  |cff55dd88On|r")
now = now + 10
publish(1, 900)
assert(L.Get(1, nil, 1)[3].empty and P.Get(1).price == 900)
click("Record local price history  Off")
local h, d = find("Box", "24"), find("Box", "30")
h:SetText("0")
click("Apply retention")
assert(FMWSettings.historyHours == 24)
h:SetText("1")
d:SetText("1")
click("Apply retention")
assert(#L.Get(1, nil, 1) == 1 and #L.Get(1, nil, 7) == 1)
click("Clear Local Price History")
click("Cancel")
assert(#L.Get(1, nil, 1) == 1)
local watches = FMWWatchlist
click("Clear Local Price History")
click("Confirm clear")
reload()
assert(#L.Get(1, nil, 1) == 0 and FMWSettings.historyHours == 1 and P.Get(1).price == 900)
assert(watches == FMWWatchlist and FMWTransactions.sentinel and FMWPriceHistory[1].daily[1][2] == 655)
print("Local history, watch transitions, chart sources, gaps, settings and clear checks passed.")

-- Optional stress test of history only. Serialize the generated numeric tables
-- as Lua text, then load/execute them as a proxy for a SavedVariables reload.
if arg and arg[1] == "--benchmark" then
    FMWSettings, FMWLocalHistory, FMWWatchlist = {}, {}, "1||"
    now = 20000 * day
    reload()
    local ids = {}
    for id = 1, 100 do ids[id] = id end
    watch(ids)
    local market = P.Market()
    local function snapshot()
        local lines = { "return " }
        local function write(v)
            if type(v) ~= "table" then lines[#lines+1] = tostring(v); return end
            lines[#lines+1] = "{\n"
            for key, value in pairs(v) do
                local k = type(key) == "number" and tostring(key) or string.format("%q", key)
                lines[#lines+1] = "[" .. k .. "]="
                write(value)
                lines[#lines+1] = ",\n"
            end
            lines[#lines+1] = "}"
        end
        local t0 = os.clock()
        write(FMWLocalHistory)
        local body = table.concat(lines)
        local t1 = os.clock()
        local restored = assert(loadstring(body))()
        local t2 = os.clock()
        assert(restored[market])
        return #body, (t1-t0)*1000, (t2-t1)*1000
    end
    local worst, cpu, initial = 0, 0
    local q = {source = "scan"}
    for i = 1, 30*24 do
        q.checked = now
        local start = os.clock()
        for id = 1, 7500 do
            q.price = 10000 + id + i
            L.Record(id, q, market)
        end
        local elapsed = (os.clock()-start)*1000
        worst, cpu = math.max(worst, elapsed), cpu + elapsed
        if i == 24 then initial = snapshot() end
        now = now + hour
    end
    now = now - hour
    assert(#L.Get(1, nil, 1) == 24 and #L.Get(1, nil, 30) == 30)
    assert(#L.Get(101, nil, 30) == 0 and #L.Get(101, nil, 1) == 24)
    local final, saved, loaded = snapshot()
    assert(final < initial * 1.2)
    local t0 = os.clock()
    for i = 1, 1000 do L.Get(i, nil, 1) end
    print(("720 hourly scans, 7500 IDs, 100 watches. Day 1/30 Lua bytes %d/%d. Encode/load %.1f/%.1f ms. " ..
        "History per scan mean/max %.2f/%.2f ms. 1000 chart queries %.1f ms."):format(
        initial, final, saved, loaded, cpu/720, worst, (os.clock()-t0)*1000))
    now = now + 31 * day
    reload()
    assert(not next(FMWLocalHistory))
end

-- Unwatched market history expands one item at a time and preserves gaps.
do
    local t = 20000 * day + 120
    local snapshot = { snapshot = t, items = {} }
    FMWMarketHistory = { formatVersion = 1, market = "US Normal Alliance", snapshot = t,
        hourly = { [9876] = "50:88,2:99,0:120," }, daily = { [9876] = "85:70,8:90,0:120," } }
    local series = FMW.History.Series(9876, 1, snapshot, {}, t)
    assert(#series == 2 and series[1][1] == t-120-2*hour and series[2][2] == 120)
    assert(#FMW.History.Series(9876, 2, snapshot, nil, t) == 3)
    assert(#FMW.History.Series(9876, 3, snapshot, nil, t) == 2)
    assert(#FMW.History.Series(9876, 4, snapshot, nil, t) == 3)
    local watched = { [9876] = { hourly = { { t-2*hour, 105 } } } }
    assert(FMW.History.Series(9876, 1, snapshot, watched, t)[1][2] == 105)
    FMWMarketHistory.market = "other"
    assert(#FMW.History.Series(9876, 1, snapshot, nil, t) == 0)
    FMWMarketHistory = nil
end
