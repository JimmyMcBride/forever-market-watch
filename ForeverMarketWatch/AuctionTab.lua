local _, FMW = ...
local tabID = "ForeverMarketWatch"
local label = "Market Watch"
local host, selectTab

local function locked()
    return InCombatLockdown and InCombatLockdown()
end

-- Keep the native tab and its selection handlers, replacing only its artwork.
local function styleTab(tab)
    if not tab or not FMW.PriceView.Ellesmere() then return end
    for _, region in ipairs({tab:GetRegions()}) do
        if region:IsObjectType("Texture") then region:SetAlpha(0) end
    end
    local fill = tab:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(.065, .075, .09, 1)
    local hover = tab:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(.39, .62, .88, .18)
    local line = tab:CreateTexture(nil, "OVERLAY")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(2)
    line:SetColorTexture(.39, .62, .88, 1)
    line:Hide()
    host:HookScript("OnShow", function() line:Show() end)
    host:HookScript("OnHide", function() line:Hide() end)
end

local function install(auction)
    if host or locked() or not auction or not auction.Tabs or not auction.Tabs[#auction.Tabs] then return end
    host = FMW.PriceView.Panel(nil, auction)
    host:SetPoint("TOPLEFT", 8, -40)
    host:SetPoint("BOTTOMRIGHT", -8, 31)
    host:SetFrameLevel(auction:GetFrameLevel() + 20)
    host:EnableMouse(true)
    host:Hide()
    host:SetScript("OnShow", function() FMW.ShowMarketPanel(host) end)
    host:SetScript("OnHide", FMW.HideAuctionPanel)
    host:SetScript("OnSizeChanged", function()
        if host:IsVisible() then FMW.FitMarketPanel() end
    end)

    local lib = LibStub and LibStub("LibAHTab-1-0", true)
    if lib and lib.CreateTab and lib.SetSelected then
        lib:CreateTab(tabID, host, label)
        if lib.GetButton then styleTab(lib:GetButton(tabID)) end
        selectTab = function() lib:SetSelected(tabID) end
        return
    end

    local tab = CreateFrame("Button", nil, auction, "AuctionHouseFrameDisplayModeTabTemplate")
    tab:SetPoint("BOTTOMRIGHT", auction, "BOTTOMRIGHT", -18, -28)
    tab:SetText(label)
    PanelTemplates_TabResize(tab, 18)
    PanelTemplates_DeselectTab(tab)

    styleTab(tab)

    -- A display mode with one frame also dismisses other add-ons' custom panes.
    auction.FMWMarketWatchContent = host
    local mode = { "FMWMarketWatchContent" }
    selectTab = function()
        if locked() then return end
        auction:SetDisplayMode(mode)
        for _, stock in ipairs(auction.Tabs) do PanelTemplates_DeselectTab(stock) end
        PanelTemplates_SelectTab(tab)
        auction:SetTitle(label)
    end
    tab:SetScript("OnClick", selectTab)
    hooksecurefunc(auction, "SetDisplayMode", function(_, current)
        if current ~= mode then
            host:Hide()
            PanelTemplates_DeselectTab(tab)
        end
    end)
end

function FMW.OpenAuctionTab()
    local auction = AuctionHouseFrame
    if locked() or not auction or not auction:IsShown() then return false end
    install(auction)
    if not selectTab then return false end
    if host:IsVisible() then FMW.ShowMarketPanel(host) else selectTab() end
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        C_Timer.After(0, function()
            if AuctionHouseFrame and AuctionHouseFrame:IsShown() then install(AuctionHouseFrame) end
        end)
    elseif event == "AUCTION_HOUSE_CLOSED" and host then
        host:Hide()
    end
end)
