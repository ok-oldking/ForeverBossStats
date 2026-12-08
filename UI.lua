local _, ns = ...
local KILLS, ALL = "Successful Boss Fights", "All Boss Fights"
local installed

local function RestoreNative(info)
    for region, alpha in pairs(info.hiddenRegions or {}) do region:SetAlpha(alpha) end
    info.hiddenRegions = nil
end

local function HideNative(window, info)
    if info.hiddenRegions then return end
    info.hiddenRegions = {}
    local function Hide(region)
        if not region then return end
        info.hiddenRegions[region] = ns.Number(region:GetAlpha()) or 1
        region:SetAlpha(0)
    end
    Hide(window:GetScrollBox())
    if window.GetLocalPlayerEntry then Hide(window:GetLocalPlayerEntry()) end
end

-- Keep Blizzard's data pipeline secure. Every boss view uses addon-owned UI;
-- no native getter, data builder, or setter is replaced or called to show it.
local function PlaceButton(window)
    local info = ns.windows[window]
    local anchor = window:GetSessionDropdown()
    if not info or not anchor then return end
    info.button:ClearAllPoints()
    info.button:SetPoint("RIGHT", anchor, "LEFT", -3, 0)
    info.button:SetSize(20, 20)
    if info.announce then
        info.announce:ClearAllPoints()
        info.announce:SetPoint("RIGHT", info.button, "LEFT", -3, 0)
        info.announce:SetSize(20, 20)
    end
end

local function CloseView(window)
    local info = ns.windows[window]
    if not info then return end
    info.mode, info.id, info.source, info.renderKey = nil, nil, nil, nil
    if info.panel then info.panel:Hide() end
    RestoreNative(info)
end

local function Label(parent)
    return parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
end

local function Text(value, fallback)
    return ns.Public(value) and type(value) == "string" and value or fallback or ""
end

local function MakePanel(window, info)
    local panel = CreateFrame("Frame", nil, window)
    info.panel = panel
    panel:SetFrameLevel((ns.Number(window:GetFrameLevel()) or 1) + 50)
    panel:SetPoint("TOPLEFT", window:GetScrollBox(), "TOPLEFT", 0, 4)
    panel:SetPoint("BOTTOMRIGHT", window:GetScrollBox(), "BOTTOMRIGHT", 0, -4)
    panel:EnableMouse(true)
    -- The meter's own background shows through; only its live rows are faded.
    local heading = CreateFrame("Button", nil, panel)
    info.heading = heading
    heading:SetPoint("TOPLEFT", 4, -1)
    heading:SetPoint("TOPRIGHT", -23, -1)
    heading:SetHeight(18)
    info.caption = Label(heading)
    info.caption:SetAllPoints()
    info.caption:SetJustifyH("LEFT")
    heading:SetScript("OnClick", function()
        info.source, info.renderKey = nil, nil
        ns.Render(window)
    end)
    local close = CreateFrame("Button", nil, panel)
    info.close = close
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", -1, 0)
    close.text = Label(close)
    close.text:SetAllPoints()
    close.text:SetText("X")
    close:SetScript("OnClick", function() CloseView(window) end)
    info.scroller = CreateFrame("ScrollFrame", nil, panel)
    info.scroller:SetPoint("TOPLEFT", 2, -21)
    info.scroller:SetPoint("BOTTOMRIGHT", -2, 2)
    info.content = CreateFrame("Frame", nil, info.scroller)
    info.content:SetSize(200, 1)
    info.scroller:SetScrollChild(info.content)
    info.scroller:SetScript("OnSizeChanged", function()
        if info.resizeQueued or not (info.mode or info.id) then return end
        info.resizeQueued = true
        C_Timer.After(0, function()
            info.resizeQueued = nil
            info.renderKey = nil
            ns.Render(window)
        end)
    end)
    info.scroller:EnableMouseWheel(true)
    info.scroller:SetScript("OnMouseWheel", function(self, delta)
        local height = ns.Number(self:GetHeight()) or 0
        local limit = math.max(0, (info.contentHeight or 0) - height)
        info.scrollOffset = math.max(0, math.min(limit, (info.scrollOffset or 0) - delta * 40))
        self:SetVerticalScroll(info.scrollOffset)
    end)
    info.rows, info.sourceRows, info.spellRows = {}, {}, {}
    panel:Hide()
end

