local _, ns = ...
ns.windows = {}
ns.snapshots = {}
ns.spells = {}
local db, active, pending
local recentSessionID, recentSessionAt

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
end
ns.Public = Public

local function Number(value)
    if Public(value) and type(value) == "number" then return value end
end
ns.Number = Number

local function Copy(value)
    local result = {}
    for key, item in pairs(value) do result[key] = item end
    return result
end
ns.Copy = Copy

function ns.Sessions()
    if not C_DamageMeter or not C_DamageMeter.GetAvailableCombatSessions then return {} end
    local ok, sessions = pcall(C_DamageMeter.GetAvailableCombatSessions)
    return ok and sessions or {}
end

local function Newest(sessions)
    local newest
    for _, session in ipairs(sessions) do
        if not newest or session.sessionID > newest.sessionID then newest = session end
    end
    return newest
end

local function Changed()
    ns.revision = (ns.revision or 0) + 1
    ns.spells = {}
    if ns.RefreshWindows then ns.RefreshWindows() end
    if ns.NotifyAPIChanged then ns.NotifyAPIChanged() end
end

function ns.Initialize()
    ForeverBossStatsDB = ForeverBossStatsDB or {}
    db = ForeverBossStatsDB
    if db.version ~= 1 then
        db.version, db.fights = 1, {}
    end
    db.fights = db.fights or {}
    ns.ready = true
    if ns.NotifyAPIChanged then ns.NotifyAPIChanged() end
end

