local addonName, FMW = ...
local P, View = FMW.Pricing, FMW.PriceView

local function coin(n)
    if not n then return "--" end
    n = math.floor(n + 0.5)
    return string.format("%dg %02ds %02dc", math.floor(n/10000), math.floor(n/100)%100, n%100)
end
local function tooltipCoin(n)
    if n == nil then return "--" end
    local amount = math.floor(n + 0.5)
    local format = amount == 0 and MoneyFormatterPresets.CompactWithZero or GameTooltipMoneyFormat
    return MoneyFormatterUtil.FormatMoney(amount, format)
end
local function pct(n)
    if not n then return "--" end
    local color = n >= 0 and "|cff55dd88" or "|cffff7777"
    return color .. string.format("%+.1f%%", n) .. "|r"
end
local supplyColors = {
    { days = 1, color = "|cff55dd88", label = "Up to 1 day of supply" },
    { days = 2, color = "|cffffdb55", label = "Over 1 to 2 days" },
    { days = 4, color = "|cffffa24d", label = "Over 2 to 4 days" },
    { days = math.huge, color = "|cffff7777", label = "Over 4 days or zero estimated sales" },
}
local unknownSupply = "|cffaaaaaa"

local function supplyDays(item)
    local listed, sold = item.listed, item.vol24
    if type(listed) == "number" and listed > 0 and type(sold) == "number" and sold >= 0 then
        return sold == 0 and math.huge or listed / sold
    end
end

local function listedSold(item)
    if not item then return unknownSupply .. "--|r" end
    local days = supplyDays(item)
    local color = unknownSupply
    if days then
        for _, band in ipairs(supplyColors) do
            if days <= band.days then
                color = band.color
                break
            end
        end
    end
    return color .. tostring(item.listed or "--") .. " / " .. tostring(item.vol24 or "--") .. "|r"
end

local function age()
    if not P.SnapshotCompatible() or not FMWData or not FMWData.snapshot or FMWData.snapshot <= 0 then return "No matching snapshot" end
    local mins = math.max(0, math.floor((time()-FMWData.snapshot)/60))
    return string.format("%dh %02dm old%s", math.floor(mins/60), mins%60, time() - FMWData.snapshot > FMWSettings.maxHours * 3600 and " |cffff7777(STALE)|r" or "")
end
local function settings()
    FMWSettings = FMWSettings or {}
    if FMWSettings.tooltips == nil then FMWSettings.tooltips = true end
    return FMWSettings
end
local function secret(v) return issecretvalue and issecretvalue(v) end
local pages, itemTooltips = {}, {}
local pageOrder = {}
local openPage, mountPage

ForeverMarketWatchAPI = {
    version = 1,
    Pricing = FMW.PricingAPI,
    FormatCopper = function(value)
        if value and value < 0 then return "-" .. coin(-value) end
        return coin(value)
    end,
    GetMarketSnapshot = function()
        local matches, reason = P.SnapshotCompatible()
        if not matches then return nil, reason or "Snapshot does not match this market." end
        if not FMWData or not FMWData.snapshot or FMWData.snapshot <= 0 then
            return nil, "No Market Watch snapshot. Run the desktop sync and reload."
        end
        return FMWData
    end,
    RegisterPage = function(key, label, builder)
        if pages[key] or key == "vendor" or key == "watch" or key == "farm" or key == "settings" or key == "companion" then return false end
        local entry = { key = key, label = label, builder = builder }
        pages[key] = entry
        pageOrder[#pageOrder + 1] = entry
        entry.index = #pageOrder
        if mountPage then mountPage(entry) end
        return true
    end,
    OpenPage = function(key)
        if pages[key] and openPage then openPage(key); return true end
        return false
    end,
    RegisterItemTooltip = function(key, callback)
        itemTooltips[key] = callback
    end,
}

local function stackCount(info, data)
    if info.getterName == "GetBagItem" and info.getterArgs then
        local bag, slot = unpack(info.getterArgs)
        if not secret(bag) and not secret(slot) and type(bag) == "number" and type(slot) == "number" then
            local stack = C_Container.GetContainerItemInfo(bag, slot)
            if stack and not secret(stack.itemID) and stack.itemID == data.id then return stack.stackCount end
        end
    end

    local guid = data.guid
    if not secret(guid) and type(guid) == "string" then
        local location = C_Item.GetItemLocation(guid)
        if location and C_Item.DoesItemExist(location) then return C_Item.GetStackCount(location) end
    end
end

local function addSellPrice(tooltip, line)
    if not settings().tooltips or tooltip.isShopping or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
    local total, maxPrice = line.price, line.maxPrice
    if secret(total) or type(total) ~= "number" or total <= 0 or secret(maxPrice) or (maxPrice and maxPrice > 0) then return end

    local info = tooltip.GetProcessingTooltipInfo and tooltip:GetProcessingTooltipInfo()
    local data = info and info.tooltipData
    local id = data and data.id
    if secret(id) or type(id) ~= "number" then return end
    local count = stackCount(info, data)
    if secret(count) or type(count) ~= "number" or count <= 1 then return end
    local _, _, _, _, _, _, _, _, _, _, each = C_Item.GetItemInfo(id)
    if secret(each) or type(each) ~= "number" or each * count ~= total then return end

    GameTooltip_AddHighlightLine(tooltip, string.format("%s: %s / %s", SELL_PRICE, tooltipCoin(each), tooltipCoin(total)))
    return true
end

local rendered = setmetatable({}, { __mode = "k" })
local function addTooltip(tooltip, data)
    if not FMWPrices or not settings().tooltips or not data then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    local id = data.id
    if secret(id) or type(id) ~= "number" then return end
    local link = data.hyperlink
    if secret(link) then return end
    if not link and tooltip.GetItem then
        local _, current = tooltip:GetItem()
        if not secret(current) then link = current end
    end
    local q = P.Get(id, link)
    local exact = P.Key(id, link) ~= id
    local item = not exact and P.SnapshotCompatible() and FMWData and FMWData.items[id]
    local broad = exact and not q and P.Get(id)
    if not q and not item and not broad then return end
    local _, label = P.Market()
    tooltip:AddLine(" ")
    tooltip:AddLine("Forever Market Watch |cffbbbbbb" .. label .. "|r", .35,.8,1)
    tooltip:AddDoubleLine(exact and "Exact variant" or "Lowest ask (each)", View.Price(q, tooltipCoin), 1,1,1, 1,.82,.3)
    if broad then tooltip:AddDoubleLine("All variants", View.Price(broad, tooltipCoin)) end
    View.Tooltip(tooltip, q or broad, tooltipCoin)
    if item then
        tooltip:AddLine("Hourly snapshot · " .. age(), .65,.65,.65)
        if item.median then tooltip:AddDoubleLine("Listing median (each)", tooltipCoin(item.median), 1,1,1, 1,.82,.3) end
        if item.change24 or item.change7 then
            tooltip:AddDoubleLine("24h / 7d ask change", pct(item.change24).." / "..pct(item.change7))
        end
        if item.listed or item.vol24 then tooltip:AddDoubleLine("Listed / inferred 24h sales", listedSold(item)) end
    end
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if not data or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
        local last = rendered[tooltip]
        local count = tooltip.NumLines and tooltip:NumLines()
        if last and last.data == data and count and count >= last.count then return end
        addTooltip(tooltip, data)
        for _, callback in pairs(itemTooltips) do callback(tooltip, data) end
        if count then rendered[tooltip] = { data = data, count = tooltip:NumLines() } end
    end)
    if Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice then
        TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, addSellPrice)
    end
