local _, FMW = ...
local P, View, Local = FMW.Pricing, FMW.PriceView, FMW.LocalHistory
local History = {}
FMW.History = History

local day, hour = 86400, 3600
local ranges = { { "24H", 1 }, { "7D", 7 }, { "30D", 30 }, { "90D", 90 } }

-- Expand only the selected item. Ages are relative to the archive's own snapshot.
local function marketSeries(id, interval)
    local data = FMWMarketHistory
    if not data or data.formatVersion ~= 1 or data.market ~= "US Normal Alliance" or not data.snapshot then return end
    local rows = interval == day and data.daily or data.hourly
    return rows and rows[id]
end

function History.Series(id, range, data, archive, now)
    local snapshot = (data and data.snapshot or 0)
    local finish = snapshot > 0 and snapshot or now
    local interval = range > 2 and day or hour
    if interval == day then finish = math.floor(finish / day) * day end
    local start = finish - ranges[range][2] * day + (interval == day and day or 0)
    local points = {}
    local packed = marketSeries(id, interval)
    if packed then
        local last = math.floor(FMWMarketHistory.snapshot / interval)
        for age, value in packed:gmatch("(%d+):([^,]+),") do
            local bucket, price = last - tonumber(age), tonumber(value)
            local stamp = bucket * interval
            if stamp >= start and stamp <= finish and price and price > 0 then
                points[bucket] = { stamp, price }
            end
        end
    end
    local history = archive and archive[id]
    for _, point in ipairs(history and history[interval == day and "daily" or "hourly"] or {}) do
        local stamp, price = point[1], point[2]
        if stamp >= start and stamp <= finish and price > 0 then
            points[math.floor(stamp / interval)] = point
        end
    end

    local item = data and data.items[id]
    local recent = item and item.series or {}
    local daily = {}
    for i, price in ipairs(recent) do
        local stamp = snapshot - (#recent - i) * hour
        if price > 0 and stamp >= start then
            local bucket = math.floor(stamp / interval)
            if interval == day then
                daily[bucket] = { bucket * day, price }
            elseif not points[bucket] or i == #recent then
                points[bucket] = { stamp, price }
            end
        end
    end
    if item and item.ask and item.ask > 0 and snapshot > 0 then
        local bucket = math.floor(snapshot / interval)
        if interval == day then daily[bucket] = { bucket * day, item.ask }
        else points[bucket] = { snapshot, item.ask } end
    end
    for bucket, point in pairs(daily) do
        if not points[bucket] or bucket * day == finish then points[bucket] = point end
    end
    local series = {}
    for _, point in pairs(points) do series[#series + 1] = point end
    table.sort(series, function(a, b) return a[1] < b[1] end)
    return series, start, finish, interval
end

local frame, plot, title, stats, hover, empty, leftDate, rightDate, pointer, source
local item, actions, range, positions = nil, nil, 1, {}
local buttons, labels, strokes, dots = {}, {}, {}, {}
local watchButton, localButton, companionButton, localView, revision
local liveButton, liveStatus, liveText, market
local currentPrice, depth, warnings, quantity, estimate
local embedded
local latestLabel = ""
local width, height = 550, 128

local function label(parent, font, x, y, anchor)
    local region = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    region:SetPoint(anchor or "TOPLEFT", parent, anchor or "TOPLEFT", x, y)
    return region
end

local button = FMW.PriceView.Button

local function companionAvailable()
    return item.id and P.SnapshotCompatible() and P.Key(item.id, item.link) == item.id
        and (FMWData and FMWData.items[item.id] or FMWPriceHistory and FMWPriceHistory[item.id]
            or marketSeries(item.id, day) or marketSeries(item.id, hour))
end

local function observation(point)
    local stamp = date(not localView and range > 2 and "!%b %d, %Y" or "!%b %d, %H:%M UTC", point[1])
    local value = point[2] and actions.format(point[2]) or "No listings"
    local origin = point.source and (point.source == "scan" and "Full scan" or "Item search")
    return stamp .. "   ·   " .. value .. (origin and "   ·   " .. origin or "")
end

local function hoverPoint(point)
    pointer:ClearAllPoints()
    pointer:SetPoint("TOPLEFT", plot, "TOPLEFT", point.x, 0)
    pointer:Show()
    hover:SetText(observation(point))
end

local function draw()
    for _, stroke in ipairs(strokes) do stroke:Hide() end
    for _, dot in ipairs(dots) do dot:Hide() end
    positions = {}
    local available = companionAvailable()
    localView = not available or FMWSettings.localHistoryView == true
    localButton:SetEnabled(not localView)
    companionButton:SetShown(not not available)
    companionButton:SetEnabled(localView)
    buttons[4]:SetShown(not localView)
    if localView and range == 4 then range = 3 end
    for i, control in ipairs(buttons) do control:SetEnabled(i ~= range) end
    local series, start, finish, interval
    revision = Local.revision
    if localView then
        local points
        points, start, finish, interval = Local.Get(item.id, item.link, ranges[range][2])
        series = {}
        for i, point in ipairs(points) do
            series[i] = { point.checked, point.price, source = point.source }
        end
        source:SetText((interval == hour and "Hourly" or "Daily") .. " · per item · local")
        if not FMWSettings.recordHistory then
            empty:SetText("Recording is off. Enable local history in settings.")
        elseif interval == day then
            empty:SetText("Watch this item to keep daily observations.")
        else
            empty:SetText("Scan or browse auctions to start local history.")
        end
    else
        series, start, finish, interval = History.Series(item.id, range, FMWData, FMWPriceHistory, time())
        source:SetText((interval == day and "Daily" or "Hourly") .. " · US Normal Alliance")
        empty:SetText("No prices in this range. Sync Companion and reload.")
    end
    local dateFormat = range == 1 and "!%b %d %H:%M" or "!%b %d"
    leftDate:SetText(date(dateFormat, start))
    rightDate:SetText(date(dateFormat, finish))
    empty:SetShown(#series == 0)
    pointer:Hide()
    latestLabel = ""
    hover:SetText(latestLabel)
    if #series == 0 then
        stats:SetText("No quotes in this range")
        for _, tick in ipairs(labels) do tick:SetText("") end
        return
    end

    local first, last = series[1], series[#series]
    local low, high
    for _, point in ipairs(series) do
        if point[2] then
            low, high = math.min(low or point[2], point[2]), math.max(high or point[2], point[2])
        end
    end
    local move = first ~= last and first[2] and last[2]
        and string.format("   |   %+.1f%%", (last[2] / first[2] - 1) * 100) or ""
    local latest = last[2] and actions.format(last[2]) or "No listings"
    local bounds = low and ("   |   Low  " .. actions.format(low) .. "   High  " .. actions.format(high)) or ""
    stats:SetText("Latest  " .. latest .. move .. bounds)
    local bottom, top
    if low then
        local padding = math.max(1, (high - low) * 0.1, low * 0.01)
        bottom, top = math.max(0, low - padding), high + padding
    end
    for i, tick in ipairs(labels) do
        tick:SetText(low and actions.format(top - (top - bottom) * (i - 1) / (#labels - 1)) or "")
    end

    -- Observation times vary within their UTC bucket. Never draw across an
    -- unobserved bucket or a confirmed absence of listings.
    local function adjacent(a, b)
        return a and b and a[2] and b[2] and math.floor(b[1]/interval) == math.floor(a[1]/interval) + 1
    end
    local usedLines, usedDots = 0, 0
    for i, point in ipairs(series) do
        local x = (point[1] - start) * width / (finish - start)
        local y = point[2] and (point[2] - bottom) * height / (top - bottom) or 0
        local prev, nextPoint = positions[i - 1], series[i + 1]
        positions[i] = { point[1], point[2], x = x, y = y, source = point.source }
        if adjacent(prev, point) then
            usedLines = usedLines + 1
            local stroke = strokes[usedLines] or plot:CreateLine(nil, "ARTWORK")
            stroke:SetThickness(2)
            stroke:SetColorTexture(.30, .81, .67, 1)
            stroke:SetStartPoint("BOTTOMLEFT", plot, prev.x, prev.y)
            stroke:SetEndPoint("BOTTOMLEFT", plot, x, y)
            strokes[usedLines] = stroke
            stroke:Show()
        elseif not adjacent(point, nextPoint) then
            usedDots = usedDots + 1
            local dot = dots[usedDots] or plot:CreateTexture(nil, "ARTWORK")
            if point[2] then
                dot:SetColorTexture(.30, .81, .67, 1)
                dot:SetSize(4, 4)
            else
                dot:SetColorTexture(1, .73, .22, 1)
                dot:SetSize(2, 9)
            end
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y)
            dots[usedDots] = dot
            dot:Show()
        end
    end
    latestLabel = "Latest observation · " .. observation(last)
    hover:SetText(latestLabel)
end

local function updateEstimate()
    local count = tonumber(quantity:GetText())
    if not count or count <= 0 or count ~= math.floor(count) then
        estimate:SetText("Enter a whole quantity.")
        return
    end
    local q = item.id and P.Get(item.id, item.link)
    if not q or q.stale or not q.tiers or q.allVariants then
        estimate:SetText("Current matching listings needed for a purchase estimate.")
        return
    end
    local cost, units = P.Cost(q, count)
    estimate:SetText(cost and ("Buy " .. units .. " for " .. actions.format(cost))
        or ("Insufficient supply · " .. units .. " available"))
end

function History.RefreshPrice()
    if not frame or not frame:IsVisible() then return end
    if market ~= P.Market() then
        market, liveText = P.Market(), nil
        liveStatus:SetText("")
        draw()
    elseif localView and Local.revision ~= revision then
        draw()
    end
    local q = item.id and P.Get(item.id, item.link)
    currentPrice:SetText(View.Price(q, actions.format) .. (q and "   ·   " .. View.Status(q) or ""))
    depth:SetText(q and View.Supply(q, actions.format) or "")
    warnings:SetText(q and View.Warnings(q) or "")
    updateEstimate()
    liveButton:SetEnabled(item.id ~= nil and FMW.LivePrice.CanCheck())
end

local function updateLivePrice()
    local enabled, hint = FMW.LivePrice.CanCheck()
    liveButton:SetEnabled(enabled and item.id ~= nil)
    liveStatus:SetText(not item.id and "Use an item link to check this item's live price."
        or liveText or hint or "Current listings at the open Auction House.")
    History.RefreshPrice()
end

local function checkLivePrice()
    local id, selected, origin = item.id, item, market
    if not id or not FMW.LivePrice.CanCheck() then return end
    liveText = nil
    FMW.LivePrice.Check(id, function(quote, message)
        if item == selected and origin == P.Market() then
            liveText = quote and ("Checked " .. date("%b %d, %H:%M:%S", quote.checked)) or message
        end
        updateLivePrice()
    end, item.link)
    updateLivePrice()
end

local function create()
    frame = View.Panel("FMWPriceHistoryPanel", UIParent)
    frame:SetSize(720, 416)
    frame:SetPoint("CENTER", 45, -10)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(100)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) if not embedded then self:StartMoving() end end)
    frame:SetScript("OnDragStop", function(self) if not embedded then self:StopMovingOrSizing() end end)
    tinsert(UISpecialFrames, "FMWPriceHistoryPanel")
    if frame.TitleText then frame.TitleText:SetText("Auction Price History") end
    title = label(frame, "GameFontNormalLarge", 20, -36)
    title:SetWidth(385)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    watchButton = button(frame, "Watch", 490, -31, 85, function() actions.watch(item) end)
    button(frame, "Add to group", 580, -31, 115, function(owner) actions.group(owner, item) end)
    liveButton = button(frame, "Check Live Price", 20, -64, 128, checkLivePrice)
    liveStatus = label(frame, nil, 158, -71)
    FMW.LivePrice.OnStatus = updateLivePrice
    currentPrice = label(frame, "GameFontNormal", 20, -96)
    depth = label(frame, nil, 20, -114)
    warnings = label(frame, nil, 20, -132)
    warnings:SetTextColor(1, .73, .22)
    label(frame, nil, 20, -155):SetText("Quantity")
    quantity = View.EditBox(frame, 83, -148, 60, 24)
    quantity:SetMaxLetters(6)
    quantity:SetScript("OnEnterPressed", quantity.ClearFocus)
    estimate = label(frame, nil, 158, -155)
    quantity:SetScript("OnTextChanged", updateEstimate)
    for i, descriptor in ipairs(ranges) do
        buttons[i] = button(frame, descriptor[1], 20 + (i - 1) * 54, -177, 50, function() range = i; draw() end)
    end
    localButton = button(frame, "Local", 247, -177, 66, function()
        FMWSettings.localHistoryView = true
        draw()
    end)
    companionButton = button(frame, "Companion", 318, -177, 100, function()
        FMWSettings.localHistoryView = false
        draw()
    end)
    source = label(frame, nil, 438, -184)
    stats = label(frame, nil, 20, -216)
    plot = CreateFrame("Frame", nil, frame)
    plot:SetPoint("TOPLEFT", 124, -244)
    plot:SetSize(width, height)
    plot:EnableMouse(true)
    local backdrop = plot:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints()
    backdrop:SetColorTexture(.055, .075, .10, .95)
    for i = 1, 4 do
        local offset = -(i - 1) * height / 3
        local grid = plot:CreateTexture(nil, "BORDER")
        grid:SetPoint("TOPLEFT", 0, offset)
        grid:SetSize(width, 1)
        grid:SetColorTexture(.44, .53, .64, .25)
        labels[i] = label(frame, nil, 20, -244 + offset)
    end
    leftDate = label(plot, nil, 0, -height - 5)
    rightDate = label(plot, nil, 0, -height - 5, "TOPRIGHT")
    hover = label(frame, nil, 20, -392)
    empty = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    empty:SetPoint("CENTER")
    pointer = plot:CreateTexture(nil, "OVERLAY")
    pointer:SetSize(1, height)
    pointer:SetColorTexture(.75, .85, .94, .55)
    local elapsed = 0
    plot:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < .05 or #positions == 0 or not self:IsMouseOver() then return end
        elapsed = 0
        local x = GetCursorPosition() / self:GetEffectiveScale() - self:GetLeft()
        local nearest = positions[1]
        for i = 2, #positions do
            if math.abs(positions[i].x - x) < math.abs(nearest.x - x) then nearest = positions[i] end
        end
        hoverPoint(nearest)
    end)
    plot:SetScript("OnLeave", function() pointer:Hide(); hover:SetText(latestLabel) end)
end

function History.UpdateWatch()
    if frame and frame:IsShown() then
        local watched = actions.isWatched(item)
        watchButton:SetText(watched and "Watching" or "Watch")
        watchButton:SetEnabled(not watched)
    end
end

function History.Hide()
    if frame then frame:Hide() end
end

function History.Show(selected, callbacks, parent)
    liveText = nil
    market = P.Market()
    item, actions, range = selected, callbacks, 1
    if not frame then create() end
    if embedded ~= parent then
        embedded = parent
        frame:SetParent(parent or UIParent)
        frame:ClearAllPoints()
        if parent then
            frame:SetPoint("CENTER", parent, "CENTER")
            frame:SetFrameStrata(parent:GetFrameStrata())
            frame:SetFrameLevel(parent:GetFrameLevel() + 30)
        else
            frame:SetPoint("CENTER", 45, -10)
            frame:SetFrameStrata("DIALOG")
            frame:SetFrameLevel(100)
        end
    end
    title:SetText((item.name:gsub("|", "||")))
    quantity:SetText("1")
    frame:Show()
    History.UpdateWatch()
    updateLivePrice()
    draw()
end
