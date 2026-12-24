local _, FMW = ...
local Advisor, P = {}, FMW.Pricing
FMW.Advisor = Advisor
local money = ForeverMarketWatchAPI.FormatCopper
local settings, legacy
local offers, marks = {}, {}
local open, dirty, elapsed = false, false, 0

-- Stackable copies share an ID. Keep suffixes and other variants for equipment.
local function Key(link, stack)
    return stack and stack > 1 and link:match("item:%d+") or link:match("item:[^|]+")
end

local function Price(item, quantity)
    local name, _, quality, _, _, _, _, stack, equip, _, vendor, class, subclass, binding = C_Item.GetItemInfo(item.link)
    if not name or not vendor or not binding or not stack or not quality or not class then return end
    local value, route = vendor * quantity, "vendor"
    if settings.marketWatch and item.bound == false and (binding == 0 or binding == 2 or binding == 3) then
        local _, _, verified = P.Market()
        local q = verified and P.Get(item.itemID, item.link)
        if q and q.price and not q.empty and not q.stale and not q.allVariants then
            local row = P.SnapshotCompatible() and FMWData and P.Key(item.itemID, item.link) == item.itemID
                and FMWData.items[item.itemID]
            local age = row and time() - FMWData.snapshot
            local sales = age and age >= 0 and age <= FMWSettings.maxHours * 3600 and row.vol24
            -- Fall back to vendor proceeds for more than four days of supply.
            if not sales or math.max(quantity, q.total or 0) <= 4 * sales then
                local net = math.floor(math.floor(q.price) * quantity * (1 - settings.ahCut / 100))
                if net > value then value, route = net, "AH" end
            end
        end
    end
    return value, quality, class, binding, stack, equip, subclass, route
end

local function Fits(bagFamily, itemFamily)
    return bagFamily == 0 or (itemFamily and bit.band(bagFamily, itemFamily) ~= 0)
end

local function Eligible(item)
    local quest = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(item.bag, item.slot)
    if not quest or quest.isQuestItem or (quest.questID and quest.questID > 0) or quest.isActive or item.locked or item.bound ~= false
        or settings.protected[item.itemID] or item.itemID == 6948 then return end
    local price, quality, class, binding, stack, equip, subclass = Price(item, item.quantity)
    if not price or quality >= 3 or binding == 1 or binding == 4 then return end
    -- Exclude utility items and profession tools. Only poor equipment is disposable.
    local junkGear = quality == 0 and (class == 4 or (class == 2 and subclass ~= 20))
    if not junkGear then
        if class ~= 0 and class ~= 7 and not (quality == 0 and class == 15) then return end
        if equip and equip ~= "" and equip ~= "INVTYPE_NON_EQUIP_IGNORE" then return end
    end
    if C_Item.GetItemSpell and class ~= 0 and C_Item.GetItemSpell(item.link) then return end
    item.key = Key(item.link, stack)
    return price
end

local function Compare(slot, items, bags)
    local link = GetLootSlotLink(slot)
    local _, _, quantity, _, _, locked, quest, questID = GetLootSlotInfo(slot)
    if not link or locked or quest or (questID and questID > 0) or not quantity or quantity <= 0 then return end
    local loot = { link = link, itemID = tonumber(link:match("item:(%d+)")), quantity = quantity, bound = false }
    if not loot.itemID then return end
    local price, _, class, binding, stack, _, _, route = Price(loot, quantity)
    if not price or class == 12 or binding == 4 or quantity > stack then return end
    local family = C_Item.GetItemFamily and C_Item.GetItemFamily(link)
    for _, bag in pairs(bags) do
        if bag.free > 0 and (not family or Fits(bag.family, family)) then return end
    end
    local room = 0
    loot.key, loot.price, loot.route, loot.options, loot.count = Key(link, stack), price, route, {}, 0
    for _, item in ipairs(items) do
        if item.itemID == loot.itemID then
            room = room + math.max(0, stack - item.quantity)
        elseif Fits(bags[item.bag].family, family) then
            if item.price == nil then item.price = Eligible(item) or false end
            if item.price and price - item.price >= math.max(1, settings.minGain * 100) then
                loot.options[item.bag .. ":" .. item.slot] = item
                loot.count = loot.count + 1
                if not loot.best or item.price < loot.best.price then loot.best = item end
            end
        end
    end
    if room < quantity and loot.best then return loot end
end

