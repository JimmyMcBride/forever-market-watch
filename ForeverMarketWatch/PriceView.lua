local _, FMW = ...
local P, View = FMW.Pricing, {}
FMW.PriceView = View

-- Build controls lazily, once the optional UI has finished loading.
function View.Ellesmere()
    return type(EllesmereUI) == "table" and type(EllesmereUI.RegisterPlugin) == "function"
end

local pixel = "Interface\\Buttons\\WHITE8X8"
local backdrop = { bgFile = pixel, edgeFile = pixel, edgeSize = 1 }
local function skin(frame, r, g, b)
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(r, g, b, 1)
    frame:SetBackdropBorderColor(.28, .32, .38, 1)
end

function View.Button(parent, label, x, y, width, click)
    local eui = View.Ellesmere()
    local button = CreateFrame("Button", nil, parent, eui and "BackdropTemplate" or "UIPanelButtonTemplate")
    if eui then
        skin(button, .13, .15, .18)
        button:SetNormalFontObject("GameFontHighlightSmall")
        button:SetHighlightFontObject("GameFontHighlightSmall")
        button:SetDisabledFontObject("GameFontDisableSmall")
        local hover = button:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(.39, .62, .88, .18)
        button:SetScript("OnDisable", function(self) self:SetBackdropColor(.08, .1, .13, 1) end)
        button:SetScript("OnEnable", function(self) self:SetBackdropColor(.13, .15, .18, 1) end)
    end
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(label)
    button:SetScript("OnClick", click)
    return button
end

function View.EditBox(parent, x, y, width, height)
    local eui = View.Ellesmere()
    local box = CreateFrame("EditBox", nil, parent, eui and "BackdropTemplate" or "InputBoxTemplate")
    if eui then
        skin(box, .035, .045, .06)
        box:SetFontObject("GameFontHighlight")
        box:SetTextInsets(6, 6, 0, 0)
        box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(.39, .62, .88, 1) end)
        box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(.28, .32, .38, 1) end)
    end
    box:SetSize(width, height or 25)
    box:SetPoint("TOPLEFT", x, y)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

function View.Panel(name, parent)
    local classic = name and "BasicFrameTemplateWithInset" or "InsetFrameTemplate"
    if not View.Ellesmere() then return CreateFrame("Frame", name, parent, classic) end
    local panel = CreateFrame("Frame", name, parent, "BackdropTemplate")
    skin(panel, .065, .075, .09)
    if name then
        panel.TitleText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        panel.TitleText:SetPoint("TOP", 0, -8)
        local close = View.Button(panel, "x", 0, 0, 24, function() panel:Hide() end)
        close:ClearAllPoints()
        close:SetPoint("TOPRIGHT", -4, -4)
    end
    return panel
end

function View.Scroll(parent)
    if not View.Ellesmere() then return CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local bar = CreateFrame("Slider", nil, scroll, "BackdropTemplate")
    skin(bar, .04, .05, .065)
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 8, 0)
    bar:SetWidth(10)
    bar:SetOrientation("VERTICAL")
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(8, 32)
    thumb:SetColorTexture(.38, .52, .68, 1)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:Hide()
    bar:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value) end)
    scroll:SetScript("OnScrollRangeChanged", function(self, _, range)
        bar:SetMinMaxValues(0, range)
        bar:SetValue(self:GetVerticalScroll())
        bar:SetShown(range > 0)
    end)
    scroll:SetScript("OnVerticalScroll", function(_, offset) bar:SetValue(offset) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta) bar:SetValue(self:GetVerticalScroll() - delta * 26) end)
    return scroll
end

local sources = { scan = "Full scan", search = "Item search", snapshot = "Hourly snapshot" }
local function color(r, g, b)
    return { r / 255, g / 255, b / 255, text = ("|cff%02x%02x%02x"):format(r, g, b) }
end
local colors = { Fresh = color(85, 221, 136), Aging = color(255, 140, 26), Stale = color(255, 119, 119) }

function View.Age(stamp)
    local seconds = math.max(0, time() - stamp)
    if seconds < 60 then return "Just now" end
    if seconds < 3600 then return math.floor(seconds / 60) .. "m ago" end
    return string.format("%dh %02dm ago", math.floor(seconds / 3600), math.floor(seconds / 60) % 60)
end

