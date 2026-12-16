-- Exercise live quote publication, persisted alert state and the settings controls.
local now, faction, output = 1800000000, "Alliance", {}
local report = print
function print(message) output[#output + 1] = message end
function time() return now end
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return faction end
function RegionalUniqueNamesEnabled() return true end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function() return false end }
ForeverMarketWatchAPI = { FormatCopper = function(value) return value .. "c" end }
FMWSettings = {}
FMWData = { snapshot = now, market = "US Normal Alliance",
    items = { [1] = { name = "Dreamfoil", ask = 500 } }, watch_seed = {{ id = 1, name = "Dreamfoil" }} }

local controls, inputs, choices = {}, {}, {}
local ui = {}
function ui:SetText(value) self.value = value end
function ui:GetText() return self.value end
function ui:SetEnabled(value) self.enabled = value end
function ui:SetAllPoints() end
function ui:SetMaxLetters() end
function ui:ClearFocus() end
function ui:SetScript() end
function CreateFrame() return setmetatable({}, { __index = ui }) end
local function button(_, title, _, _, _, action)
    local frame = CreateFrame()
    frame.click = function() assert(frame.enabled ~= false); action(frame) end
    controls[title] = frame
    return frame
end
local function edit()
    inputs[#inputs + 1] = CreateFrame()
    return inputs[#inputs]
end
MenuUtil = { CreateContextMenu = function(_, populate)
    populate(nil, { SetScrollMode = function() end, CreateButton = function(_, name, click) choices[name] = click end })
end }

local addon, panel, p
local function reload()
    addon, controls, inputs = {}, {}, {}
    for _, name in ipairs({ "Watchlist", "Pricing", "Alerts" }) do
        assert(loadfile("ForeverMarketWatch/" .. name .. ".lua"))("ForeverMarketWatch", addon)
    end
    p = addon.Pricing
    p.Init()
    addon.Alerts.Init()
    addon.Alerts.SyncWatches(addon.Watchlist.Load(FMWData, FMWWatchlist))
    panel = addon.Alerts.Settings({}, CreateFrame, button, edit)
    panel:UpdateInfo()
end

local function observe(price, source, id, variant)
    now = now + 1
    id = id or 1
    local bucket = {}
    if price then p.Add(bucket, id, variant, price, 1, false, false, "Test")
    else p.Empty(bucket, id, variant) end
    assert(p.Commit(bucket, source or "search", now, p.Market()))
end

reload()
assert(controls[""].value == "Dreamfoil" and not controls["Remove alert"].enabled)
local save = controls["Save alert"].click
save()
assert(not FMWSettings.alerts[1])
inputs[2]:SetText("100")
save()
assert(not FMWSettings.alerts[1])
inputs[2]:SetText("2")
inputs[5]:SetText("1")
save()
assert(not FMWSettings.alerts[1])
inputs[5]:SetText("4")
panel:UpdateInfo()
save()
assert(FMWSettings.alerts[1].low == 200 and FMWSettings.alerts[1].high == 400)

-- A snapshot is neither a baseline nor an in-game alert. No initial burst.
observe(150)
observe(180)
assert(#output == 0)
observe(300)
addon.Alerts.Check(1, { id=1, source="snapshot", price=100, checked=now }, p.Market())
addon.Alerts.Check(1, { id=1, source="search", price=100, checked=now-7201 }, p.Market())
now = now + 2
FMWData.snapshot = now
local delayed = {}
p.Add(delayed, 1, nil, 120, 1, false)
p.Commit(delayed, "scan", now - 1, p.Market())
assert(p.Get(1).source == "snapshot")
assert(#output == 0)
observe(200, "scan")
assert(#output == 1 and output[1]:find("Dreamfoil") and output[1]:find("200c") and output[1]:find("full scan"))
observe(180)
observe(300)
reload()
observe(100)
assert(#output == 1)
observe(400)
assert(#output == 2 and output[2]:find("at or above"))
now = now + 900
observe(500)
assert(#output == 2)
observe(190)
assert(#output == 3)
observe(nil)
observe(450)
assert(#output == 3)
faction = "Horde"
observe(145)
assert(#output == 3)
observe(310)
observe(200)
assert(#output == 4)
faction = nil
observe(300)
observe(150)
assert(#output == 4)
faction = "Alliance"

-- Unwatched items, disabled rules, and unrelated equipment variants stay silent.
controls["Remove alert"].click()
assert(not FMWSettings.alerts[1])
observe(300)
observe(150)
assert(#output == 4)
local list = { items = { { id = 1, name = "Dreamfoil" }, { id = 10, name = "Hat" } }, groups = {} }
FMWSettings.watchLinks = { [10] = "item:10::::::-12:" }
addon.Alerts.SyncWatches(list)
controls[""].click()
choices.Hat()
inputs[1]:SetText("1")
controls["Save alert"].click()
observe(11000, "search", 10, { itemSuffix = -12 })
observe(9500, "search", 10, { itemSuffix = -13 })
assert(#output == 4)
observe(9500, "search", 10, { itemSuffix = -12 })
assert(#output == 5 and output[5]:find("Hat"))
addon.Alerts.SyncWatches({ items = {} })
panel:UpdateInfo()
assert(not controls["Save alert"].enabled and not FMWSettings.alerts[10])
report("Alert checks passed for threshold crossings, cooldown, market and variant isolation, opt-out, and desktop overlap.")