function Advisor.Build()
    offers = {}
    if not settings.enabled or not C_Container.GetContainerNumFreeSlots then return end
    local bags = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if not free or (free > 0 and (family or 0) == 0) then return end
        bags[bag] = { free = free, family = family or 0 }
    end
    local items = {}
    for bag in pairs(bags) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and info.hyperlink and info.stackCount then
                items[#items + 1] = { link = info.hyperlink, itemID = info.itemID, quantity = info.stackCount,
                    bag = bag, slot = slot, bound = info.isBound, locked = info.isLocked }
            end
        end
    end
    for slot = 1, GetNumLootItems() do offers[slot] = Compare(slot, items, bags) end
end

-- Grind reads a detached snapshot during a player-initiated deletion.
function ForeverMarketWatchAPI.GetLootOffers(key)
    local matches = {}
    for _, offer in pairs(offers) do
        for _, item in pairs(offer.options) do
            if item.key == key then matches[offer.key] = { quantity = offer.quantity, price = offer.price } end
        end
    end
    if next(matches) then return matches end
end

local function Mark(button, best)
    local edges = marks[button]
    if not edges then
        edges = {}
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local edge = button:CreateTexture(nil, "OVERLAY", nil, 7)
            if side == "TOP" or side == "BOTTOM" then
                edge:SetPoint(side .. "LEFT"); edge:SetPoint(side .. "RIGHT"); edge:SetHeight(3)
            else
                edge:SetPoint("TOP" .. side); edge:SetPoint("BOTTOM" .. side); edge:SetWidth(3)
            end
            edges[#edges + 1] = edge
        end
        marks[button] = edges
    end
    for _, edge in ipairs(edges) do
        if best then edge:SetColorTexture(1, 0.76, 0.08, 0.8 + 0.2 * math.sin(GetTime() * 6))
        else edge:SetColorTexture(0.1, 1, 0.48, 0.96) end
        edge:Show()
    end
end

local function Clear()
    for _, edges in pairs(marks) do for _, edge in ipairs(edges) do edge:Hide() end end
end

local function Bags(callback)
    if ContainerFrameUtil_EnumerateContainerFrames then
        for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
            if frame:IsShown() and frame.EnumerateValidItems then
                for _, button in frame:EnumerateValidItems() do callback(button, button:GetBagID(), button:GetID()) end
            end
        end
    else
        for i = 1, NUM_CONTAINER_FRAMES or 13 do
            local frame = _G["ContainerFrame" .. i]
            if frame and frame:IsShown() then
                for slot = 1, frame.size or C_Container.GetContainerNumSlots(frame:GetID()) do
                    local button = _G["ContainerFrame" .. i .. "Item" .. slot]
                    if button then callback(button, frame:GetID(), button:GetID()) end
                end
            end
        end
    end
end

local function Draw()
    Clear()
    local hovered
    local function Visit(button, slot)
        local offer = offers[slot]
        if offer and button:IsVisible() then
            Mark(button)
            if button:IsMouseOver() then hovered = offer end
        end
    end
    if LootFrame and LootFrame.ScrollBox and LootFrame.ScrollBox.ForEachFrame then
        LootFrame.ScrollBox:ForEachFrame(function(row)
            if row.Item and row.GetSlotIndex then Visit(row.Item, row:GetSlotIndex()) end
        end)
    else
        for i = 1, LOOTFRAME_NUMBUTTONS or 4 do
            local button = _G["LootButton" .. i]
            if button then Visit(button, button.slot or button:GetID()) end
        end
    end
    if hovered then
        Bags(function(button, bag, slot)
            local item = hovered.options[bag .. ":" .. slot]
            if item then Mark(button, item == hovered.best) end
        end)
    end
end

-- Native loot rows rebuild their tooltip on update. Append after SetLootItem
-- so Blizzard retains ownership and clears our lines with the original ones.
local function Install()
    if not GameTooltip or not GameTooltip.SetLootItem then return end
    hooksecurefunc(GameTooltip, "SetLootItem", function(tooltip, slot)
        local loot = offers[slot]
        if not loot or dirty or not open or GetLootSlotLink(slot) ~= loot.link then return end
        local best = loot.best
        tooltip:AddLine("Loot Advisor  •  " .. money(loot.price) .. " (" .. loot.route .. ")", 0.3, 1, 0.6)
        tooltip:AddLine("Replace " .. best.link .. " x" .. best.quantity .. "  •  " .. money(best.price), 1, 0.8, 0.2, true)
        tooltip:AddLine("Gain +" .. money(loot.price - best.price) .. "  •  " .. loot.count .. " cheaper slot(s)", 0.3, 1, 0.6)
        tooltip:Show()
    end)
end

function Advisor.Refresh()
    dirty = true
    if not settings.enabled then offers = {}; Clear() end
end

local function Event(frame, event)
    if event == "LOOT_CLOSED" then
        frame:SetScript("OnUpdate", nil)
        open, offers = false, {}
        Clear()
    elseif event == "LOOT_OPENED" then
        open, dirty = true, true
        frame:SetScript("OnUpdate", Advisor.Update)
    elseif event == "MODIFIER_STATE_CHANGED" and settings.enabled and IsAltKeyDown() and IsControlKeyDown() then
        if Advisor.chord then return end
        Advisor.chord = true
        Bags(function(button, bag, slot)
            if button:IsMouseOver() then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID and info.hyperlink then
                    local protected = settings.protected
                    protected[info.itemID] = not protected[info.itemID] or nil
                    print("Loot Advisor " .. (protected[info.itemID] and "protected " or "unprotected ") .. info.hyperlink)
                    dirty = true
                end
            end
        end)
    elseif event == "MODIFIER_STATE_CHANGED" then Advisor.chord = nil
    elseif event == "BAG_UPDATE_DELAYED" or event == "LOOT_SLOT_CLEARED" or event == "GET_ITEM_INFO_RECEIVED" then dirty = true end
end

function Advisor.Update(_, delta)
    if not open then return end
    elapsed = elapsed + delta
    if elapsed < 0.08 then return end
    elapsed = 0
    if dirty then
        dirty = false
        Advisor.Build()
        if not next(offers) then
            Clear()
        end
    end
    if next(offers) then Draw() end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
    -- During a staggered upgrade, let Grind 0.5.0 keep its existing hooks.
    legacy = ForeverGrindDB and C_AddOns and C_AddOns.GetAddOnMetadata
        and C_AddOns.GetAddOnMetadata("ForeverGrind", "Version") == "0.5.0"
    frame:UnregisterEvent("PLAYER_LOGIN")
    if legacy then return end
    -- Both addons have loaded their account settings by PLAYER_LOGIN.
    local old = ForeverGrindDB and ForeverGrindDB.settings or {}
    if not FMWSettings.lootAdvisor then
        settings = { enabled = old.advisor ~= false, minGain = old.minGain or 0, protected = {},
            marketWatch = old.marketWatch ~= false, ahCut = old.ahCut or 5 }
        for id, value in pairs(old.protected or {}) do settings.protected[id] = value end
        FMWSettings.lootAdvisor = settings
    end
    settings = FMWSettings.lootAdvisor
    Install()
    FMW.PricingAPI.Subscribe(Advisor.Refresh)
    frame:SetScript("OnEvent", Event)
    for _, event in ipairs({"LOOT_OPENED", "LOOT_CLOSED", "MODIFIER_STATE_CHANGED", "BAG_UPDATE_DELAYED",
        "LOOT_SLOT_CLEARED", "GET_ITEM_INFO_RECEIVED"}) do frame:RegisterEvent(event) end
end)

