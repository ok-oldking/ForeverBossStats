local ns = {}
local now, combat, apiCalls = 0, false, 0
local sessions, data, timers = {}, {}, {}
local frames = {}
local secret = setmetatable({}, { __add = function() error("secret arithmetic") end })
issecretvalue = function(v) return v == secret end
GetTime = function() return now end
InCombatLockdown = function() return combat end
Enum = { DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Deaths = 3 },
    DamageMeterSessionType = { Overall = 0, Current = 1 } }
ScrollBoxConstants = { DiscardScrollPosition = false, RetainScrollPosition = true }
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end }
local function advance(seconds)
    local untilTime = now + seconds
    while true do
        table.sort(timers, function(a, b) return a.at < b.at end)
        if not timers[1] or timers[1].at > untilTime then break end
        local timer = table.remove(timers, 1)
        now = timer.at
        timer.fn()
    end
    now = untilTime
end
SecondsToClock = function(seconds) return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60) end
SlashCmdList = {}
local function widget()
    return {
        scripts = {},
        RegisterEvent = function() end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        HookScript = function(self, name, fn) self.scripts[name] = fn end,
        SetPoint = function(self, ...) self.point = { ... } end,
        ClearAllPoints = function(self) self.point = nil end,
        SetSize = function(self, w, h) self.width, self.height = w, h end,
        SetText = function(self, value) self.text = value end,
        SetNormalTexture = function() end, SetHighlightTexture = function() end,
    }