end
local panel, scroll, content, rows, query, groupName, createGroup, summary, marketStatus
local window, auctionHost, tooltipButton, scanButton, settingsPanel, scanStatus, progress
local pricesChanged, updateScan, hoveredPrice
local watchlist, catalog, group, groupPage, page = nil, nil, nil, 1, 1
local mode, lines, controls, tabs = "watch", {}, {}, {}
local used, pageSize, tabsPerPage = 0, 30, 3
local fallback = { items = {}, farms = {} }
local groupItem
local refresh
local sortColumns = {
    { key = "name", label = "Item / price history", x = 16, width = 196 },
    { key = "ask", label = "Lowest ask", x = 217, width = 109 },
    { key = "change24", label = "24h change", x = 335, width = 75, value = function(quote) return quote.change24 end,
        descending = true },
    { key = "supply", label = "Listed / sold", x = 411, width = 84, value = supplyDays },
}
local sortColumn, sortDescending = sortColumns[1], false
local sortLabels = {}

local function text(parent, x, y, width)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    return label
end

local button = FMW.PriceView.Button

local editBox = View.EditBox

local function safeText(value)
    return (value:gsub("|", "||"))
end

local function saveList()
    catalog = nil
    FMWWatchlist = FMW.Watchlist.Encode(watchlist)
    FMW.LocalHistory.WatchesChanged()
    FMW.Alerts.SyncWatches(watchlist)
end

local function addWatch(item, target)
    FMW.Watchlist.Add(watchlist, item, target)
    -- One watch per base ID. A second group must retain the original variant.
    item = watchlist.items[FMW.Watchlist.Find(watchlist, FMW.Watchlist.Key(item))]
    if item.link and P.Key(item.id, item.link) ~= item.id then
        FMWSettings.watchLinks = FMWSettings.watchLinks or {}
        FMWSettings.watchLinks[item.id] = item.link
    end
end

local function watchItem(item, target)
    addWatch(item, target)
    saveList()
    refresh()
    FMW.History.UpdateWatch()
end

local function isWatched(item)
    return FMW.Watchlist.Find(watchlist, FMW.Watchlist.Key(item)) ~= nil
end

local function removeWatch(item, target)
    FMW.Watchlist.Remove(watchlist, FMW.Watchlist.Key(item), target)
    if not target and item.id and FMWSettings.watchLinks then FMWSettings.watchLinks[item.id] = nil end
    saveList()
    refresh()
    FMW.History.UpdateWatch()
end

local function chooseRemoval(item, target)
    local which = "FOREVER_MARKET_WATCH_REMOVE"
    StaticPopupDialogs[which] = StaticPopupDialogs[which] or {
        text = "Remove %s from %s only, or stop watching it in all groups?",
        button1 = "Group Only", button2 = "Stop Watching", button3 = CANCEL,
        selectCallbackByIndex = true, timeout = 0, whileDead = true, hideOnEscape = true,
        OnButton1 = function(_, data) removeWatch(data.item, data.group) end,
        OnButton2 = function(_, data) removeWatch(data.item) end,
        OnButton3 = function(dialog) dialog:Hide() end,
    }
    StaticPopup_Show(which, safeText(item.name), safeText(target.name), { item = item, group = target })
end

local function beginGroup(item)
    groupItem = item
    FMW.History.Hide()
    groupName:SetText("")
    groupName:Show(); createGroup:Show(); groupName:SetFocus()
end

local function groupMenu(owner, item)
    local key = FMW.Watchlist.Key(item)
    MenuUtil.CreateContextMenu(owner, function(_, menu)
        menu:SetScrollMode(255)
        menu:CreateTitle("Add to group")
        for _, target in ipairs(watchlist.groups) do
            local choice = menu:CreateButton(safeText(target.name), function() watchItem(item, target) end)
            choice:SetEnabled(not target.members[key])
        end
        menu:CreateButton("New group", function() beginGroup(item) end)
    end)
