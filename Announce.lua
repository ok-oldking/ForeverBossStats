local _, ns = ...
local lastReport = -math.huge
local pending = false
local formatNumber = AbbreviateLargeNumbers or BreakUpLargeNumbers or tostring

local function Plain(value, fallback)
    if not ns.Public(value) or type(value) ~= "string" then return fallback or "Unknown" end
    return value:gsub("[\r\n]", " "):gsub("|", "")
end

local function Limit(text, bytes)
    if #text <= bytes then return text end
    local finish = bytes - 3
    while finish > 0 and (text:byte(finish + 1) or 0) >= 128 and text:byte(finish + 1) < 192 do
        finish = finish - 1
    end
    return text:sub(1, finish) .. "..."
end

function ns.ReportChannel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

local function Available(channel)
    if channel == "INSTANCE_CHAT" then return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    if channel == "RAID" then return IsInRaid() and not IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    if channel == "PARTY" then return IsInGroup() and not IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    return false
end

local function MetricName(meterType)
    for key, name in pairs({ DamageDone = "Damage Done", Dps = "DPS", HealingDone = "Healing Done",
        Hps = "HPS", Absorbs = "Absorbs", Interrupts = "Interrupts", Dispels = "Dispels",
        DamageTaken = "Damage Taken", AvoidableDamageTaken = "Avoidable Damage Taken",
        Deaths = "Deaths", EnemyDamageTaken = "Enemy Damage Taken" }) do
        if Enum.DamageMeterType[key] == meterType then return name end
    end
    return "Combat Stats"
end

function ns.BuildReport(window, limit)
    if InCombatLockdown() then return nil, "Announce stats after combat ends." end
    local info = ns.windows[window]
    local meterType = window:GetDamageMeterType()
    local session, caption
    if info and info.mode then
        session = ForeverBossStatsAPI.GetTotals(info.mode, meterType)
        caption = info.mode == "kills" and "Successful Boss Fights" or "All Boss Fights"
        if not session or not session.complete then return nil, "Boss stats are not ready yet." end
    elseif info and info.id then
        session = ForeverBossStatsAPI.GetFight(info.id, meterType)
        if not session then return nil, "Boss stats are not ready yet." end
        caption = Plain(session.fight.name, "Boss Fight")
    else
        -- Read the native API outside combat without invoking its UI pipeline.
        local sessionType, id = window:GetSessionType(), window:GetSessionID()
        local ok
        if sessionType ~= nil then
            ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, sessionType, meterType)
            caption = sessionType == Enum.DamageMeterSessionType.Current and "Current Segment" or "Overall"
        elseif id then
            ok, session = pcall(C_DamageMeter.GetCombatSessionFromID, id, meterType)
            caption = "Fight #" .. id
            for _, entry in ipairs(ns.Sessions()) do
                if entry.sessionID == id then caption = Plain(entry.name, caption); break end
            end
        end
        if not ok or not session then return nil, "Combat stats are not ready yet." end
    end
    local ranked = {}
    local perSecond = meterType == Enum.DamageMeterType.Dps or meterType == Enum.DamageMeterType.Hps
    for _, source in ipairs(session.combatSources or {}) do
        local amount, rate = ns.Number(source.totalAmount), ns.Number(source.amountPerSecond)
        if amount and ns.Public(source.name) and type(source.name) == "string" then
            ranked[#ranked + 1] = { name = Plain(source.name), amount = amount, rate = rate or 0 }
        end
    end
    if #ranked == 0 then return nil, "There are no stats to announce." end
    table.sort(ranked, function(a, b)
        local av, bv = perSecond and a.rate or a.amount, perSecond and b.rate or b.amount
        if av ~= bv then return av > bv end
        return a.name < b.name
    end)
    limit = limit == 10 and 10 or 5
    local header = "[FBS] " .. caption .. " - " .. MetricName(meterType)
    local duration = ns.Number(session.durationSeconds)
    if duration and duration > 0 then header = header .. " [" .. SecondsToClock(duration) .. "]" end
    local lines = { Limit(header, 240) }
    for index = 1, math.min(limit, #ranked) do
        local row = ranked[index]
        local value = formatNumber(perSecond and row.rate or row.amount)
        if not perSecond and row.rate > 0 and meterType ~= Enum.DamageMeterType.Interrupts
            and meterType ~= Enum.DamageMeterType.Dispels and meterType ~= Enum.DamageMeterType.Deaths then
            value = string.format("%s (%s/s)", value, formatNumber(row.rate))
        end
        lines[#lines + 1] = Limit(string.format("%d. %s - %s", index, row.name, value), 240)
    end
    return lines
end

function ns.Announce(window, channel, limit)
    channel = channel or ns.ReportChannel()
    if not channel or not Available(channel) then
        print("Forever Boss Meter: Join the requested party or raid first.")
        return false
    end
    if pending or GetTime() - lastReport < 10 then
        print("Forever Boss Meter: Wait a few seconds before announcing again.")
        return false
    end
    local lines, err = ns.BuildReport(window, limit)
    if not lines then print("Forever Boss Meter: " .. err); return false end
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then print("Forever Boss Meter: Chat is not available."); return false end
    lastReport, pending = GetTime(), true
    local function Send(index)
        if InCombatLockdown() or not Available(channel) then pending = false; return end
        local ok = pcall(send, lines[index], channel)
        if not ok then
            pending = false
            print("Forever Boss Meter: The game blocked this announcement.")
            return
        end
        if index < #lines then C_Timer.After(0.7, function() Send(index + 1) end)
        else pending = false end
    end
    Send(1)
    return true
end