local function Row(window, info, index)
    if info.rows[index] then return info.rows[index] end
    local template = info.source and "DamageMeterSpellEntryTemplate" or "DamageMeterSourceEntryTemplate"
    local row = CreateFrame("Button", nil, info.content, template)
    row:SetScript("OnClick", function()
        if info.source then
            info.source = nil
        elseif row.data and (ns.Number(row.data.deathRecapID) or 0) > 0 then
            OpenDeathRecapUI(row.data.deathRecapID)
            return
        elseif row.data then
            info.source = row.data
        end
        info.renderKey = nil
        ns.Render(window)
    end)
    info.rows[index] = row
    return row
end

local function Setting(window, method, fallback)
    local value = window[method] and window[method](window)
    if ns.Public(value) and value ~= nil then return value end
    return fallback
end

-- Native template code expects ordinary values. Never hand it a secret icon
-- ID or another restricted field; use its class-icon fallback when needed.
local function RowData(source, session, meterType, index, owner)
    local data = {
        name = Text(source.name, "Unknown"), classFilename = Text(source.classFilename),
        specIconID = ns.Number(source.specIconID) or 0,
        sourceCreatureID = ns.Number(source.sourceCreatureID),
        sourceDisplayType = ns.Number(source.sourceDisplayType),
        classification = Text(source.classification), factionGroup = Text(source.factionGroup),
        isLocalPlayer = ns.Public(source.isLocalPlayer) and source.isLocalPlayer == true,
        totalAmount = ns.Number(source.totalAmount) or 0,
        amountPerSecond = ns.Number(source.amountPerSecond) or 0,
        maxAmount = session.maxAmount or 0, sessionTotalAmount = session.totalAmount or 0, index = index,
        deathRecapID = ns.Number(source.deathRecapID) or 0,
        deathTimeSeconds = ns.Number(source.deathTimeSeconds) or 0,
        showsValuePerSecondAsPrimary = meterType == Enum.DamageMeterType.Dps or meterType == Enum.DamageMeterType.Hps,
        suppressValuePerSecond = meterType == Enum.DamageMeterType.Interrupts or meterType == Enum.DamageMeterType.Dispels,
        suppressIcon = meterType == Enum.DamageMeterType.EnemyDamageTaken,
    }
    if owner then
        local details = source.combatSpellDetails or {}
        data.spellID = ns.Number(source.spellID)
        data.creatureName = Text(source.creatureName)
        data.classFilename = Text(owner.classFilename)
        data.combatSpellDetails = {
            unitName = Text(details.unitName), unitClassFilename = Text(details.unitClassFilename),
            classification = Text(details.classification), specIconID = ns.Number(details.specIconID) or 0,
            isPet = ns.Public(details.isPet) and details.isPet == true,
            isMob = ns.Public(details.isMob) and details.isMob == true,
        }
    end
    return data
end

local function StyleRow(window, row, height)
    row:SetUseClassColor(Setting(window, "ShouldUseClassColor", true))
    row:SetBarHeight(height)
    row:SetTextScale(Setting(window, "GetTextScale", 1))
    row:SetShowBarIcons(Setting(window, "ShouldShowBarIcons", true))
    row:SetStyle(Setting(window, "GetStyle", Enum.DamageMeterStyle.Default))
    row:SetNumberDisplayType(Setting(window, "GetNumberDisplayType", Enum.DamageMeterNumbers.Compact))
    row:SetBackgroundAlpha(Setting(window, "GetBackgroundAlpha", 1))
    -- The XML template fixes the icon at 24px independently of bar height.
    -- Fit its container to the fill so small rows cannot crop the class icon.
    local iconSize = math.max(1, height - 2)
    row.Icon:SetSize(iconSize, iconSize)
    row:GetIcon():ClearAllPoints()
    row:GetIcon():SetAllPoints(row.Icon)
end

local function RowHeight(window, row)
    local height = math.max(24, ns.Number(window:GetBarHeight()) or 20)
    local scale = ns.Number(Setting(window, "GetTextScale", 1)) or 1
    if row then
        for _, font in ipairs({ row:GetName(), row:GetValue() }) do
            if font.GetFont then
                local _, size = font:GetFont()
                size = ns.Number(size)
                if size then height = math.max(height, math.ceil(size * scale) + 6) end
            end
        end
    end
    return height
end

local function SelectedSession(info, meterType)
    if info.mode then return ns.Aggregate(info.mode, meterType) end
    local cached = ns.snapshots[info.id] and ns.snapshots[info.id][meterType]
    if not cached then return { combatSources = {}, totalAmount = 0, maxAmount = 0 } end
    local result = ns.Copy(cached)
    result.maxAmount = 0
    for _, source in ipairs(result.combatSources) do
        result.maxAmount = math.max(result.maxAmount, source.totalAmount)
    end
    return result