-- Session IDs are owned by Blizzard. Never invent IDs or alter the native API.
-- Check the saved name and duration as well, to reject IDs reused after a reset.
function ns.Fights(mode)
    local result = {}
    if not db then return result end
    for _, session in ipairs(ns.Sessions()) do
        local fight = db.fights[session.sessionID]
        if fight and (not fight.sessionName or fight.sessionName == session.name)
            and (not fight.duration or not session.durationSeconds
                or math.abs(fight.duration - session.durationSeconds) < 3)
            and (mode ~= "kills" or fight.success) then
            result[#result + 1] = { session = session, fight = fight }
        end
    end
    table.sort(result, function(a, b) return a.session.sessionID > b.session.sessionID end)
    return result
end

local function Bind(encounter, id)
    if id and id > 0 then encounter.ids[id] = true end
end

function ns.StartEncounter(id, name)
    if not db or not Public(id) or not Public(name) then return end
    local sessions = ns.Sessions()
    local newest = Newest(sessions)
    active = { encounterID = id, name = name, started = GetTime(), ids = {},
        baseline = newest and newest.sessionID or 0 }
    -- ENCOUNTER_START can follow the creation of the first combat segment.
    -- Only take that existing segment when it has just started.
    if newest and newest.sessionID == recentSessionID and recentSessionAt
        and GetTime() - recentSessionAt <= 3 then
        Bind(active, newest.sessionID)
    end
end

function ns.SessionUpdated(id)
    if not active or not Number(id) or id <= 0 then return end
    -- The first update may arrive after ENCOUNTER_START even though its ID was
    -- already in the session list when the encounter began.
    if id >= active.baseline then Bind(active, id) end
end

function ns.CurrentSessionUpdated()
    local sessions = ns.Sessions()
    local newest = Newest(sessions)
    if newest then recentSessionID, recentSessionAt = newest.sessionID, GetTime() end
    if not active then return end
    for _, session in ipairs(sessions) do
        if session.sessionID > active.baseline then Bind(active, session.sessionID) end
    end
end

local function ResolvePending()
    if not pending or not db then return end
    local encounter = pending
    local found = false
    for _, session in ipairs(ns.Sessions()) do
        local duration = Number(session.durationSeconds)
        -- Some clients publish the boss segment only after ENCOUNTER_END.
        -- Require both its encounter name and matching elapsed time in that case.
        local delayed = session.sessionID > encounter.baseline and session.name == encounter.name
            and duration and math.abs(duration - encounter.elapsed) <= 5
        if encounter.ids[session.sessionID] or delayed then
            db.fights[session.sessionID] = { encounterID = encounter.encounterID,
                name = encounter.name, success = encounter.success,
                sessionName = session.name, duration = duration }
            ns.snapshots[session.sessionID] = nil
            found = true
        end
    end
    if found then Changed() end
end

function ns.EndEncounter(id, name, success)
    if not active or not Public(id) or active.encounterID ~= id then return end
    active.elapsed = GetTime() - active.started
    active.success = Public(success) and success == 1
    pending, active = active, nil
    ResolvePending()
    local encounter = pending
    -- Capture final totals after the meter's own event handlers have run.
    for _, delay in ipairs({ 0.3, 1, 2 }) do
        C_Timer.After(delay, function()
            if pending ~= encounter then return end
            ResolvePending()
            ns.Capture()
            if delay == 2 then pending = nil end
        end)
    end
end

local function SourceKey(source)
    if Public(source.sourceGUID) and source.sourceGUID then return "g:" .. source.sourceGUID end
    if Number(source.sourceCreatureID) and source.sourceCreatureID > 0 then
        return "c:" .. source.sourceCreatureID
    end
    if Public(source.name) and type(source.name) == "string" then
        return "n:" .. source.name .. ":" .. (source.classFilename or "")
    end
end
ns.SourceKey = SourceKey

local function ReadSession(id, meterType)
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromID, id, meterType)
    if not ok or not session or not Number(session.totalAmount) then return end
    local result = { combatSources = {}, totalAmount = session.totalAmount,
        durationSeconds = Number(session.durationSeconds) }
    for _, source in ipairs(session.combatSources or {}) do
        if not Number(source.totalAmount) or not SourceKey(source) then return end
        result.combatSources[#result.combatSources + 1] = Copy(source)
    end
    return result
end

-- Arithmetic is limited to public, out-of-combat snapshots. During combat the
-- boss views remain on the last completed fights; the native meter stays live.
function ns.Capture()
    if not db or InCombatLockdown() or not C_DamageMeter then return end
    local alive, changed = {}, false
    local types = {}
    for name, value in pairs(Enum.DamageMeterType) do
        if type(value) == "number" and name ~= "Min" and name ~= "Max" then types[value] = true end
    end
    for _, entry in ipairs(ns.Fights()) do
        local id = entry.session.sessionID
        alive[id] = true
        local snapshots = ns.snapshots[id] or {}
        ns.snapshots[id] = snapshots
        for meterType in pairs(types) do
            if not snapshots[meterType] then
                local snapshot = ReadSession(id, meterType)
                if snapshot then snapshots[meterType], changed = snapshot, true end
            end
        end
    end
    for id in pairs(ns.snapshots) do
        if not alive[id] then ns.snapshots[id], ns.spells[id], changed = nil, nil, true end
    end
    -- Bound saved metadata to the native history too.
    local retained = {}
    for _, session in ipairs(ns.Sessions()) do retained[session.sessionID] = true end
    for id in pairs(db.fights) do
        if not retained[id] then db.fights[id], changed = nil, true end
    end
    if changed then Changed() end
end

function ns.Aggregate(mode, meterType)
    local result = { combatSources = {}, totalAmount = 0, maxAmount = 0, durationSeconds = 0 }
    local bySource = {}
    for _, entry in ipairs(ns.Fights(mode)) do
        local id = entry.session.sessionID
        local session = ns.snapshots[id] and ns.snapshots[id][meterType]
        if session then
            local duration = session.durationSeconds or entry.session.durationSeconds or entry.fight.duration or 0
            result.durationSeconds = result.durationSeconds + duration
            result.totalAmount = result.totalAmount + session.totalAmount
            for index, source in ipairs(session.combatSources) do
                -- Deaths retain individual recap entries instead of merging them.
                local key = meterType == Enum.DamageMeterType.Deaths and (id .. ":" .. index) or SourceKey(source)
                local row = bySource[key]
                if not row then
                    row = Copy(source)
                    row.totalAmount = 0
                    bySource[key] = row
                    result.combatSources[#result.combatSources + 1] = row
                end
                row.totalAmount = row.totalAmount + source.totalAmount
            end
        end
    end
    for _, source in ipairs(result.combatSources) do
        source.amountPerSecond = result.durationSeconds > 0 and source.totalAmount / result.durationSeconds or 0
        result.maxAmount = math.max(result.maxAmount, source.totalAmount)
    end
    table.sort(result.combatSources, function(a, b)
        if a.totalAmount ~= b.totalAmount then return a.totalAmount > b.totalAmount end
        return SourceKey(a) < SourceKey(b)
    end)
    return result
end

function ns.SessionSpells(id, meterType, guid, creatureID)
    local empty = { combatSpells = {}, totalAmount = 0, maxAmount = 0 }
    local sourceKey = Public(guid) and guid or Number(creatureID)
    if not sourceKey then return empty, false end
    local cache = ns.spells[id] or {}
    ns.spells[id] = cache
    local key = tostring(meterType) .. ":" .. tostring(sourceKey)
    if cache[key] then return cache[key], true end
    if InCombatLockdown() then return empty, false end
    local ok, value = pcall(C_DamageMeter.GetCombatSessionSourceFromID, id, meterType, guid, creatureID)
    if not ok or not value or not Number(value.totalAmount) then return empty, false end
    local result = { combatSpells = {}, totalAmount = value.totalAmount, maxAmount = 0 }
    for _, spell in ipairs(value.combatSpells or {}) do
        if not Number(spell.totalAmount) then return empty, false end
        result.combatSpells[#result.combatSpells + 1] = Copy(spell)
        result.maxAmount = math.max(result.maxAmount, spell.totalAmount)
    end
    cache[key] = result
    return result, true
end

-- Distinct targets remain distinct spell rows, as in Blizzard's breakdown.
function ns.AggregateSpells(mode, meterType, guid, creatureID)
    local result = { combatSpells = {}, totalAmount = 0, maxAmount = 0 }
    local bySpell, duration = {}, 0
    local sourceKey = Public(guid) and guid or Number(creatureID)
    if not sourceKey then return result end
    for _, entry in ipairs(ns.Fights(mode)) do
        local id = entry.session.sessionID
        local source = ns.SessionSpells(id, meterType, guid, creatureID)
        local snapshot = ns.snapshots[id] and ns.snapshots[id][meterType]
        if snapshot then duration = duration + (snapshot.durationSeconds or entry.session.durationSeconds or 0) end
        if source then
            result.totalAmount = result.totalAmount + source.totalAmount
            for _, spell in ipairs(source.combatSpells or {}) do
                local details = spell.combatSpellDetails or {}
                if Number(spell.totalAmount) and Public(spell.spellID) and Public(details.unitName)
                    and Public(spell.creatureName) then
                    local spellKey = tostring(spell.spellID) .. ":" .. (spell.creatureName or "") .. ":" .. (details.unitName or "")
                    local row = bySpell[spellKey]
                    if not row then
                        row = Copy(spell)
                        row.combatSpellDetails = Copy(details)
                        row.totalAmount, row.overkillAmount = 0, 0
                        bySpell[spellKey] = row
                        result.combatSpells[#result.combatSpells + 1] = row
                    end
                    row.totalAmount = row.totalAmount + spell.totalAmount
                    row.overkillAmount = row.overkillAmount + (Number(spell.overkillAmount) or 0)
                end
            end
        end
    end
    for _, row in ipairs(result.combatSpells) do
        row.amountPerSecond = duration > 0 and row.totalAmount / duration or 0
        result.maxAmount = math.max(result.maxAmount, row.totalAmount)
    end
    table.sort(result.combatSpells, function(a, b) return a.totalAmount > b.totalAmount end)
    return result
end

function ns.Reset()
    if db then db.fights = {} end
    active, pending = nil, nil
    recentSessionID, recentSessionAt = nil, nil
    ns.snapshots, ns.spells = {}, {}
    Changed()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ENCOUNTER_START", "ENCOUNTER_END",
    "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_RESET", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon == "ForeverBossStats" then ns.Initialize() end
        if addon == "Blizzard_DamageMeter" and ns.Install then ns.Install() end
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        if ns.Install then ns.Install() end
        C_Timer.After(1, ns.Capture)
    elseif event == "ENCOUNTER_START" then
        ns.StartEncounter(...)
    elseif event == "ENCOUNTER_END" then
        local id, name, _, _, success = ...
        ns.EndEncounter(id, name, success)
    elseif event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
        local _, id = ...
        ns.SessionUpdated(id)
    elseif event == "DAMAGE_METER_CURRENT_SESSION_UPDATED" then
        ns.CurrentSessionUpdated()
    elseif event == "DAMAGE_METER_RESET" then
        ns.Reset()
    elseif event == "PLAYER_REGEN_ENABLED" then
        C_Timer.After(0.2, function() ResolvePending(); ns.Capture() end)
    end
end)