end
CreateFrame = function()
    local frame = widget()
    frames[#frames + 1] = frame
    return frame
end
hooksecurefunc = function(object, name, callback)
    local original = object[name]
    assert(type(original) == "function", "missing native method: " .. name)
    object[name] = function(...)
        local result = original(...)
        callback(...)
        return result
    end
end
C_DamageMeter = {
    GetAvailableCombatSessions = function() return sessions end,
    GetCombatSessionFromID = function(id, meterType)
        assert(not combat, "native combat data read while locked")
        apiCalls = apiCalls + 1
        return data[id] and data[id][meterType]
    end,
    GetCombatSessionSourceFromID = function(id, meterType, guid)
        assert(not combat, "spell data read while locked")
        apiCalls = apiCalls + 1
        local total = id == 2 and 300 or 100
        return { totalAmount = total, combatSpells = {
            { spellID = 123, totalAmount = total, overkillAmount = 5,
                combatSpellDetails = { unitName = "Boss", amount = total } }
        } }
    end,
}
assert(loadfile(ADDON_PATH .. "/Core.lua"))("ForeverBossStats", ns)
ns.Initialize()
assert(loadfile(ADDON_PATH .. "/API.lua"))("ForeverBossStats", ns)
assert(loadfile(ADDON_PATH .. "/Announce.lua"))("ForeverBossStats", ns)

local passed = 0
local function check(label, fn)
    fn()
    passed = passed + 1
    print("PASS " .. label)
end
local function addSession(id, name, duration, amounts)
    sessions[#sessions + 1] = { sessionID = id, name = name, durationSeconds = duration }
    data[id] = {}
    for _, meterType in pairs(Enum.DamageMeterType) do
        local sources, total = {}, 0
        for index, amount in ipairs(amounts or {100}) do
            sources[#sources + 1] = { sourceGUID = "Player-" .. index, name = "Player " .. index,
                classFilename = "DRUID", totalAmount = amount, amountPerSecond = amount / math.max(1, duration),
                isLocalPlayer = index == 1, specIconID = secret }
            total = total + amount
        end
        data[id][meterType] = { totalAmount = total, combatSources = sources, durationSeconds = duration }
    end
end
local function fight(encounterID, id, name, seconds, success, amounts)
    ns.StartEncounter(encounterID, name)
    addSession(id, name, seconds, amounts)
    combat = true
    ns.SessionUpdated(id)
    advance(seconds)
    ns.EndEncounter(encounterID, name, success)
    combat = false
    advance(2.1)
end
check("old trash is not backfilled", function()
    addSession(1, "Trash", 20, {9999})
    ns.Capture()
    assert(#ns.Fights() == 0)
end)
check("kill tracked and wipe excluded from successful fights", function()
    fight(100, 2, "Boss One", 30, 1, {300, 150})
    fight(101, 3, "Boss Two", 10, 0, {100, 50})
    assert(#ns.Fights() == 2 and #ns.Fights("kills") == 1)
    assert(ns.Fights()[1].session.sessionID == 3)
end)
check("all-boss totals exclude trash and recompute weighted DPS", function()
    local all = ns.Aggregate("all", 0)
    assert(all.totalAmount == 600 and all.maxAmount == 400)
    assert(all.durationSeconds == 40 and #all.combatSources == 2)
    assert(all.combatSources[1].totalAmount == 400 and all.combatSources[1].amountPerSecond == 10)
    local kills = ns.Aggregate("kills", 1)
    assert(kills.totalAmount == 450 and kills.durationSeconds == 30)
    assert(kills.combatSources[1].amountPerSecond == 10)
end)
check("combined spells and targets retain native data shape", function()
    local spells = ns.AggregateSpells("all", 0, "Player-1")
    assert(#spells.combatSpells == 1 and spells.totalAmount == 400)
    assert(spells.combatSpells[1].totalAmount == 400 and spells.combatSpells[1].amountPerSecond == 10)
    assert(spells.combatSpells[1].combatSpellDetails.unitName == "Boss")
end)
check("combat uses cached totals and cached spells with no API reads", function()
    combat = true
    local before = apiCalls
    ns.Capture()
    assert(ns.Aggregate("all", 0).totalAmount == 600)
    assert(ns.AggregateSpells("all", 0, "Player-1").totalAmount == 400)
    assert(ns.AggregateSpells("all", 0, "Player-2").totalAmount == 0)
    assert(apiCalls == before)
    combat = false
end)
check("secret totals are rejected without arithmetic", function()
    data[2][2].totalAmount = secret
    ns.snapshots[2][2] = nil
    ns.Capture()
    assert(ns.snapshots[2][2] == nil)
end)
check("native tables are not mutated by aggregation", function()
    local all = ns.Aggregate("all", 0)
    all.combatSources[1].totalAmount = -1
    assert(data[2][0].combatSources[1].totalAmount == 300)
    assert(ns.Aggregate("all", 0).combatSources[1].totalAmount == 400)
end)
check("metadata survives addon reinitialization", function()
    ns.snapshots = {}
    ns.Initialize()
    ns.Capture()
    assert(#ns.Fights("kills") == 1 and ns.Aggregate("all", 0).totalAmount == 600)
end)
check("deaths retain separate native recap rows", function()
    assert(#ns.Aggregate("all", Enum.DamageMeterType.Deaths).combatSources == 4)
end)
check("segment created immediately before encounter start is associated", function()
    addSession(4, "Boss Three", 1, {80})
    ns.CurrentSessionUpdated()
    ns.StartEncounter(102, "Boss Three")
    advance(8)
    sessions[#sessions].durationSeconds = 9
    for _, value in pairs(data[4]) do value.durationSeconds = 9 end
    ns.EndEncounter(102, "Boss Three", 1)
    advance(2.1)
    assert(#ns.Fights("kills") == 2)
end)
check("old short attempts are not reassigned to the next encounter", function()
    local oldDuration = sessions[#sessions].durationSeconds
    sessions[#sessions].durationSeconds = 1
    advance(5)
    ns.StartEncounter(999, "Unrelated Boss")
    advance(8)
    ns.EndEncounter(999, "Unrelated Boss", 0)
    advance(2.1)
    sessions[#sessions].durationSeconds = oldDuration
    assert(#ns.Fights("kills") == 2)
end)
check("late segment resolves by boss name and encounter duration", function()
    ns.StartEncounter(103, "Late Boss")
    advance(12)
    ns.EndEncounter(103, "Late Boss", 0)
    addSession(5, "Late Boss", 12, {60})
    advance(2.1)
    assert(#ns.Fights() == 4)
end)
check("trash created after encounter end is not captured", function()
    ns.StartEncounter(104, "No Segment Boss")
    advance(12)
    ns.EndEncounter(104, "No Segment Boss", 0)
    addSession(6, "Trash After Boss", 12, {999})
    advance(2.1)
    assert(#ns.Fights() == 4)
end)
check("reused IDs with different names or durations are excluded", function()
    local name, duration = sessions[2].name, sessions[2].durationSeconds
    sessions[2].name = "Different Fight"
    assert(#ns.Fights("kills") == 1)
    sessions[2].name, sessions[2].durationSeconds = name, 1
    assert(#ns.Fights("kills") == 1)
    sessions[2].durationSeconds = duration
end)

assert(loadfile(ADDON_PATH .. "/tests/test_ui.lua"))(ns, check, secret,
    function(value) combat = value end, addSession, advance)
assert(loadfile(ADDON_PATH .. "/tests/test_api.lua"))(ns, check, secret,
    function(value) combat = value end, addSession, advance,
    function() return apiCalls end, sessions)
assert(loadfile(ADDON_PATH .. "/tests/test_announce.lua"))(ns, check, secret,
    function(value) combat = value end, addSession, advance)
print(string.format("%d behavior checks passed", passed))