end

local function itemFromLink(value)
    local digits = value:match("|Hitem:(%d+)")
    if not digits then return end
    local id = tonumber(digits)
    if id < 1 or id > 2147483647 then return end
    local data = FMWData or fallback
    local quote = data.items[id]
    local link = value:match("|H(item:[^|]+)|h")
    local name = value:match("|h%[([^%]]+)%]|h") or (quote and quote.name)
        or (data.catalog and data.catalog[id]) or "Item " .. id
    return { id = id, name = name, link = link }
end

local function selectGroup(index)
    group, page = watchlist.groups[index], 1
    if query:GetText() ~= "" then query:SetText("") else refresh() end
end

local function selectMode(which)
    mode = which
    FMW.History.Hide()
    refresh()
end

local function toggleTooltips()
    local preferences = settings()
    preferences.tooltips = not preferences.tooltips
    local status = preferences.tooltips and "on" or "off"
    if tooltipButton then tooltipButton:SetText("Tooltips " .. status) end
    return status
end

local function line(text, color)
    used=used+1
    local i=used
    local f=lines[i] or content:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    f:Show()
    f:SetPoint("TOPLEFT",content,"TOPLEFT",4,-(i-1)*24)
    f:SetWidth(680); f:SetJustifyH("LEFT"); f:SetText(text)
    f:SetTextColor(unpack(color or {1,1,1}))
    lines[i]=f
end

