local _, FMW = ...
local Transactions = FMW.Transactions
local formatMoney = ForeverMarketWatchAPI.FormatCopper
local pageSize = 10

local columns = {
    { "Recorded", 4, 97 }, { "Character", 104, 114 }, { "Type", 221, 60 },
    { "Item", 284, 188 }, { "Qty", 477, 36 }, { "Unit price", 516, 101 }, { "Paid / payout", 623, 121 },
}

local function text(parent, x, y, width, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

local button = FMW.PriceView.Button

local function safe(value)
    return (value:gsub("|", "||"))
end

local function mount(root)
    local currentPage, kind, character = 1
    local render
    text(root, 4, -11, 47):SetText("Item")
    local query = FMW.PriceView.EditBox(root, 50, -4, 186, 24)
    query:SetMaxLetters(100)
    query:SetScript("OnEnterPressed", query.ClearFocus)
    query:SetScript("OnTextChanged", function() currentPage = 1; render() end)

    local modes, filters = { { "All trades" }, { "Purchases", "buyer" }, { "Sales", "seller" } }, {}
    for index, mode in ipairs(modes) do
        filters[index] = button(root, mode[1], 251 + (index - 1) * 97, -4, 91, function()
            kind, currentPage = mode[2], 1
            render()
        end)
    end
    local characterButton = button(root, "All characters", 550, -4, 194, function(owner)
        local characters, names = Transactions.Characters(), {}
        for guid, info in pairs(characters) do names[#names + 1] = { guid = guid, name = info.name } end
        table.sort(names, function(a, b) return a.name < b.name end)
        MenuUtil.CreateContextMenu(owner, function(_, menu)
            menu:SetScrollMode(250)
            menu:CreateButton("All characters", function() character, currentPage = nil, 1; render() end)
            for _, info in ipairs(names) do
                menu:CreateButton(safe(info.name), function() character, currentPage = info.guid, 1; render() end)
            end
        end)
    end)

    local summary = text(root, 4, -40, 748)
    for _, column in ipairs(columns) do
        text(root, column[2], -65, column[3], "GameFontNormalSmall"):SetText(column[1])
    end

    local rows = {}
    for index = 1, pageSize do
        local row = CreateFrame("Frame", nil, root)
        row:SetSize(748, 24)
        row:SetPoint("TOPLEFT", 0, -83 - (index - 1) * 25)
        row:EnableMouse(true)
        row.fields = {}
        for i, column in ipairs(columns) do row.fields[i] = text(row, column[2], -5, column[3]) end
        row:SetScript("OnEnter", function(self)
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(safe(entry.name))
            if entry.kind == "seller" then
                GameTooltip:AddLine("Sale price  " .. formatMoney(entry.gross), 1, 1, 1)
                GameTooltip:AddLine("Auction cut  " .. formatMoney(entry.fee), 1, 1, 1)
                GameTooltip:AddLine("Returned deposit  " .. formatMoney(entry.deposit), 1, 1, 1)
                GameTooltip:AddLine("Payout  " .. formatMoney(entry.payout), 1, 1, 1)
            else
                GameTooltip:AddLine("Paid  " .. formatMoney(entry.gross), 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[index] = row
    end

    local empty = text(root, 4, -112, 741, "GameFontHighlight")
    local pageLabel = text(root, 4, -348, 420)
    local previous = button(root, "Previous", 548, -342, 92, function() currentPage = currentPage - 1; render() end)
    local nextPage = button(root, "Next", 652, -342, 92, function() currentPage = currentPage + 1; render() end)

    render = function()
        local needle = query:GetText():lower():match("^%s*(.-)%s*$")
        local records, spent, received, checked = {}, 0, 0, false
        local characters = Transactions.Characters()
        for guid, info in pairs(characters) do
            if not character or character == guid then
                checked = checked or info.checked ~= nil
                for _, entry in ipairs(info.entries) do
                    if (not kind or kind == entry.kind) and (entry.name:lower():find(needle, 1, true)
                        or (entry.itemID and tostring(entry.itemID) == needle)) then
                        records[#records + 1] = { entry = entry, character = info.name }
                        if entry.kind == "buyer" then spent = spent + entry.gross else received = received + entry.payout end
                    end
                end
            end
        end
        table.sort(records, function(a, b) return a.entry.sequence > b.entry.sequence end)
        local pages = math.max(1, math.ceil(#records / pageSize))
        currentPage = math.min(currentPage, pages)
        characterButton:SetText(character and safe(characters[character].name) or "All characters")
        for index, mode in ipairs(modes) do filters[index]:SetEnabled(mode[2] ~= kind) end
        summary:SetText("Spent  " .. formatMoney(spent) .. "     ·     Received  " .. formatMoney(received))
        if not checked then
            empty:SetText("Open your mailbox to import auction purchases and sales.")
        elseif kind or character or needle ~= "" then
            empty:SetText("No transactions match these filters.")
        else
            empty:SetText("No auction purchases or settled sales recorded yet.")
        end
        empty:SetShown(#records == 0)
        pageLabel:SetText(string.format("%d transactions · Page %d of %d", #records, currentPage, pages))
        previous:SetEnabled(currentPage > 1)
        nextPage:SetEnabled(currentPage < pages)
        for index, row in ipairs(rows) do
            local record = records[(currentPage - 1) * pageSize + index]
            row.entry = record and record.entry
            row:SetShown(record ~= nil)
            if record then
                local entry = record.entry
                row.fields[1]:SetText(date("%m/%d %H:%M", entry.recorded))
                row.fields[2]:SetText(safe(record.character))
                row.fields[3]:SetText(entry.kind == "buyer" and "Purchase" or "Sale")
                row.fields[4]:SetText(safe(entry.name))
                row.fields[5]:SetText(tostring(entry.quantity))
                local unit = formatMoney(entry.gross / entry.quantity)
                row.fields[6]:SetText(entry.gross % entry.quantity ~= 0 and "≈" .. unit or unit)
                row.fields[7]:SetText(formatMoney(entry.payout or entry.gross))
            end
        end
    end
    root:SetScript("OnShow", render)
    root:SetScript("OnHide", function() query:ClearFocus(); GameTooltip:Hide() end)
    Transactions.OnChanged = function() if root:IsVisible() then render() end end
    render()
end

ForeverMarketWatchAPI.RegisterPage("transactions", "Transactions", mount)
