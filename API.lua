local _, ns = ...
local api = { API_VERSION = 1, ADDON_VERSION = "1.2.0" }
_G.ForeverBossStatsAPI = api

-- Consumers receive plain copies: no cache references, metatables, or secret
-- values escape through this API, including secret specialization icon IDs.
local function Export(value, seen)
    if not ns.Public(value) then return nil end
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" then return value end
    if kind ~= "table" then return nil end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local result = {}
    seen[value] = result
    for key, item in pairs(value) do
        if ns.Public(key) and (type(key) == "string" or type(key) == "number") then
            result[key] = Export(item, seen)
        end
    end
    return result
end

local function Filter(value)
    if not ns.Public(value) then return nil end
    if value == nil then return "all" end
    if value == "all" or value == "kills" then return value end
end

local function Metric(value)
    if not ns.Public(value) then return nil end
    if value == nil then value = Enum.DamageMeterType.DamageDone end
    for name, candidate in pairs(Enum.DamageMeterType) do
        if name ~= "Min" and name ~= "Max" and candidate == value then return value end
    end
end

local function ID(value)
    return ns.Public(value) and type(value) == "number" and value > 0 and value % 1 == 0
end

local function Ready()
    if not ns.ready then return nil, "not_ready" end
    return true
end

local function Entry(id)
    for _, entry in ipairs(ns.Fights()) do
        if entry.session.sessionID == id then return entry end
    end
end

local function Summary(entry)
    return Export({
        sessionID = entry.session.sessionID, encounterID = entry.fight.encounterID,
        name = entry.fight.name, sessionName = entry.session.name,
        success = entry.fight.success == true,
        outcome = entry.fight.success and "kill" or "wipe",
        durationSeconds = entry.session.durationSeconds or entry.fight.duration or 0,
    })
end

local function Stamp(result, meterType)
    result.meterType, result.revision = meterType, ns.revision or 0
    result.fromCache, result.inCombat = true, InCombatLockdown() == true
    return result
end

function api.IsReady()
    return ns.ready == true
end

function api.GetRevision()
    return ns.revision or 0
end

function api.GetFights(filter)
    local ready, err = Ready()
    if not ready then return nil, err end
    filter = Filter(filter)
    if not filter then return nil, "invalid_filter" end
    local result = {}
    for _, entry in ipairs(ns.Fights(filter)) do result[#result + 1] = Summary(entry) end
    return result
end

function api.GetFight(sessionID, meterType)
    local ready, err = Ready()
    if not ready then return nil, err end
    if not ID(sessionID) then return nil, "invalid_session_id" end
    meterType = Metric(meterType)
    if not meterType then return nil, "invalid_meter_type" end
    local entry = Entry(sessionID)
    if not entry then return nil, "not_found" end
    local snapshot = ns.snapshots[sessionID] and ns.snapshots[sessionID][meterType]
    if not snapshot then return nil, "data_not_ready" end
    local result = Stamp(Export(snapshot), meterType)
    result.sessionID, result.fight, result.complete = sessionID, Summary(entry), true
    result.durationSeconds = result.durationSeconds or result.fight.durationSeconds
    result.maxAmount = 0
    for _, source in ipairs(result.combatSources) do
        result.maxAmount = math.max(result.maxAmount, source.totalAmount)
    end
    return result
end

function api.GetTotals(filter, meterType)
    local ready, err = Ready()
    if not ready then return nil, err end
    filter = Filter(filter)
    if not filter then return nil, "invalid_filter" end
    meterType = Metric(meterType)
    if not meterType then return nil, "invalid_meter_type" end
    local result = Stamp(Export(ns.Aggregate(filter, meterType)), meterType)
    result.filter, result.sessionIDs, result.missingSessionIDs = filter, {}, {}
    local fights = ns.Fights(filter)
    for _, entry in ipairs(fights) do
        local id = entry.session.sessionID
        local list = ns.snapshots[id] and ns.snapshots[id][meterType] and result.sessionIDs or result.missingSessionIDs
        list[#list + 1] = id
    end
    result.fightCount, result.includedFightCount = #fights, #result.sessionIDs
    result.complete = #result.missingSessionIDs == 0
    return result
end

local function ValidSource(guid, creatureID)
    if not ns.Public(guid) or not ns.Public(creatureID) then return false end
    if guid ~= nil then return type(guid) == "string" and guid ~= "" end
    return ID(creatureID)
end

function api.GetFightSpells(sessionID, meterType, sourceGUID, sourceCreatureID)
    local ready, err = Ready()
    if not ready then return nil, err end
    if not ID(sessionID) then return nil, "invalid_session_id" end
    meterType = Metric(meterType)
    if not meterType then return nil, "invalid_meter_type" end
    if not ValidSource(sourceGUID, sourceCreatureID) then return nil, "invalid_source" end
    local entry = Entry(sessionID)
    if not entry then return nil, "not_found" end
    local value, available = ns.SessionSpells(sessionID, meterType, sourceGUID, sourceCreatureID)
    if not available then return nil, "data_not_ready" end
    local result = Stamp(Export(value), meterType)
    result.sessionID, result.fight, result.complete = sessionID, Summary(entry), true
    return result
end

function api.GetTotalSpells(filter, meterType, sourceGUID, sourceCreatureID)
    local ready, err = Ready()
    if not ready then return nil, err end
    filter = Filter(filter)
    if not filter then return nil, "invalid_filter" end
    meterType = Metric(meterType)
    if not meterType then return nil, "invalid_meter_type" end
    if not ValidSource(sourceGUID, sourceCreatureID) then return nil, "invalid_source" end
    local included, missing = {}, {}
    local fights = ns.Fights(filter)
    for _, entry in ipairs(fights) do
        local id = entry.session.sessionID
        local _, available = ns.SessionSpells(id, meterType, sourceGUID, sourceCreatureID)
        local list = available and included or missing
        list[#list + 1] = id
    end
    local result = Stamp(Export(ns.AggregateSpells(filter, meterType, sourceGUID, sourceCreatureID)), meterType)
    result.filter, result.sessionIDs, result.missingSessionIDs = filter, included, missing
    result.fightCount, result.includedFightCount, result.complete = #fights, #included, #missing == 0
    return result
end

local callbacks, queued = {}, false
function ns.NotifyAPIChanged()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        local listeners = {}
        for owner, callback in pairs(callbacks) do listeners[#listeners + 1] = { owner, callback } end
        local revision = api.GetRevision()
        for _, listener in ipairs(listeners) do
            local owner, callback = listener[1], listener[2]
            if callbacks[owner] == callback then
                local ok, err = pcall(callback, owner, revision)
                if not ok and geterrorhandler then pcall(geterrorhandler(), err) end
            end
        end
    end)
end

function api.RegisterCallback(owner, callback)
    if not ns.Public(owner) or (type(owner) ~= "string" and type(owner) ~= "table") then
        return nil, "invalid_owner"
    end
    if not ns.Public(callback) or type(callback) ~= "function" then return nil, "invalid_callback" end
    callbacks[owner] = callback
    if api.IsReady() then ns.NotifyAPIChanged() end
    return true
end

function api.UnregisterCallback(owner)
    if not ns.Public(owner) or (type(owner) ~= "string" and type(owner) ~= "table") then return false end
    local exists = callbacks[owner] ~= nil
    callbacks[owner] = nil
    return exists
end