function Advisor.Settings(parent, text, button, editBox)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    if legacy then
        text(panel, 18, -80, 730):SetText("Update Forever Grind to 0.5.1 or newer to manage Loot Advisor here.")
        return panel
    end
    local function toggle(x, key, label)
        local control
        local function update()
            control:SetText(label .. (settings[key] and "  |cff55dd88On|r" or "  Off"))
        end
        control = button(panel, "", x, -82, 350, function()
            settings[key] = not settings[key]
            update()
            Advisor.Refresh()
        end)
        update()
    end
    toggle(18, "enabled", "Loot Advisor")
    toggle(407, "marketWatch", "Use AH estimates")
    local function field(x, key, label)
        text(panel, x, -137, 230):SetText(label)
        local box = editBox(panel, x+245, -130, 100)
        box:SetMaxLetters(8)
        box:SetText(tostring(settings[key]))
        return box
    end
    local gain = field(18, "minGain", "Minimum gain (silver)")
    local cut = field(407, "ahCut", "AH cut (%)")
    local note = text(panel, 178, -183, 570)
    button(panel, "Apply values", 18, -176, 140, function()
        local g, c = tonumber(gain:GetText()), tonumber(cut:GetText())
        if not g or g < 0 or g >= math.huge or not c or c < 0 or c > 100 then
            note:SetText("Enter a nonnegative gain and a cut from 0 to 100.")
            return
        end
        settings.minGain, settings.ahCut = g, c
        Advisor.Refresh()
        note:SetText("Loot Advisor settings saved.")
    end)
    text(panel, 18, -236, 730):SetText("When bags are full, hover green loot to see cheaper stacks in open Blizzard bags. Gold marks the cheapest.")
    text(panel, 18, -268, 730):SetText("Press Ctrl + Alt over a bag item to protect or unprotect it for all characters.")
    text(panel, 18, -300, 730):SetText("Zero minimum allows any positive gain. Stale or missing market prices use vendor value.")
    text(panel, 18, -332, 730):SetText("Check the whole stack before discarding it. Loot Advisor never deletes items.")
    return panel
end
