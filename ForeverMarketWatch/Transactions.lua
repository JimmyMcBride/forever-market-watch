local _, FMW = ...
local Transactions = {}
FMW.Transactions = Transactions

local function database()
    FMWTransactions = FMWTransactions or { characters = {}, sequence = 0 }
    return FMWTransactions
end

function Transactions.Characters()
    return database().characters
end

local function plain(value, kind)
    return (not issecretvalue or not issecretvalue(value)) and type(value) == kind
end

local function positive(value)
    return plain(value, "number") and value > 0 and value < math.huge
end

local function readInvoice(index, now)
    local _, _, sender, subject, money, cod, days, _, _, returned, _, _, _, itemCount, itemLink = GetInboxHeaderInfo(index)
    if not positive(days) then return end
    local mail = { days = days, expires = now + days * 86400 }
    if plain(sender, "string") and plain(subject, "string") then
        mail.header = string.format("%q:%q", sender, subject)
    end
    local kind, name, _, price, _, deposit, fee, _, _, _, count = GetInboxInvoiceInfo(index)
    if not plain(kind, "string") or (kind ~= "buyer" and kind ~= "seller") then return mail end
    if not plain(name, "string") or name == "" or not positive(price)
        or (issecretvalue and (issecretvalue(returned) or issecretvalue(cod))) or returned or positive(cod) then return mail end

    if kind == "buyer" and not plain(itemLink, "string") and GetInboxItemLink then
        itemLink = GetInboxItemLink(index, 1)
    end
    local id = plain(itemLink, "string") and tonumber(itemLink:match("item:(%d+)")) or nil
    local quantity = positive(count) and count or (kind == "buyer" and positive(itemCount) and itemCount or 1)
    local entry = { kind = kind, name = name, itemID = id, quantity = quantity, gross = price }
    if kind == "seller" then
        if not plain(deposit, "number") or not plain(fee, "number") or not plain(money, "number")
            or deposit < 0 or fee < 0 then return mail end
        local payout = price + deposit - fee
        if not positive(payout) or (money ~= 0 and money ~= payout) then return mail end
        entry.deposit, entry.fee, entry.payout = deposit, fee, payout
    end
    mail.signature = string.format("%s:%q:%s:%s:%s:%s", kind, name, quantity, price,
        entry.deposit or 0, entry.fee or 0)
    mail.entry = entry
    return mail
end

local function indexMark(index, key, mark)
    local group = index[key] or {}
    group[#group + 1] = mark
    index[key] = group
end

local function matchMark(group, invoice, used)
    local match, cached
    for _, mark in ipairs(group or {}) do
        if not used[mark] then
            if math.abs(invoice.expires - mark.expires) <= 5 then
                if not match or mark.expires < match.expires then match = mark end
            elseif invoice.days == mark.days then
                if not cached or mark.expires < cached.expires then cached = mark end
            end
        end
    end
    return match or cached
end

local function capture(authoritative)
    if not GetInboxNumItems or not GetInboxInvoiceInfo or not GetInboxHeaderInfo then return end
    local guid = UnitGUID("player")
    if not plain(guid, "string") then return end
    local loaded, total = GetInboxNumItems()
    if not plain(loaded, "number") or (loaded == 0 and not authoritative) then return end
    local now = GetServerTime()
    local db = database()
    local character = db.characters[guid]
    if not character then
        local name, realm = UnitFullName("player")
        if not plain(name, "string") then return end
        realm = realm and realm ~= "" and realm or GetRealmName()
        character = { name = name .. "-" .. realm, entries = {}, inbox = {} }
        db.characters[guid] = character
    end

    local prior, headers, observed, unread = {}, {}, {}, {}
    for _, mark in ipairs(character.inbox) do
        if mark.expires >= now - 5 then
            indexMark(prior, mark.signature, mark)
            if mark.header then indexMark(headers, mark.header, mark) end
        end
    end
    for index = 1, loaded do
        local invoice = readInvoice(index, now)
        if invoice and invoice.entry then
            observed[#observed + 1] = invoice
        elseif invoice and invoice.header and headers[invoice.header] then
            unread[#unread + 1] = invoice
        end
    end
    table.sort(observed, function(a, b) return a.expires < b.expires end)

    local inbox, used = {}, {}
    -- Inbox indices move. Match equal invoices by expiry one at a time, even if two mails have the same expiry.
    for _, invoice in ipairs(observed) do
        local match = matchMark(prior[invoice.signature], invoice, used)
        local row = invoice.entry
        if match then
            used[match] = true
            if row.itemID and not character.entries[match.row].itemID then
                character.entries[match.row].itemID = row.itemID
            end
        else
            db.sequence = db.sequence + 1
            row.recorded, row.sequence = now, db.sequence
            character.entries[#character.entries + 1] = row
        end
        local expires = match and match.days == invoice.days and match.expires or invoice.expires
        inbox[#inbox + 1] = { signature = invoice.signature, header = invoice.header, days = invoice.days, expires = expires,
            row = match and match.row or #character.entries }
    end
    -- Invoice details can arrive after their header. Keep the marker while that header is still present.
    for _, mail in ipairs(unread) do
        local match = matchMark(headers[mail.header], mail, used)
        if match then
            inbox[#inbox + 1] = match
            used[match] = true
        end
    end
    if not authoritative or loaded ~= total then
        for _, group in pairs(prior) do
            for _, mark in ipairs(group) do
                if not used[mark] then inbox[#inbox + 1] = mark end
            end
        end
    end
    character.inbox, character.checked = inbox, now
    if Transactions.OnChanged then Transactions.OnChanged() end
end

local mailboxOpen, mailboxSession, retry = false, 0
local events = CreateFrame("Frame")
events:RegisterEvent("MAIL_SHOW")
events:RegisterEvent("MAIL_INBOX_UPDATE")
events:RegisterEvent("MAIL_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "MAIL_SHOW" then
        mailboxOpen, mailboxSession = true, mailboxSession + 1
        local session = mailboxSession
        C_Timer.After(0, function()
            if mailboxOpen and session == mailboxSession then capture(false) end
        end)
    elseif event == "MAIL_INBOX_UPDATE" and mailboxOpen then
        capture(true)
        if retry ~= mailboxSession then
            local session = mailboxSession
            retry = session
            C_Timer.After(1, function()
                if mailboxOpen and session == mailboxSession then
                    retry = nil
                    capture(false)
                end
            end)
        end
    elseif event == "MAIL_CLOSED" then
        mailboxOpen = false
    end
end)