end

function ns.Render(window)
    local info = ns.windows[window]
    if not info or not (info.mode or info.id) then return end
    if window:IsEditing() or (window.IsMinimized and window:IsMinimized()) then
        if info.panel then info.panel:Hide() end
        RestoreNative(info)
        return
    end
    if not info.panel then MakePanel(window, info) end
    local meterType = window:GetDamageMeterType()
    local key = table.concat({ info.mode or info.id, meterType, ns.revision or 0,
        tostring(InCombatLockdown()), tostring(info.source) }, ":")
    info.panel:Show()
    HideNative(window, info)
    if info.renderKey == key then return end
    info.renderKey = key
    local session = SelectedSession(info, meterType)
    local caption = info.mode == "kills" and KILLS or info.mode == "all" and ALL or "Boss Fight"
    if info.id then
        for _, entry in ipairs(ns.Fights()) do
            if entry.session.sessionID == info.id then caption = entry.fight.name; break end
        end
    end
    local rows = session.combatSources or {}
    if info.source then
        caption = "< " .. Text(info.source.name, "Spell details") .. " (back)"
        local details
        if info.mode then
            details = ns.AggregateSpells(info.mode, meterType, info.source.sourceGUID, info.source.sourceCreatureID)
        else
            details = ns.SessionSpells(info.id, meterType, info.source.sourceGUID, info.source.sourceCreatureID)
        end
        rows = details.combatSpells or {}
        session.maxAmount = details.maxAmount or 0
        session.totalAmount = details.totalAmount or 0
    elseif session.durationSeconds then
        caption = caption .. " [" .. SecondsToClock(session.durationSeconds) .. "]"
    end
    if #rows == 0 then
        caption = InCombatLockdown() and "Boss data available after combat" or "No recorded boss data"
    end
    info.caption:SetText(caption)
    info.viewName = caption
    local showHeading = info.source ~= nil or #rows == 0
    info.heading:SetShown(showHeading)
    info.close:SetShown(showHeading)
    if info.showHeading ~= showHeading then
        info.showHeading = showHeading
        info.scroller:ClearAllPoints()
        info.scroller:SetPoint("TOPLEFT", 0, showHeading and -21 or -4)
        info.scroller:SetPoint("BOTTOMRIGHT", 0, 2)
    end
    local width = ns.Number(info.scroller:GetWidth()) or 200
    info.content:SetWidth(math.max(1, width))
    local gap = ns.Number(window:GetBarSpacing()) or 2
    local pool = info.source and info.spellRows or info.sourceRows
    if info.rows ~= pool then
        for _, row in ipairs(info.rows) do row:Hide() end
        info.rows = pool
    end
    local firstRow = #rows > 0 and Row(window, info, 1) or nil
    local height = RowHeight(window, firstRow)
    for index, source in ipairs(rows) do
        local row = Row(window, info, index)
        row.data = source
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * (height + gap))
        row:SetSize(width, height)
        StyleRow(window, row, height)
        row:Init(RowData(source, session, meterType, index, info.source))
        row:Show()
    end
    for index = #rows + 1, #info.rows do info.rows[index]:Hide() end
    info.contentHeight = math.max(1, #rows * (height + gap))
    info.content:SetHeight(info.contentHeight)
    info.scrollOffset = 0
    info.scroller:SetVerticalScroll(0)
end

function ns.RefreshWindows()
    for window, info in pairs(ns.windows) do
        if info.mode or info.id then ns.Render(window) end
    end
end

local function SelectView(window, mode, id)
    local info = ns.windows[window]
    info.mode, info.id, info.source, info.renderKey = mode, id, nil, nil
    ns.Capture()
    ns.Render(window)
end

local function SetupWindow(window)
    if ns.windows[window] then PlaceButton(window); return end
    if not window.GetSessionDropdown or not window.GetScrollBox then return end
    local info = {}
    ns.windows[window] = info
    local button = CreateFrame("Button", nil, window)
    info.button = button
    button:SetNormalTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Boss Fights")
        GameTooltip:AddLine("Individual attempts, successful bosses, or all bosses.", 1, 1, 1, true)
        GameTooltip:AddLine("Choose Normal Combat Stats to return to the live meter.", 1, 1, 1, true)
        if info.viewName and (info.mode or info.id) then GameTooltip:AddLine(info.viewName, 0, 1, 0) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function(self)
        MenuUtil.CreateContextMenu(self, function(_, root)
            root:CreateTitle("Boss Fights")
            root:CreateRadio("Normal Combat Stats", function() return not info.mode and not info.id end,
                function() CloseView(window) end)
            root:CreateDivider()
            local fights = ns.Fights()
            if #fights == 0 then root:CreateTitle("No boss fights recorded yet") end
            for _, entry in ipairs(fights) do
                local id, fight, session = entry.session.sessionID, entry.fight, entry.session
                local name = string.format("%s - %s [%s] (#%d)", fight.name,
                    fight.success and "Kill" or "Wipe", SecondsToClock(session.durationSeconds or fight.duration or 0), id)
                root:CreateRadio(name, function() return info.id == id end,
                    function() SelectView(window, nil, id) end)
            end
            root:CreateDivider()
            root:CreateRadio(KILLS, function() return info.mode == "kills" end,
                function() SelectView(window, "kills") end)
            root:CreateRadio(ALL, function() return info.mode == "all" end,
                function() SelectView(window, "all") end)
        end)
    end)
    local announce = CreateFrame("Button", nil, window)
    info.announce = announce
    announce:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
    announce:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    announce:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    announce:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Announce Stats")
        GameTooltip:AddLine("Left-click: report the top 5 to your party or raid.", 1, 1, 1, true)
        GameTooltip:AddLine("Right-click: choose channel and top 5 or 10.", 1, 1, 1, true)
        GameTooltip:AddLine("Uses the selected fight and stat category, after combat.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    announce:SetScript("OnLeave", function() GameTooltip:Hide() end)
    announce:SetScript("OnClick", function(self, mouseButton)
        if mouseButton ~= "RightButton" then ns.Announce(window); return end
        MenuUtil.CreateContextMenu(self, function(_, root)
            root:CreateTitle("Announce Stats")
            for _, entry in ipairs({ { "Party", "PARTY" }, { "Raid", "RAID" }, { "Instance Group", "INSTANCE_CHAT" } }) do
                for _, count in ipairs({ 5, 10 }) do
                    root:CreateButton(entry[1] .. " - Top " .. count, function()
                        ns.Announce(window, entry[2], count)
                    end)
                end
            end
        end)
    end)
    -- Secure post-hooks preserve native execution and only manage our widgets.
    hooksecurefunc(window, "SetSession", function() CloseView(window) end)
    if window.SetDamageMeterType then
        hooksecurefunc(window, "SetDamageMeterType", function()
            info.renderKey = nil
            if info.mode or info.id then ns.Render(window) end
        end)
    end
    if window.SetIsEditing then hooksecurefunc(window, "SetIsEditing", function() ns.Render(window) end) end
    if window.SetMinimized then hooksecurefunc(window, "SetMinimized", function() ns.Render(window) end) end
    for _, method in ipairs({ "SetUseClassColor", "SetBarHeight", "SetTextScale", "SetShowBarIcons", "SetBarSpacing",
        "SetStyle", "SetNumberDisplayType", "SetBackgroundAlpha" }) do
        if window[method] then
            hooksecurefunc(window, method, function()
                info.renderKey = nil
                if info.mode or info.id then ns.Render(window) end
            end)
        end
    end
    if window.RefreshLayout then
        hooksecurefunc(window, "RefreshLayout", function()
            PlaceButton(window)
            info.renderKey = nil
            if info.mode or info.id then ns.Render(window) end
        end)
    end
    PlaceButton(window)
    window:HookScript("OnShow", function() PlaceButton(window); ns.Render(window) end)
end

function ns.Install()
    local meter = _G.DamageMeter
    if not meter or not meter.ForEachSessionWindow or not meter.windowDataList then return end
    if not installed then
        installed = true
        hooksecurefunc(meter, "SetupSessionWindow", function(self, index)
            local window = self:GetSessionWindow(index)
            if window then SetupWindow(window) end
        end)
    end
    meter:ForEachSessionWindow(SetupWindow)
end

SLASH_FOREVERBOSSSTATS1 = "/bossstats"
SlashCmdList.FOREVERBOSSSTATS = function()
    ns.Install()
    ns.Capture()
    local windows = 0
    for _ in pairs(ns.windows) do windows = windows + 1 end
    print(string.format("Forever Boss Stats: %d boss attempts, %d kills; attached to %d meter window(s).",
        #ns.Fights(), #ns.Fights("kills"), windows))
end