function View.Status(q)
    local fields = {}
    if FMWSettings.showFreshness then fields[#fields+1] = colors[q.status].text .. q.status .. "|r" end
    if FMWSettings.showSource then fields[#fields+1] = q.summary and "AH summary" or sources[q.source] end
    fields[#fields+1] = View.Age(q.checked)
    if q.allVariants then fields[#fields+1] = "All variants" end
    return table.concat(fields, " · ")
end

function View.Price(q, format)
    if not q then return "Unknown" end
    if q.empty then return q.stale and "Previously empty" or "No listings" end
    return (q.stale and "Last known " or "") .. format(q.price)
end

function View.Supply(q, format)
    local parts = {}
    if q.empty then
        if q.lastPrice then return "Last known " .. format(q.lastPrice) end
        return ""
    end
    parts[1] = q.units and (q.units .. " at lowest") or "Quantity at lowest unknown"
    if q.nextPrice then parts[#parts+1] = "Next: " .. q.nextUnits .. " at " .. format(q.nextPrice) end
    if q.stackCost and q.stack > 1 then parts[#parts+1] = "Stack of " .. q.stack .. ": " .. format(q.stackCost) end
    if q.ownershipUnknown then parts[#parts+1] = "Ownership unknown" end
    return table.concat(parts, " · ")
end

function View.Warnings(q)
    local warnings = {}
    if q.gap then warnings[#warnings+1] = "Large price gap" end
    if q.limited then warnings[#warnings+1] = "Limited supply" end
    if q.stale then warnings[#warnings+1] = "Browse or scan again to refresh" end
    return table.concat(warnings, " · ")
end

function View.Tooltip(tooltip, q, format)
    if not q then return end
    tooltip:AddLine(View.Status(q), .78, .83, .90)
    local supply, warnings = View.Supply(q, format), View.Warnings(q)
    if supply ~= "" then tooltip:AddLine(supply, 1, 1, 1, true) end
    if warnings ~= "" then tooltip:AddLine(warnings, 1, .72, .24, true) end
end

function View.Indicator(dot, q)
    local tint = FMWSettings.showFreshness and q and colors[q.status]
    if not tint then return dot:Hide() end
    dot:SetVertexColor(tint[1], tint[2], tint[3])
    dot:Show()
end

function View.MarketInfo()
    local _, label = P.Market()
    local stamp, count = P.LastScan()
    local scan = stamp and ("Last scan " .. date("%b %d %H:%M", stamp) .. " · " .. count .. " items") or "No scan yet"
    local snapshot = P.SnapshotCompatible() and FMWData and FMWData.snapshot
    local age = snapshot and snapshot > 0 and View.Age(snapshot) or "Unavailable"
    return label .. " · " .. P.Count() .. " tracked", scan, "Snapshot: " .. age
end

-- Use the same controls in the standalone window and the auction house tab.
local function priceSettings(parent, text, button, editBox, changed)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    text(panel, 18, -79, 330):SetText("AUCTION HOUSE")
    text(panel, 407, -79, 330):SetText("PRICE PROTECTION")
    local function toggle(x, y, key, title)
        local control
        local function update()
            control:SetText(title .. (FMWSettings[key] and "  |cff55dd88On|r" or "  Off"))
        end
        control = button(panel, "", x, y, 350, function()
            FMWSettings[key] = not FMWSettings[key]
            if key == "passive" then FMW.LivePrice.CancelPassive() end
            update()
            changed()
        end)
        update()
    end
    toggle(18, -100, "autoScan", "Scan when opening the Auction House")
    toggle(18, -130, "passive", "Update prices while browsing")
    toggle(18, -160, "showFreshness", "Show freshness indicators")
    toggle(18, -190, "showSource", "Show price source in tooltips")
    toggle(407, -100, "showGap", "Show unusual price warnings")
    toggle(407, -130, "showLimited", "Show limited supply warnings")

    local function field(x, y, label, key)
        text(panel, x, y - 6, 238):SetText(label)
        local box = editBox(panel, x + 250, y, 93)
        box:SetMaxLetters(7)
        box:SetText(tostring(FMWSettings[key]))
        return box
    end
    local fresh = field(18, -229, "Fresh price duration (minutes)", "freshMinutes")
    local maximum = field(18, -261, "Maximum price age (hours)", "maxHours")
    local gap = field(407, -165, "Price gap threshold (multiple)", "gapThreshold")
    local note = text(panel, 148, -308, 595)
    button(panel, "Apply values", 18, -300, 117, function()
        local mins, hours, multiple = tonumber(fresh:GetText()), tonumber(maximum:GetText()), tonumber(gap:GetText())
        if not (mins and hours and multiple and mins > 0 and hours < math.huge and mins <= hours * 60
                and multiple > 1 and multiple < math.huge) then
            note:SetText("Enter positive durations with fresh ≤ maximum, and a gap above 1.")
            return
        end
        FMWSettings.freshMinutes, FMWSettings.maxHours, FMWSettings.gapThreshold = mins, hours, multiple
        note:SetText("Price settings saved.")
        changed()
    end)
    text(panel, 407, -208, 345):SetText("Warnings highlight thin supply and large price jumps. They never change the observed price.")
    text(panel, 18, -333, 340):SetText("MARKET INFORMATION")
    local market, scan, status = text(panel, 18, -355, 735), text(panel, 18, -375, 735), text(panel, 18, -395, 735)
    function panel:UpdateInfo()
        local info, last, snapshot = View.MarketInfo()
        market:SetText(info)
        scan:SetText(last .. " · " .. snapshot)
        local _, message = FMW.Scan.Status()
        status:SetText(message or "")
    end
    return panel
end

function View.Settings(parent, text, button, editBox, changed)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    local pages, buttons, active = {}, {}, nil
    local builders = { Prices = priceSettings, History = FMW.LocalHistory.Settings,
        Alerts = FMW.Alerts.Settings, ["Loot Advisor"] = FMW.Advisor.Settings, Companion = FMW.Companion.Settings }
    function panel:UpdateInfo()
        if active and active.UpdateInfo then active:UpdateInfo() end
    end
    function panel:Select(label)
        if active then active:Hide() end
        if not pages[label] then pages[label] = builders[label](panel, text, button, editBox, changed) end
        active = pages[label]
        active:Show()
        for name, tab in pairs(buttons) do tab:SetEnabled(name ~= label) end
        self:UpdateInfo()
    end
    for index, label in ipairs({"Prices", "History", "Alerts", "Loot Advisor", "Companion"}) do
        local name = label
        buttons[name] = button(panel, name, 16 + (index-1)*152, -421, 143, function() panel:Select(name) end)
    end
    panel:Select("Prices")
    return panel
end
