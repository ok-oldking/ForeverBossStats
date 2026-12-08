local ns, check, secret, setCombat, addSession, advance = ...
local window, info = next(ns.windows)
local party, raid, instance = true, false, false
LE_PARTY_CATEGORY_INSTANCE = 2
IsInGroup = function(category) return category == 2 and instance or category == nil and party end
IsInRaid = function() return raid end
local sent = {}
C_ChatInfo = { SendChatMessage = function(message, channel)
    assert(not InCombatLockdown())
    sent[#sent + 1] = { message = message, channel = channel }
end }
local function record(id, duration, success, amounts)
    ns.StartEncounter(id, "Report Boss")
    addSession(id, "Report Boss", duration, amounts)
    ns.SessionUpdated(id)
    advance(duration)
    ns.EndEncounter(id, "Report Boss", success)
    advance(2.1)
end
record(20, 20, 1, {1000, 500})
record(21, 10, 0, {200, 100})
info.mode, info.id = "all", nil
check("announcements describe the selected boss view and category", function()
    local lines = ns.BuildReport(window, 5)
    assert(#lines == 3 and lines[1]:find("All Boss Fights", 1, true))
    assert(lines[2]:find("Player 1", 1, true) and lines[2]:find("1200", 1, true))
    info.mode = "kills"
    lines = ns.BuildReport(window, 5)
    assert(lines[1]:find("Successful Boss Fights", 1, true) and lines[2]:find("1000", 1, true))
    info.mode = "all"
end)
check("announce button sends party report only when clicked", function()
    assert(info.announce and #sent == 0)
    info.announce.scripts.OnClick(info.announce, "LeftButton")
    advance(2)
    assert(#sent == 3 and sent[1].channel == "PARTY" and sent[3].channel == "PARTY")
end)
check("cooldown prevents duplicate announcements", function()
    assert(not ns.Announce(window, "PARTY", 5))
    assert(#sent == 3)
    advance(10)
end)
check("raid and instance groups route to their own chat channels", function()
    raid = true
    assert(ns.ReportChannel() == "RAID" and ns.Announce(window))
    advance(12)
    assert(sent[4].channel == "RAID")
    instance = true
    assert(ns.ReportChannel() == "INSTANCE_CHAT" and ns.Announce(window))
    advance(12)
    assert(sent[7].channel == "INSTANCE_CHAT")
    raid, instance = false, false
end)
check("combat and unavailable group channels never send", function()
    local before = #sent
    setCombat(true)
    assert(not ns.Announce(window, "PARTY", 5))
    setCombat(false)
    party = false
    assert(not ns.Announce(window, "PARTY", 5))
    assert(not ns.Announce(window, "RAID", 5))
    assert(not ns.Announce(window, "WHISPER", 5))
    assert(#sent == before)
    party = true
end)
check("leaving the group cancels remaining report lines", function()
    local before = #sent
    assert(ns.Announce(window, "PARTY", 5))
    party = false
    advance(12)
    assert(#sent == before + 1)
    party = true
end)
check("incomplete boss totals are not announced", function()
    local snapshot = ns.snapshots[20][0]
    ns.snapshots[20][0] = nil
    assert(ns.BuildReport(window) == nil)
    ns.snapshots[20][0] = snapshot
end)
check("normal native sessions support top 5 and 10 without changing the meter", function()
    info.mode, info.id = nil, nil
    C_DamageMeter.GetCombatSessionFromType = function()
        local sources = { { name = secret, totalAmount = 999999 } }
        for index = 1, 12 do
            sources[#sources + 1] = { name = string.rep("玩家", 70) .. index,
                totalAmount = 1000 - index, amountPerSecond = 50 }
        end
        return { combatSources = sources, durationSeconds = 20 }
    end
    local lines = ns.BuildReport(window, 5)
    assert(#lines == 6 and lines[1]:find("Current Segment", 1, true))
    for _, line in ipairs(lines) do assert(#line <= 240) end
    assert(#ns.BuildReport(window, 10) == 11)
end)
check("right-click menu honors the selected channel and report length", function()
    local originalMenu, choices = MenuUtil, {}
    MenuUtil = { CreateContextMenu = function(owner, build)
        build(owner, { CreateTitle = function() end,
            CreateButton = function(_, name, action) choices[name] = action end })
    end }
    info.announce.scripts.OnClick(info.announce, "RightButton")
    assert(choices["Raid - Top 5"] and choices["Party - Top 10"])
    local before = #sent
    choices["Party - Top 10"]()
    advance(8)
    assert(#sent == before + 11 and sent[before + 1].channel == "PARTY")
    MenuUtil = originalMenu
end)