local function resultItems(data)
    local value = strtrim(query:GetText())
    if value == "" then
        local items = {}
        for _, item in ipairs(watchlist.items) do
            if not group or group.members[FMW.Watchlist.Key(item)] then items[#items + 1] = item end
        end
        return items, false
    end
    local link = itemFromLink(value)
    if link then return { link }, true end
    if not catalog then
        -- A snapshot may have a price but only an "Item <id>" placeholder.
        -- Keep one searchable row per ID without changing the source quotes.
        catalog = {}
        local function include(id, name)
            local existing = catalog[id]
            if existing and existing.name ~= "Item " .. id then return end
            catalog[id] = { id = id, name = name or "Item " .. id }
        end
        for id, quote in pairs(data.items) do include(id, quote.name) end
        for id, name in pairs(data.catalog or {}) do include(id, name) end
        if data ~= fallback and FMWMarketHistory and FMWMarketHistory.market == "US Normal Alliance" then
            for id in pairs(FMWMarketHistory.daily or {}) do include(id) end
        end
        for _, id, name in P.Items() do include(id, name) end
        for _, item in ipairs(watchlist.items) do
            if item.id then include(item.id, item.name) end
        end
    end
    local matches, needle = {}, value:lower()
    local exactID = tonumber(value:match("^#?(%d+)$"))
    for id, item in pairs(catalog) do
        if id == exactID or item.name:lower():find(needle, 1, true) then matches[#matches + 1] = item end
    end
    return matches, true
end

local function sortItems(items, data)
    local names, values = {}, {}
    local metric = sortColumn.value
    for _, item in ipairs(items) do
        names[item] = item.name:lower()
        local quote = item.id and data.items[item.id]
        if sortColumn.key == "ask" then
            local current = item.id and P.Get(item.id, item.link)
            values[item] = current and current.price
        elseif metric then
            if quote then values[item] = metric(quote) end
        else
            values[item] = names[item]
        end
    end
    table.sort(items, function(a, b)
        local left, right = values[a], values[b]
        if left ~= right then
            if left == nil then return false end
            if right == nil then return true end
            if sortDescending then return left > right end
            return left < right
        end
        if names[a] ~= names[b] then return names[a] < names[b] end
        return (a.id or 0) < (b.id or 0)
    end)
end

local function watchRow(index)
    if rows[index] then return rows[index] end
    local y = -(index - 1) * 25
    local history = CreateFrame("Button", nil, content)
    history:SetPoint("TOPLEFT", 4, y)
    history:SetSize(196, 24)
    local priceArea = CreateFrame("Button", nil, content)
    priceArea:SetPoint("TOPLEFT", 205, y)
    priceArea:SetSize(115, 24)
    local row = {
        history = history,
        priceArea = priceArea,
        indicator = priceArea:CreateTexture(nil, "ARTWORK"),
        name = text(history, 0, -5, 196),
        ask = text(priceArea, 13, -5, 101),
        change = text(content, 323, y - 5, 73),
        supply = text(content, 399, y - 5, 82),
        addGroup = button(content, "Add to group", 483, y, 109),
        action = button(content, "", 597, y, 118),
    }
    row.indicator:SetTexture("Interface\\Common\\CommonMaskCircle")
    row.indicator:SetSize(8, 8)
    row.indicator:SetPoint("RIGHT", row.ask, "LEFT", -4, 0)
    row.name:SetWordWrap(false)
    row.name:SetTextColor(.55, .80, 1)
    rows[index] = row
    return row
end

local function updateWatch(data)
    local watch = FMW.Watchlist
    local external = data.snapshot and data.snapshot > 0 or false
    if not external and sortColumn.value then sortColumn, sortDescending = sortColumns[1], false end
    controls.supply:SetShown(external)
    controls.change24:SetShown(external)
    for _, column in ipairs(sortColumns) do
        local active = column == sortColumn
        local label = sortLabels[column]
        label.arrow:SetShown(active)
        if active then label.arrow:SetRotation(sortDescending and 0 or math.pi) end
        if active then label:SetTextColor(.55,.8,1) else label:SetTextColor(.75,.81,.89) end
    end
    local start = (groupPage - 1) * tabsPerPage
    for i, tab in ipairs(tabs) do
        local entry = watchlist.groups[start+i]
        tab:SetShown(entry ~= nil)
        if entry then
            tab:SetText(safeText(entry.name))
            tab:SetEnabled(entry ~= group)
        end
    end
    controls.all:SetEnabled(group ~= nil)
    controls.tabPrev:SetEnabled(groupPage > 1)
    controls.tabNext:SetEnabled(start + tabsPerPage < #watchlist.groups)

    local items, search = resultItems(data)
    sortItems(items, data)
    local pages = math.max(1, math.ceil(#items / pageSize))
    page = math.min(page, pages)
    controls.prev:SetEnabled(page > 1)
    controls.next:SetEnabled(page < pages)
    summary:SetText(string.format("%d %s · Page %d of %d", #items, search and "matches" or "watched", page, pages))
    local first = (page - 1) * pageSize + 1
    for index = first, math.min(first + pageSize - 1, #items) do
        local item = items[index]
        local key = watch.Key(item)
        local q = item.id and P.Get(item.id, item.link)
        local price = item.id and P.Key(item.id, item.link) == item.id and data.items[item.id]
        local row = watchRow(index - first + 1)
        row.name:SetText(safeText(item.name))
        if search and item.id then row.name:SetText(safeText(item.name) .. " |cff9da7b3#" .. item.id .. "|r") end
        local function openHistory()
            FMW.History.Show(item, { watch = watchItem, group = groupMenu, isWatched = isWatched, format = tooltipCoin },
                auctionHost and panel)
        end
        row.history:SetScript("OnClick", openHistory)
        row.ask:SetText(View.Price(q, tooltipCoin))
        row.priceArea:SetScript("OnClick", openHistory)
        row.priceArea:SetScript("OnEnter", function(owner)
            hoveredPrice = owner
            local current = item.id and P.Get(item.id, item.link)
            GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
            GameTooltip:SetText(safeText(item.name))
            GameTooltip:AddLine(View.Price(current, tooltipCoin))
            View.Tooltip(GameTooltip, current, tooltipCoin)
            GameTooltip:Show()
        end)
        row.priceArea:SetScript("OnLeave", function() hoveredPrice = nil; GameTooltip:Hide() end)
        row.change:SetText(price and pct(price.change24) or "--")
        row.supply:SetText(listedSold(price))
        local watched = isWatched(item)
        local present = (group and group.members[key] == true) or (not group and watched)
        row.action:SetText(present and (group and "Remove" or "Stop Watching") or "Add")
        row.action:SetScript("OnClick", function()
            if present then
                if group then chooseRemoval(item, group) else removeWatch(item) end
            else
                watchItem(item, group)
            end
        end)
        for _, field in pairs(row) do field:Show() end
        View.Indicator(row.indicator, q)
        row.change:SetShown(external and price and price.change24 ~= nil or false)
        row.supply:SetShown(external and price and (price.listed ~= nil or price.vol24 ~= nil) or false)
        local grouped = false
        for _, target in ipairs(watchlist.groups) do
            if target.members[key] then grouped = true; break end
        end
        row.addGroup:SetShown(not group and watched and not grouped)
        row.addGroup:SetScript("OnClick", function(owner) groupMenu(owner, item) end)
    end
    if #items == 0 then
        line(search and "No matches. Paste a WoW item link to add an item directly."
            or "Search by name or paste an item link to add items here.")
    end
    return math.min(pageSize, math.max(0, #items - first + 1))
end

local vendorView
local function makeVendorView()
    local root = CreateFrame("Frame", nil, panel)
    root:SetPoint("TOPLEFT", 12, -64)
    root:SetSize(758, 380)
    local status = text(root, 4, -7, 620)
    text(root, 4, -29, 748):SetText("Estimated per item. Click a name to check live prices. Verify variant and stack cost before buying.")
    local columns = {
        {"Item", 4, 204}, {"Buyout", 214, 110}, {"Vendor", 330, 110},
        {"Profit", 446, 110}, {"At ask", 562, 65}, {"Price age", 635, 110},
    }
    for _, col in ipairs(columns) do text(root, col[2], -57, col[3]):SetText(col[1]) end
    local rows, deals, current = {}, {}, 1
    local render, start
    local prev = button(root, "Previous", 552, -351, 90, function() current = current - 1; render() end)
    local nextPage = button(root, "Next", 652, -351, 90, function() current = current + 1; render() end)
    button(root, "Recheck", 652, 0, 90, function() start() end)
    root.scan = text(root, 4, -358, 540)
    for i = 1, 10 do
        local row = CreateFrame("Button", nil, root)
        row:SetPoint("TOPLEFT", 0, -74 - (i-1)*27)
        row:SetSize(748, 26)
        row.cells = {}
        for j, col in ipairs(columns) do
            row.cells[j] = text(row, col[2], -6, col[3])
            row.cells[j]:SetWordWrap(false)
        end
        row.cells[1]:SetTextColor(.55, .80, 1)
        row.cells[4]:SetTextColor(.33, .87, .53)
        row:SetScript("OnClick", function()
            FMW.History.Show(row.item, { watch = watchItem, group = groupMenu, isWatched = isWatched, format = tooltipCoin },
                auctionHost and panel)
        end)
        rows[i] = row
    end

    local missing
    render = function()
        local count = math.max(1, math.ceil(#deals / #rows))
        current = math.min(current, count)
        prev:SetEnabled(current > 1)
        nextPage:SetEnabled(current < count)
        local message = #deals == 0 and "No deals found. Use Scan AH for current prices."
            or ("%d vendor deals · Page %d of %d"):format(#deals, current, count)
        if missing > 0 then message = message .. " · " .. missing .. " uncached items skipped" end
        status:SetText(message)
        for i, row in ipairs(rows) do
            local item = deals[(current-1)*#rows+i]
            row:SetShown(item ~= nil)
            if item then
                row.item = item
                local cells = row.cells
                cells[1]:SetText(safeText(item.name))
                cells[2]:SetText(item.ask % 1 == 0 and tooltipCoin(item.ask) or ("%.2fc"):format(item.ask))
                cells[3]:SetText(tooltipCoin(item.vendor))
                cells[4]:SetText(item.profit % 1 == 0 and tooltipCoin(item.profit) or ("%.2fc"):format(item.profit))
                cells[5]:SetText(tostring(item.units or "--"))
                cells[6]:SetText(math.floor((time()-item.checked)/60) .. "m")
            end
        end
    end

    start = function()
        query:ClearFocus()
        current, deals, missing = 1, {}, 0
        prev:SetEnabled(false)
        nextPage:SetEnabled(false)
        for _, row in ipairs(rows) do row:Hide() end
        local ids, seen = {}, {}
        for id in P.Items() do ids[#ids+1] = id; seen[id] = true end
        if P.SnapshotCompatible() and FMWData then
            for id in pairs(FMWData.items) do
                if not seen[id] then ids[#ids+1] = id end
            end
        end
        -- Limit item cache lookups per frame and retry cold entries once.
        local index, retry, delay = 1, {}, 0
        status:SetText("Checking vendor prices…")
        root:SetScript("OnUpdate", function(_, elapsed)
            delay = delay - elapsed
            if delay > 0 then return end
            for i = index, math.min(index+39, #ids) do
                local id = ids[i]
                local q = P.Get(id)
                if q and not q.stale and q.price and q.price > 0 then
                    local name, _, _, _, _, _, _, _, _, _, sell = C_Item.GetItemInfo(id)
                    if secret(name) or not name then
                        if retry then retry[#retry+1] = id else missing = missing + 1 end
                    elseif not secret(sell) and type(sell) == "number" and sell > q.price then
                        deals[#deals+1] = {id=id, name=name, ask=q.price, vendor=sell,
                            profit=sell-q.price, units=q.units, checked=q.checked}
                    end
                end
            end
            index = index + 40
            if index <= #ids then
                status:SetText(("Checking vendor prices… %d / %d"):format(index-1, #ids))
            elseif retry and #retry > 0 then
                ids, retry, index, delay = retry, nil, 1, 1
                status:SetText("Waiting for item data…")
            else
                root:SetScript("OnUpdate", nil)
                table.sort(deals, function(a,b)
                    if a.profit ~= b.profit then return a.profit > b.profit end
                    return a.id < b.id
                end)
                render()
            end
        end)
    end
    function root:UpdateAge()
        if self:GetScript("OnUpdate") then return end
        local now = time()
        for i = #deals, 1, -1 do
            if now - deals[i].checked > FMWSettings.maxHours * 3600 then table.remove(deals, i) end
        end
        render()
    end
    root.Start = start
    return root
end

function FMW.FitMarketPanel()
    if not panel then return end
    local wide = pages[mode] and mode ~= "transactions"
    local width, height = wide and 1100 or 785, wide and 560 or 455
    panel:SetSize(width, height)
    if auctionHost then
        local availableWidth, availableHeight = auctionHost:GetSize()
        if availableWidth > 0 and availableHeight > 0 then
            panel:SetScale(math.min(1, availableWidth / width, availableHeight / height))
        end
    else
        panel:SetScale(1)
        window:SetSize(width, height)
    end
end

refresh = function(preserve)
    for _,f in ipairs(lines) do f:Hide(); f:SetText(nil); f:ClearAllPoints() end
    for _,row in ipairs(rows) do for _,field in pairs(row) do field:Hide() end end
    used=0
    local d = P.SnapshotCompatible() and FMWData or fallback
    local watchMode = mode == "watch"
    local extension = pages[mode]
    for _, control in pairs(controls) do control:SetShown(watchMode) end
    for _, tab in ipairs(tabs) do tab:Hide() end
    if not preserve then groupName:Hide(); createGroup:Hide() end
    settingsPanel:SetShown(mode == "settings")
    if mode == "vendor" and not vendorView then vendorView = makeVendorView() end
    if vendorView then vendorView:SetShown(mode == "vendor") end
    updateScan()
    local watchRows = 0
    for _, entry in pairs(pages) do
        if entry.frame then entry.frame:SetShown(entry == extension) end
    end
    scroll:SetShown(not extension and mode ~= "settings" and mode ~= "vendor")
    FMW.FitMarketPanel()
    if mode == "settings" then return end
    if mode == "vendor" then vendorView.Start(); return end
    if extension then
        if not extension.frame then
            extension.frame = CreateFrame("Frame", nil, panel)
            extension.frame:SetPoint("TOPLEFT", 12, -64)
            extension.frame:SetPoint("BOTTOMRIGHT", -12, 12)
            extension.builder(extension.frame)
        end
        extension.frame:Show()
        return
    elseif watchMode then
        scroll:SetPoint("TOPLEFT", 12, -148)
        scroll:SetPoint("BOTTOMRIGHT", -31, 72)
        watchRows = updateWatch(d)
    elseif not FMW.Companion.HasSnapshot() then
        scroll:SetPoint("TOPLEFT", 12, -68)
        scroll:SetPoint("BOTTOMRIGHT", -31, 12)
        line("Farming estimates need a matching hourly snapshot. See Price settings → Companion.")
    else
        scroll:SetPoint("TOPLEFT", 12, -68)
        scroll:SetPoint("BOTTOMRIGHT", -31, 12)
        line("Projected net gold/hour (95% AH proceeds + vendor gold; sales not guaranteed)",{.7,.7,.7})
        line("Hourly snapshot · " .. age() .. " · Only fully priced farms are ranked.",{.7,.7,.7})
        if d.snapshot and d.snapshot > 0 and time() - d.snapshot > FMWSettings.maxHours * 3600 then
            line("Snapshot expired. Refresh companion data and reload before comparing farms.")
            d = fallback
        end
        for _,farm in ipairs(d.farms or {}) do
            line(string.format("%s   %s%s",farm.name,coin(farm.net),farm.partial and " (partial; unranked)" or ""))
            if farm.note then line("   "..farm.note,{.7,.7,.7}) end
        end
        if #(d.farms or {})==0 then line("Add measured yields/hour to farms.json and run the companion.") end
        line("Data: auctionhouse.tk.gg / Blizzard Battle.net API",{.55,.55,.55})
    end
    content:SetHeight(math.max(1,watchRows*25+used*24+10))
    if not preserve then scroll:SetVerticalScroll(0) end
end

local function hideDetail()
    query:ClearFocus()
    groupName:ClearFocus()
    FMW.History.Hide()
end

function FMW.HideAuctionPanel()
    if not auctionHost or not panel then return end
    hideDetail()
    FMW.LivePrice.Cancel()
end

function FMW.ShowMarketPanel(host)
    if not panel then
        window = View.Panel("FMWPanel", UIParent)
        window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG")
        window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
        window:SetScript("OnDragStart", window.StartMoving)
        window:SetScript("OnDragStop", window.StopMovingOrSizing)
        if window.TitleText then window.TitleText:SetText("Forever Market Watch") end
        tinsert(UISpecialFrames, "FMWPanel")
        window:Hide()
        window:SetScript("OnHide", hideDetail)
        panel = CreateFrame("Frame", nil, window)
        button(panel, "Watchlist", 12, -32, 94, function() selectMode("watch") end)
        button(panel, "Farming", 112, -32, 87, function() selectMode("farm") end)
        scanButton = button(panel, "Scan AH", 431, -32, 94, function()
            if mode ~= "watch" and mode ~= "vendor" then selectMode("watch") end
            FMW.Scan.Start()
        end)
        button(panel, "Price settings", 531, -32, 116, function() settingsPanel:Select("Prices"); selectMode("settings") end)
        marketStatus = text(panel, 16, -387, 742)
        scanStatus = text(panel, 16, -403, 742)
        controls.marketStatus, controls.scanStatus = marketStatus, scanStatus
        progress = panel:CreateTexture(nil, "ARTWORK")
        progress:SetPoint("TOPLEFT", 16, -382)
        progress:SetColorTexture(.30, .81, .67, 1)
        progress:Hide()
        settingsPanel = View.Settings(panel, text, button, editBox, function()
            FMW.NotifyPrices("settings")
            pricesChanged()
        end)
        controls.companion = button(panel, "Forever Companion (optional)", 300, -415, 220, function()
            settingsPanel:Select("Companion")
            selectMode("settings")
        end)
        controls.dismiss = button(panel, "X", 522, -415, 28, function()
            FMWSettings.hideCompanionHint = true
            updateScan()
        end)
        local elapsed, lastMinute = 0, math.floor(time()/60)
        panel:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 1 then
                elapsed = 0
                local minute = math.floor(time()/60)
                if minute ~= lastMinute then
                    lastMinute = minute
                    pricesChanged(true)
                else
                    updateScan()
                end
            end
        end)
        tooltipButton = button(panel, settings().tooltips and "Tooltips on" or "Tooltips off", 655, -32, 104, toggleTooltips)
        mountPage = function(entry)
            button(panel, entry.label, 205 + (entry.index - 1) * 111, -32, 105, function() selectMode(entry.key) end)
        end
        for _, entry in ipairs(pageOrder) do mountPage(entry) end
        controls.all = button(panel,"All Watched",12,-64,107,function() selectGroup(0) end)
        for i = 1, tabsPerPage do
            tabs[i] = button(panel,"",124+(i-1)*145,-64,139,function() selectGroup((groupPage-1)*tabsPerPage+i) end)
        end
        controls.tabPrev = button(panel,"<",569,-64,30,function() groupPage=groupPage-1; refresh() end)
        controls.tabNext = button(panel,">",603,-64,30,function() groupPage=groupPage+1; refresh() end)
        controls.new = button(panel,"New group",651,-64,108,function() beginGroup(nil) end)
        controls.queryLabel = text(panel,16,-102,60); controls.queryLabel:SetText("Search")
        query = editBox(panel,75,-95,280)
        query:SetMaxLetters(255)
        query:SetScript("OnTextChanged",function() page=1; refresh() end)
        query:SetScript("OnEnterPressed",function(self)
            local item = itemFromLink(self:GetText())
            if item then watchItem(item, group); self:SetText("") end
            self:ClearFocus()
        end)
        local chat = ChatFrameUtil
        if chat and chat.InsertLink then
            hooksecurefunc(chat, "InsertLink", function(link)
                if panel:IsVisible() and mode == "watch" and query:HasFocus() and type(link) == "string"
                    and not secret(link) and itemFromLink(link) then
                    query:SetText(link)
                end
            end)
        end
        if HandleModifiedItemClick then
            local searchedSlot
            local function clearSearchSlot() searchedSlot = nil end
            hooksecurefunc("HandleModifiedItemClick", function(link, location)
                clearSearchSlot()
                if not query:IsVisible() or not IsShiftKeyDown() then return end
                if not location or not location.IsBagAndSlot or not location:IsBagAndSlot() then return end
                if type(link) ~= "string" or secret(link) then return end
                local item = itemFromLink(link)
                if not item then return end
                query:SetText(item.name)
                searchedSlot = location
                C_Timer.After(0, clearSearchSlot)
            end)
            -- Blizzard opens the split dialog after the modified-click hook returns.
            if StackSplitFrame and StackSplitFrame.OpenStackSplitFrame then
                hooksecurefunc(StackSplitFrame, "OpenStackSplitFrame", function(frame, _, owner)
                    if not searchedSlot or not owner or not owner.GetBagID then return end
                    if searchedSlot:IsEqualToBagAndSlot(owner:GetBagID(), owner:GetID()) then
                        clearSearchSlot()
                        frame:Hide()
                    end
                end)
            end
        end
        controls.query = query
        controls.hint = text(panel,362,-102,66); controls.hint:SetText("or link")
        controls.vendor = button(panel, "Vendor deals", 428, -95, 119, function() selectMode("vendor") end)
        groupName = editBox(panel,555,-95,125); groupName:SetMaxLetters(24)
        local function addGroup()
            local name = strtrim(groupName:GetText())
            if name == "" or name:lower() == "all watched" then
                print("Forever Market Watch: enter a group name other than All Watched.")
                return
            end
            for _, entry in ipairs(watchlist.groups) do
                if entry.name:lower() == name:lower() then
                    print("Forever Market Watch: a group with that name already exists.")
                    return
                end
            end
            local created = { name = name, members = {} }
            watchlist.groups[#watchlist.groups+1] = created
            if groupItem then
                addWatch(groupItem, created)
                groupItem = nil
            end
            groupPage = math.ceil(#watchlist.groups / tabsPerPage)
            saveList(); selectGroup(#watchlist.groups)
        end
        createGroup = button(panel,"Create",683,-95,76,addGroup)
        groupName:SetScript("OnEnterPressed",addGroup)
        groupName:SetScript("OnEscapePressed",function() groupItem = nil; groupName:Hide(); createGroup:Hide() end)
        local preferences = settings()
        for _, entry in ipairs(sortColumns) do
            local column = entry
            if preferences.watchSortColumn == column.key then
                sortColumn, sortDescending = column, preferences.watchSortDescending == true
            end
            local header = CreateFrame("Button", nil, panel)
            header:SetPoint("TOPLEFT", column.x, -128)
            header:SetSize(column.width, 16)
            local label = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            label:SetPoint("LEFT", 0, 0)
            label:SetText(column.label)
            label.arrow = header:CreateTexture(nil, "ARTWORK")
            label.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
            label.arrow:SetSize(12, 12)
            label.arrow:SetPoint("LEFT", label, "RIGHT", 1, 0)
            sortLabels[column] = label
            header:SetScript("OnClick", function()
                if sortColumn == column then
                    sortDescending = not sortDescending
                else
                    sortColumn, sortDescending = column, column.descending == true
                end
                preferences.watchSortColumn, preferences.watchSortDescending = column.key, sortDescending
                page = 1
                refresh()
            end)
            if column.key == "supply" then
                header:SetScript("OnEnter", function(owner)
                    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
                    GameTooltip:SetText("Listed / estimated sales")
                    GameTooltip:AddLine("Click to sort by days of supply.", 1, 1, 1)
                    GameTooltip:AddLine("Current listed units divided by estimated sales over the last 24 hours.", 1, 1, 1, true)
                    for _, band in ipairs(supplyColors) do GameTooltip:AddLine(band.color .. band.label .. "|r") end
                    GameTooltip:AddLine(unknownSupply .. "Supply or sales data unavailable|r")
                    GameTooltip:Show()
                end)
                header:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            controls[column.key] = header
        end
        summary = text(panel,16,-422,280); controls.summary = summary
        controls.reload = button(panel, "Reload UI", 447, -415, 108, FMW.Companion.Reload)
        controls.prev = button(panel,"Previous",565,-415,90,function() page=page-1; refresh() end)
        controls.next = button(panel,"Next",664,-415,90,function() page=page+1; refresh() end)
        scroll=View.Scroll(panel)
        content=CreateFrame("Frame",nil,scroll); content:SetSize(720,1); scroll:SetScrollChild(content)
        rows = {}
    end
    hideDetail()
    auctionHost = host
    panel:SetParent(host or window)
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", host or window, "CENTER")
    if host then window:Hide() else window:Show() end
    refresh()
end

local function show(which)
    mode = which
    if FMW.OpenAuctionTab and FMW.OpenAuctionTab() then return end
    FMW.ShowMarketPanel()
end
openPage = show
-- Keep the support line safe to share. Market labels can contain realm names.
local function diagnostics()
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    local interface = GetBuildInfo and select(4, GetBuildInfo())
    local _, _, verified = P.Market()
    local snapshot = "none"
    if FMWData and FMWData.snapshot and FMWData.snapshot > 0 then
        if not P.SnapshotCompatible() then snapshot = "incompatible"
        elseif time() - FMWData.snapshot > FMWSettings.maxHours * 3600 then snapshot = "stale"
        else snapshot = "loaded" end
    end
    local function flag(value) return value and "on" or "off" end
    return table.concat({
        "FMW " .. (type(version) == "string" and version:match("^%d+%.%d+%.%d+$") or "?"),
        "interface=" .. (type(interface) == "number" and interface or "?"),
        verified and "market=verified" or "market=session-only",
        "snapshot=" .. snapshot, "scan=" .. (FMW.Scan.Busy() and "busy" or "idle"),
        "auto=" .. flag(FMWSettings.autoScan), "browse=" .. flag(FMWSettings.passive),
        "history=" .. flag(FMWSettings.recordHistory), "tips=" .. flag(FMWSettings.tooltips),
        "Auctionator=" .. (Auctionator and "loaded" or "absent"),
    }, " ")
end

SLASH_FOREVERMARKETWATCH1="/fmw"
SlashCmdList.FOREVERMARKETWATCH=function(msg)
    local command, rest = strtrim(msg or ""):match("^(%S*)%s*(.*)$")
    msg=string.lower(command)
    if msg=="status" then print("Forever Market Watch: " .. table.concat({View.MarketInfo()}, " · "))
    elseif msg=="diagnostics" then print(diagnostics())
    elseif msg=="tooltip" then print("FMW tooltips: " .. toggleTooltips())
    elseif msg=="add" then
        local item = itemFromLink(rest)
        if not item then print("Usage: /fmw add [item link]"); return end
        show("watch")
        watchItem(item, group)
    elseif msg=="vendor" or msg=="farm" or msg=="settings" then
        show(msg)
        if msg == "settings" then settingsPanel:Select("Prices") end
    elseif msg=="companion" then
        show("settings")
        settingsPanel:Select("Companion")
    elseif pages[msg] then show(msg)
    elseif msg=="" or msg=="watch" then show("watch")
    else print("/fmw | /fmw settings | /fmw add [item link] | /fmw vendor | /fmw farm | /fmw status | /fmw diagnostics | /fmw tooltip") end
end

updateScan = function()
    if not panel or not panel:IsVisible() then return end
    local enabled, message, fraction = FMW.Scan.Status()
    scanButton:SetEnabled(enabled)
    progress:SetShown(mode == "watch" and fraction ~= nil)
    if fraction then progress:SetSize(math.max(1, fraction * 740), 3) end
    if mode == "settings" then settingsPanel:UpdateInfo() end
    if mode == "vendor" then vendorView.scan:SetText(message or "") end
    if mode ~= "watch" then return end
    local info, last, snapshot = View.MarketInfo()
    local companion = FMW.Companion.HasSnapshot()
    local discover = not companion and P.Count() == 0 and not FMWSettings.hideCompanionHint
    controls.companion:SetShown(discover)
    controls.dismiss:SetShown(discover)
    controls.reload:SetShown(not discover)
    controls.reload:SetEnabled(not FMW.Scan.Busy())
    if not companion and P.Count() == 0 then
        local here = AuctionHouseFrame and AuctionHouseFrame:IsShown()
        local hint = here and (FMWSettings.passive and "Choose Scan AH or browse an item to collect prices." or "Choose Scan AH or check an item manually.")
            or "Visit an auctioneer for prices. You can paste item links and set up groups now."
        marketStatus:SetText(info .. " · " .. hint)
    else
        marketStatus:SetText(info .. (companion and " · " .. snapshot or ""))
    end
    scanStatus:SetText(last .. " · " .. (message or ""))
end

pricesChanged = function(clockOnly)
    if not clockOnly then catalog = nil; FMW.NotifyPrices() end
    if panel and panel:IsVisible() then
        local owner = hoveredPrice
        if mode == "vendor" and clockOnly then
            vendorView:UpdateAge()
            updateScan()
        elseif mode == "watch" or mode == "farm" or mode == "vendor" then
            refresh(true)
        else
            updateScan()
        end
        if owner and owner:IsVisible() and (GameTooltip:IsOwned(owner) or (owner.IsMouseOver and owner:IsMouseOver())) then
            owner:GetScript("OnEnter")(owner)
        end
    end
    FMW.History.RefreshPrice()
    local rebuild = {}
    for tooltip in pairs(rendered) do
        if tooltip.RebuildFromTooltipInfo and (not tooltip.IsForbidden or not tooltip:IsForbidden()) and tooltip:IsVisible() then
            rebuild[#rebuild+1] = tooltip
        end
    end
    for _, tooltip in ipairs(rebuild) do
        rendered[tooltip] = nil
        tooltip:RebuildFromTooltipInfo()
    end
end

local lifecycle = CreateFrame("Frame")
lifecycle:RegisterEvent("ADDON_LOADED")
lifecycle:RegisterEvent("PLAYER_LOGIN")
lifecycle:RegisterEvent("PLAYER_ENTERING_WORLD")
lifecycle:RegisterEvent("ZONE_CHANGED_NEW_AREA")
lifecycle:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name ~= addonName then return end
        settings()
        P.Init()
        FMW.Companion.Init()
        watchlist = FMW.Watchlist.Load(FMWData or fallback, FMWWatchlist)
        for _, item in ipairs(watchlist.items) do
            item.link = FMWSettings.watchLinks and FMWSettings.watchLinks[item.id]
        end
        if #watchlist.items > 0 and (not FMWWatchlist or FMW.Watchlist.Decode(FMWWatchlist)) then
            FMWWatchlist = FMW.Watchlist.Encode(watchlist)
        end
        FMW.LocalHistory.Init()
        FMW.Alerts.Init()
        FMW.Alerts.SyncWatches(watchlist)
        FMW.NotifyPrices("ready")
        FMW.LivePrice.Attach(CreateFrame("Frame"), pricesChanged)
        FMW.Scan.Init(function(committed)
            if committed then pricesChanged() else updateScan() end
        end)
    elseif event == "PLAYER_LOGIN" then
        P.Init()
        FMW.NotifyPrices()
    else
        pricesChanged()
    end
end)
