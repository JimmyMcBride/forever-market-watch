local _, FMW = ...
local P, Alerts = FMW.Pricing, {}
FMW.Alerts = Alerts

local watched, rules, first
local cooldown = 15 * 60

local function linkFor(item)
    return item.link or (FMWSettings.watchLinks and FMWSettings.watchLinks[item.id])
end

local function safeName(item)
    return (item.name:gsub("|", "||"))
end

function Alerts.SyncWatches(list)
    watched, first = {}, nil
    for _, item in ipairs(list.items) do
        if item.id then
            watched[item.id] = item
            first = first or item.id
        end
    end
    for id in pairs(rules) do
        if not watched[id] then rules[id] = nil end
    end
end

function Alerts.Init()
    FMWSettings.alerts = FMWSettings.alerts or {}
    rules = FMWSettings.alerts
end

-- Only local observations can trigger chat. Desktop alerts already cover
-- external snapshots. Unwatched rows take a single lookup during a full scan.
function Alerts.Check(key, q, market)
    local rule = rules and rules[q.id]
    if not rule or (q.source ~= "search" and q.source ~= "scan") then return end
    local item = watched[q.id]
    if not item or key ~= P.Key(q.id, linkFor(item)) then return end
    local current, _, verified = P.Market()
    if not verified or market ~= current then return end
    local now = time()
    if q.checked > now or now - q.checked > FMWSettings.maxHours * 3600 then return end
    -- A delayed scan can finish after a newer companion snapshot was loaded.
    local selected = P.Get(q.id, linkFor(item))
    if selected and selected.checked > q.checked then return end

    local state = rule.markets[market]
    if not state or state.key ~= key then
        state = { key = key }
        rule.markets[market] = state
    end
    if state.checked and q.checked < state.checked then return end
    local previous = state.price
    state.checked, state.price = q.checked, q.price
    -- An empty result is not a zero price. Seed silently on first observation
    -- and after an empty result, then notify only on crossing into a target.
    if not previous or not q.price then return end
    local side
    if rule.low and previous > rule.low and q.price <= rule.low then side = "low" end
    if rule.high and previous < rule.high and q.price >= rule.high then side = "high" end
    if not side or (state[side] and now - state[side] < cooldown) then return end
    state[side] = now
    print(("|cff55dd88Market Watch|r · %s · %s per unit, %s %s (%s)"):format(
        safeName(item), ForeverMarketWatchAPI.FormatCopper(q.price), side == "low" and "at or below" or "at or above",
        ForeverMarketWatchAPI.FormatCopper(rule[side]), q.source == "scan" and "full scan" or "item search"))
end

local function amount(fields)
    local total = 0
    for i, box in ipairs(fields) do
        local raw = box:GetText()
        if not raw:match("^%d*$") then return false end
        local value = tonumber(raw) or 0
        if i > 1 and value > 99 then return false end
        total = total * 100 + value
    end
    if total > 0 then return total end
end

function Alerts.Settings(parent, text, button, editBox)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    text(panel, 18, -80, 730):SetText("IN-GAME PRICE ALERTS")
    text(panel, 18, -109, 125):SetText("Watched item")
    local current, save, remove, selectItem
    local selector = button(panel, "", 160, -102, 350, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, menu)
            menu:SetScrollMode(260)
            local ids = {}
            for id in pairs(watched) do ids[#ids + 1] = id end
            table.sort(ids, function(a, b) return watched[a].name < watched[b].name end)
            for _, id in ipairs(ids) do
                local name = safeName(watched[id])
                menu:CreateButton(name .. (rules[id] and "  •" or ""), function() selectItem(id) end)
            end
        end)
    end)
    local status = text(panel, 525, -109, 230)
    local fields = {}
    for i, currency in ipairs({ "Gold", "Silver", "Copper" }) do
        text(panel, 160 + (i - 1) * 120, -147, 100):SetText(currency)
    end
    for i, name in ipairs({ "Buy at or below", "Sell at or above" }) do
        local y = -167 - (i - 1) * 36
        text(panel, 18, y - 6, 135):SetText(name)
        fields[i] = {}
        for column = 1, 3 do
            local box = editBox(panel, 160 + (column - 1) * 120, y, 100)
            box:SetMaxLetters(column == 1 and 8 or 2)
            box:SetScript("OnEnterPressed", box.ClearFocus)
            fields[i][column] = box
        end
    end
    text(panel, 525, -173, 220):SetText("Per unit. Leave a row blank to disable that direction.")
    local note = text(panel, 18, -277, 735)
    text(panel, 18, -315, 725):SetText("Alerts appear in chat when a local scan or item search crosses your target. The first price sets a baseline. Each direction can alert once per 15 minutes per item and market.")
    text(panel, 18, -354, 725):SetText("Thresholds apply across verified markets. Hourly companion snapshots never trigger chat alerts. Removing a watch also removes its alerts.")

    selectItem = function(id)
        current = id
        local rule = rules[id]
        selector:SetEnabled(id ~= nil)
        selector:SetText(id and safeName(watched[id]) or "No watched items with an item ID")
        save:SetEnabled(id ~= nil)
        remove:SetEnabled(rule ~= nil)
        note:SetText(id and "" or "Add an item from the watchlist or use /fmw add with an item link.")
        for row, direction in ipairs({ "low", "high" }) do
            local value = rule and rule[direction]
            for i, factor in ipairs({ 10000, 100, 1 }) do
                local box = fields[row][i]
                box:ClearFocus()
                box:SetEnabled(id ~= nil)
                local part = value and math.floor(value / factor)
                box:SetText(part and tostring(i == 1 and part or part % 100) or "")
            end
        end
    end

    save = button(panel, "Save alert", 160, -240, 130, function()
        local low, high = amount(fields[1]), amount(fields[2])
        if low == false or high == false then
            return note:SetText("Use whole numbers. Silver and copper must be between 0 and 99.")
        end
        if not low and not high then return note:SetText("Enter a positive threshold or choose Remove alert.") end
        if low and high and low >= high then return note:SetText("Buy threshold must be lower than sell threshold.") end
        local item = watched[current]
        local link = linkFor(item)
        local q = P.Get(current, link)
        rules[current] = { low = low, high = high, markets = {} }
        if q then Alerts.Check(P.Key(current, link), q, P.Market()) end
        selectItem(current)
        panel:UpdateInfo()
        note:SetText("Alert saved for " .. safeName(item) .. ".")
    end)
    remove = button(panel, "Remove alert", 300, -240, 135, function()
        rules[current] = nil
        selectItem(current)
        panel:UpdateInfo()
        note:SetText("Alert removed.")
    end)
    function panel:UpdateInfo()
        if not current or not watched[current] then selectItem(first) end
        local market, _, verified = P.Market()
        local rule = rules[current]
        local state = rule and rule.markets[market]
        status:SetText(not rule and "Off" or not verified and "Waiting for verified market"
            or state and state.price and "Monitoring" or "Waiting for local price")
    end
    return panel
end
