local _, FMW = ...
local Companion = {}
FMW.Companion = Companion

local market = "US Normal Alliance"
local project = "https://github.com/JimmyMcBride/forever-market-watch"
local problem, skipped

local function finite(n)
    return type(n) == "number" and n > -math.huge and n < math.huge
end

local function validID(n)
    return finite(n) and n > 0 and n <= 2147483647 and n == math.floor(n)
end

local function validText(s)
    return type(s) == "string" and s ~= "" and not s:find("[%c|]")
end

local function supported(data)
    -- Legacy Python exports predate the explicit format field.
    return type(data) == "table" and (data.formatVersion == nil or data.formatVersion == 1)
end

local function validStamp(stamp, through)
    return finite(stamp) and stamp > 0 and stamp <= through and stamp == math.floor(stamp)
end

local function filter(list, valid)
    if list == nil then return end
    if type(list) ~= "table" then skipped = true; return end
    local result = {}
    for _, entry in ipairs(list) do
        if valid(entry) then result[#result + 1] = entry else skipped = true end
    end
    return result
end

local metrics = { "median", "listed", "vol24", "routeVol24", "depth5", "sure24", "flowHours", "sell",
    "change1", "change24", "change7" }

local function cleanItem(id, row)
    if not validID(id) or type(row) ~= "table" or not finite(row.ask) or row.ask <= 0 then return false end
    if not validText(row.name) then row.name = "Item " .. id end
    for _, field in ipairs(metrics) do
        local n = row[field]
        if n ~= nil and (not finite(n) or (n < 0 and field:sub(1, 6) ~= "change")) then
            row[field], skipped = nil, true
        end
    end
    -- The exporter uses zero for missing hourly slots. Never shift later observations.
    if row.series ~= nil then
        if type(row.series) ~= "table" or #row.series > 24 then
            row.series, skipped = nil, true
        else
            for i = 1, #row.series do
                local price = row.series[i]
                if not finite(price) or price < 0 then row.series[i], skipped = 0, true end
            end
        end
    end
    return true
end

local function cleanHistory(history, stamp)
    if stamp == 0 or history == nil then return {} end
    if not supported(history) or ((history.formatVersion or history.market) and history.market ~= market) then
        skipped = true
        return {}
    end
    local function validPoint(point)
        return type(point) == "table" and validStamp(point[1], stamp)
            and finite(point[2]) and point[2] > 0
    end
    local result = {}
    for id, entry in pairs(history) do
        if validID(id) and type(entry) == "table" then
            result[id] = { hourly = filter(entry.hourly, validPoint), daily = filter(entry.daily, validPoint) }
        end
    end
    return result
end

local function validate(data)
    if data == nil then return end
    if not supported(data) then return "Unsupported snapshot format." end
    if data.market ~= market then return "Missing or unsupported market." end
    if type(data.items) ~= "table" then return "Missing item prices." end
    if data.snapshot == 0 and not next(data.items) then return end -- Empty install with optional watch seeds.
    if not validStamp(data.snapshot, time()) then return "Invalid or future snapshot time." end
    for id, row in pairs(data.items) do
        if not cleanItem(id, row) then data.items[id], skipped = nil, true end
    end
    if not next(data.items) then return "No valid item prices." end
end

function Companion.Init()
    -- Validate the decoded export once. Never replace saved local quotes, watches or transactions.
    skipped = false
    problem = validate(FMWData)
    if problem or not FMWData then
        FMWData, FMWPriceHistory = { snapshot = 0, market = market, items = {}, farms = {} }, {}
        return
    end
    local data = FMWData
    if type(data.catalog) ~= "table" then data.catalog = {} end
    for id, name in pairs(data.catalog) do
        if not validID(id) or not validText(name) then data.catalog[id] = nil end
    end
    if not finite(data.auction_cut) or data.auction_cut < 0 or data.auction_cut > 1 then data.auction_cut = nil end
    data.watch = filter(data.watch, validID)
    data.missing_watch = filter(data.missing_watch, validText)
    data.watch_seed = filter(data.watch_seed, function(seed)
        return type(seed) == "table" and validText(seed.name) and (seed.id == nil or validID(seed.id))
    end)
    data.farms = data.snapshot > 0 and filter(data.farms, function(farm)
        return type(farm) == "table" and validText(farm.name) and (farm.net == nil or finite(farm.net))
            and (farm.note == nil or farm.note == "" or validText(farm.note))
    end) or {}
    FMWPriceHistory = cleanHistory(FMWPriceHistory, data.snapshot)
end

function Companion.HasSnapshot()
    return FMWData ~= nil and FMWData.snapshot > 0 and FMW.Pricing.SnapshotCompatible()
end

local function canReload()
    if InCombatLockdown and InCombatLockdown() then
        print("Forever Market Watch: wait until combat ends to reload.")
        return false
    end
    if FMW.Scan and FMW.Scan.Busy() then
        print("Forever Market Watch: finish the auction scan before reloading.")
        return false
    end
    return true
end

function Companion.Reload()
    if not canReload() then return end
    local which = "FOREVER_MARKET_WATCH_RELOAD"
    StaticPopupDialogs[which] = StaticPopupDialogs[which] or {
        text = "Reload the entire WoW interface to load the latest saved Companion prices and history?",
        button1 = "Reload UI", button2 = CANCEL, timeout = 0, hideOnEscape = true, whileDead = true,
        OnAccept = function()
            if not canReload() then return end
            local reload = C_UI and C_UI.Reload or ReloadUI
            reload()
        end,
    }
    StaticPopup_Show(which)
end

function Companion.Settings(parent, text, button, editBox)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local function line(y, value)
        local label = text(panel, 18, y, 735)
        label:SetText(value)
        return label
    end
    line(-80, "FOREVER COMPANION   ·   Optional desktop data for US Normal Alliance")
    line(-102, "Hourly snapshots add extended price history, estimated sales and demand. Local scans work independently.")
    local snapshot = line(-132, "")
    local status = line(-151, "")
    line(-186, "WINDOWS SETUP   ·   Installer pending")
    line(-207, "1. Use the project address below to check release availability. No Windows installer is published yet.")
    line(-230, "2. When available, install Forever Companion and confirm your WoW Forever folder (World of Warcraft\\_forever_).")
    line(-253, "3. Choose Sync now. After a successful sync, start WoW or type /reload to load the files.")
    line(-281, "Optional: turn on Reload reminders in Forever Companion under Settings > Alerts.")
    local box = editBox(panel, 18, -309, 555)
    box:SetMaxLetters(160)
    box:SetText(project)
    button(panel, "Select address", 585, -309, 155, function()
        box:SetText(project)
        box:SetFocus()
        box:HighlightText()
    end)
    line(-345, "Select the address and press Ctrl+C or Cmd+C. Paste it into a browser outside WoW.")
    text(panel, 18, -380, 565):SetText("Check Forever Companion for sync status. Reload UI reads the saved files.")
    button(panel, "Reload UI", 585, -373, 155, Companion.Reload)

    function panel:UpdateInfo()
        local stamp = FMWData and FMWData.snapshot
        local compatible, reason = FMW.Pricing.SnapshotCompatible()
        if stamp and stamp > 0 then
            snapshot:SetText("Loaded: " .. market .. "   ·   " .. date("%b %d, %Y %H:%M", stamp)
                .. "   ·   " .. FMW.PriceView.Age(stamp))
        else
            snapshot:SetText("No companion data loaded")
        end
        if not compatible then
            status:SetText(reason or "The external feed does not match this market.")
        elseif problem then
            status:SetText(problem .. " Sync again and use /reload.")
        elseif stamp and stamp > 0 and time() - stamp > FMWSettings.maxHours * 3600 then
            status:SetText("Stale snapshot. Sync again and use /reload. Older prices are for reference only.")
        elseif skipped then
            status:SetText("Some invalid entries were skipped. Sync again and use /reload.")
        else
            status:SetText("Choose Reload UI after syncing while WoW is open.")
        end
    end
    panel:UpdateInfo()
    return panel
end
