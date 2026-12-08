local function coin(n)
    if not n then return "--" end
    n = math.floor(n + 0.5)
    return string.format("%dg %02ds %02dc", math.floor(n/10000), math.floor(n/100)%100, n%100)
end
local function pct(n)
    if not n then return "--" end
    local color = n >= 0 and "|cff55dd88" or "|cffff7777"
    return color .. string.format("%+.1f%%", n) .. "|r"
end
local function age()
    if not FMWData or FMWData.snapshot == 0 then return "No snapshot; run companion" end
    local mins = math.max(0, math.floor((time()-FMWData.snapshot)/60))
    return string.format("%dh %02dm old%s", math.floor(mins/60), mins%60, mins>120 and " |cffff7777(STALE)|r" or "")
end
local function settings()
    FMWSettings = FMWSettings or {}
    if FMWSettings.tooltips == nil then FMWSettings.tooltips = true end
    return FMWSettings
end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function addTooltip(tooltip, data)
    if not settings().tooltips or not FMWData or not data then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if UnitFactionGroup and UnitFactionGroup("player") ~= "Alliance" then return end
    local id = data.id
    if secret(id) or type(id) ~= "number" then return end
    local item = FMWData.items[id]
    if not item then return end
    tooltip:AddLine(" ")
    tooltip:AddLine("Forever Market Watch |cffbbbbbbUS Normal Alliance|r", .35,.8,1)
    tooltip:AddDoubleLine("Lowest ask", coin(item.ask), 1,1,1, 1,.82,.3)
    tooltip:AddDoubleLine("Listing median", coin(item.median), 1,1,1, 1,.82,.3)
    tooltip:AddDoubleLine("24h / 7d ask change", pct(item.change24).." / "..pct(item.change7))
    tooltip:AddDoubleLine("Listed / inferred 24h sales", tostring(item.listed or "--").." / "..tostring(item.vol24 or "--"))
    tooltip:AddLine(age(), .65,.65,.65)
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addTooltip)
end
local panel, scroll, content, lines = nil,nil,nil,{}
local mode = "watch"
local used = 0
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
local function refresh()
    for _,f in ipairs(lines) do f:Hide(); f:SetText(nil); f:ClearAllPoints() end
    used=0
    local d=FMWData or {items={},watch={},farms={}}
    line("US Normal Alliance | "..age(),{.5,.8,1})
    if UnitFactionGroup and UnitFactionGroup("player") ~= "Alliance" then
        line("Warning: your character is not Alliance. This is NOT your market.",{1,.4,.4})
    end
    if mode=="farm" then
        line("Projected net gold/hour (95% AH proceeds + vendor gold; sales not guaranteed)",{.7,.7,.7})
        line("Only configured, fully priced farms are ranked.",{.7,.7,.7})
        for _,farm in ipairs(d.farms or {}) do
            line(string.format("%s   %s%s",farm.name,coin(farm.net),farm.partial and " (partial; unranked)" or ""))
            if farm.note then line("   "..farm.note,{.7,.7,.7}) end
        end
        if #(d.farms or {})==0 then line("Add measured yields/hour to farms.json and run the companion.") end
    else
        line("Item                                Lowest ask               24h change           Listed / inferred sold",{.7,.7,.7})
        for _,id in ipairs(d.watch or {}) do
            local it=d.items[id]
            if it then line(string.format("%s   |   %s   |   %s   |   %s / %s",it.name or tostring(id),coin(it.ask),pct(it.change24),tostring(it.listed or "--"),tostring(it.vol24 or "--"))) end
        end
        if #(d.watch or {})==0 then line("No watchlist quotes; run companion.") end
    end
    line("Data: auctionhouse.tk.gg / Blizzard Battle.net API",{.55,.55,.55})
    content:SetHeight(math.max(1,used*24+10)); scroll:SetVerticalScroll(0)
end
local function show(which)
    mode=which
    if not panel then
        panel=CreateFrame("Frame","FMWPanel",UIParent,"BasicFrameTemplateWithInset")
        panel:SetSize(745,420); panel:SetPoint("CENTER"); panel:SetFrameStrata("DIALOG")
        panel:SetMovable(true); panel:EnableMouse(true); panel:RegisterForDrag("LeftButton")
        panel:SetScript("OnDragStart",panel.StartMoving); panel:SetScript("OnDragStop",panel.StopMovingOrSizing)
        if panel.TitleText then panel.TitleText:SetText("Forever Market Watch") end
        tinsert(UISpecialFrames,"FMWPanel")
        local function button(label,x,whichMode)
            local b=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
            b:SetSize(120,24); b:SetPoint("TOPLEFT",x,-32); b:SetText(label)
            b:SetScript("OnClick",function() mode=whichMode; refresh() end)
        end
        button("Watchlist",12,"watch"); button("Farming",138,"farm")
        scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",12,-66); scroll:SetPoint("BOTTOMRIGHT",-32,12)
        content=CreateFrame("Frame",nil,scroll); content:SetSize(690,1); scroll:SetScrollChild(content)
    end
    refresh(); panel:Show()
end
SLASH_FOREVERMARKETWATCH1="/fmw"
SlashCmdList.FOREVERMARKETWATCH=function(msg)
    msg=string.lower(strtrim(msg or ""))
    if msg=="status" then print("Forever Market Watch: "..age().." | US Normal Alliance")
    elseif msg=="tooltip" then local s=settings(); s.tooltips=not s.tooltips; print("FMW tooltips: "..(s.tooltips and "on" or "off"))
    elseif msg=="farm" then show("farm")
    elseif msg=="" or msg=="watch" then show("watch")
    else print("/fmw | /fmw farm | /fmw status | /fmw tooltip") end
end
