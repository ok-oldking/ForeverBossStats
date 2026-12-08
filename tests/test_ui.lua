local ns, check, secret, setCombat, addSession, advance = ...
local function widget()
    local self = { scripts = {}, shown = true, width = 300, height = 100 }
    function self:SetScript(name, fn) self.scripts[name] = fn end
    function self:HookScript(name, fn) self.scripts[name] = fn end
    function self:SetPoint(...) self.point = { ... } end
    function self:ClearAllPoints() self.point = nil end
    function self:SetSize(width, height) self.width, self.height = width, height end
    function self:SetWidth(value) self.width = value end
    function self:SetHeight(value) self.height = value end
    function self:GetWidth() return self.width end
    function self:GetHeight() return self.height end
    function self:GetFrameLevel() return 1 end
    function self:SetFrameLevel(value) self.level = value end
    function self:SetText(value) assert(value ~= secret); self.text = value end
    function self:SetValue(value) assert(value ~= secret); self.value = value end
    function self:SetMinMaxValues(min, max) assert(max ~= secret); self.max = max end
    function self:SetStatusBarColor(...) self.color = { ... } end
    function self:Show() self.shown = true end
    function self:Hide() self.shown = false end
    function self:IsShown() return self.shown end
    function self:SetShown(value) self.shown = value end
    function self:SetAlpha(value) self.alpha = value end
    function self:GetAlpha() return self.alpha or 1 end
    function self:SetAtlas(value) self.atlas = value end
    function self:SetTexture(value) self.texture = value end
    function self:GetStatusBarTexture() return self.statusTexture end
    function self:GetVertexColor() return 1, 1, 1 end
    function self:SetVertexColor(...) self.color = { ... } end
    function self:SetTextScale(value) self.textScale = value end
    function self:GetTextScale() return self.textScale or 1 end
    function self:GetFont() return "TestFont.ttf", self.fontSize or 14, "OUTLINE" end
    function self:CreateTexture() return widget() end
    function self:CreateFontString() return widget() end
    function self:SetScrollChild(child) self.child = child end
    function self:SetVerticalScroll(offset) self.scroll = offset end
    self.SetAllPoints = function() end
    self.SetColorTexture = function() end
    self.SetJustifyH = function() end
    self.SetNormalTexture = function() end
    self.SetHighlightTexture = function() end
    self.RegisterForClicks = function() end
    self.SetStatusBarTexture = function() end
    self.EnableMouse = function() end
    self.EnableMouseWheel = function() end
    self.SetScale = function() end
    return self
end
AbbreviateLargeNumbers = function(value) return tostring(value) end
CreateColor = function(r, g, b)
    return { r = r, g = g, b = b, GetRGB = function() return r, g, b end,
        WrapTextInColorCode = function(_, text) return text end }
end
RAID_CLASS_COLORS = { DRUID = CreateColor(1, 0.5, 0) }
C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function(id) return id end }
Enum.DamageMeterStyle = { Default = 0, Bordered = 1, FullBackground = 2, Thin = 3 }
Enum.DamageMeterNumbers = { Minimal = 0, Compact = 1, Complete = 2 }
Enum.DamageMeterSourceDisplayType = { Ally = 0, Enemy = 1 }
DAMAGE_METER_STATUS_BAR_DEFAULT_COLOR = CreateColor(0.25, 0.65, 0.8)
DAMAGE_METER_STATUS_BAR_CREATURE_COLOR = CreateColor(1, 0, 0)
DAMAGE_METER_STATUS_BAR_ALLY_COLOR = CreateColor(0, 1, 0)
DAMAGE_METER_STATUS_BAR_ENEMY_COLOR = CreateColor(1, 0, 0)
DAMAGE_METER_ENTRY_FORMAT_COMPLETE = "%s (%s) %d%%"
DAMAGE_METER_ENTRY_FORMAT_COMPLETE_NO_PARENTHESIS = "%s %d%%"
DAMAGE_METER_ENTRY_FORMAT_COMPACT = "%s (%s)"
DAMAGE_METER_ENTRY_FORMAT_MINIMAL = "%s"
DAMAGE_METER_SOURCE_NAME = "%d. %s"
DAMAGE_METER_SPELL_ENTRY_UNIT = "%s (%s)"
DAMAGE_METER_SPELL_ENTRY_CREATURE = "%s (%s)"
GetClassAtlas = function(class) return "classicon-" .. class end
Round = function(value) return math.floor(value + 0.5) end
SecondsFormatterMixin = {
    Init = function() end, SetDesiredUnitCount = function() end, SetMinInterval = function() end,
    Format = function(_, value) return tostring(value) end,
}
SecondsFormatter = { Abbreviation = { OneLetter = 1 }, Interval = { Seconds = 1 } }
CreateFromMixins = function(mixin) return setmetatable({}, { __index = mixin }) end
if BLIZZARD_ENTRY_PATH then
    assert(loadfile(BLIZZARD_ENTRY_PATH))()
end
CreateFrame = function(_, _, _, template)
    local row = widget()
    row.template = template
    if template == "DamageMeterSourceEntryTemplate" or template == "DamageMeterSpellEntryTemplate" then
        row.Icon = widget(); row.Icon.Icon = widget()
        row.StatusBar = widget()
        row.StatusBar.Name, row.StatusBar.Value = widget(), widget()
        row.StatusBar.Background, row.StatusBar.BackgroundEdge = widget(), widget()
        row.StatusBar.BackgroundRegions = { row.StatusBar.Background, row.StatusBar.BackgroundEdge }
        row.StatusBar.statusTexture = widget()
        if BLIZZARD_ENTRY_PATH then
            for key, value in pairs(DamageMeterEntryMixin) do row[key] = value end
            local mixin = template == "DamageMeterSpellEntryTemplate" and DamageMeterSpellEntryMixin or DamageMeterSourceEntryMixin
            for key, value in pairs(mixin) do row[key] = value end
        else
            row.GetName = function(self) return self.StatusBar.Name end
            row.GetValue = function(self) return self.StatusBar.Value end
            row.GetIcon = function(self) return self.Icon.Icon end
            row.GetStatusBar = function(self) return self.StatusBar end
            row.SetUseClassColor = function(self, value) self.isClassColorDesired = value end
            row.SetBarHeight = row.SetHeight
            row.SetTextScale = function(self, value) self:GetName():SetTextScale(value) end
            row.SetShowBarIcons = function(self, value) self.showBarIcons = value end
            row.SetStyle = function(self, value) self.style = value end
            row.SetNumberDisplayType = function(self, value) self.numberDisplayType = value end
            row.SetBackgroundAlpha = function(self, value) self.backgroundAlpha = value end
            row.Init = function(self, data)
                self.specIconID = data.specIconID
                self:GetName():SetText(data.spellID and C_Spell.GetSpellName(data.spellID) or string.format("%d. %s", data.index, data.name))
                self:GetStatusBar():SetValue(data.totalAmount)
                self:GetIcon():SetAtlas(GetClassAtlas(data.classFilename))
            end
        end
    end
    return row
end
local nativeCalls = 0
local nativeGetSession = function()
    nativeCalls = nativeCalls + 1
    return { native = true, combatSources = { { name = secret, totalAmount = secret } } }
end
local nativeGetSource = function() return { native = true } end
local source = { GetCombatSessionSource = nativeGetSource }
local window = widget()
window.type, window.meterType = 1, 0
window.nativeDropdown, window.scrollBox = widget(), widget()
window.GetSessionDropdown = function(self) return self.nativeDropdown end
window.GetScrollBox = function(self) return self.scrollBox end
window.GetSourceWindow = function() return source end
window.GetCombatSession = nativeGetSession
window.GetDamageMeterType = function(self) return self.meterType end
window.GetSessionType = function(self) return self.type end
window.GetSessionID = function(self) return self.id end
window.GetBarHeight = function(self) return self.barHeight or 20 end
window.GetBarSpacing = function() return 2 end
window.GetTextScale = function(self) return self.textScale or 1 end
window.GetStyle = function(self) return self.barStyle or Enum.DamageMeterStyle.Default end
window.GetNumberDisplayType = function(self) return self.numbers or Enum.DamageMeterNumbers.Compact end
window.ShouldShowBarIcons = function(self) return self.icons ~= false end
window.ShouldUseClassColor = function(self) return self.classColors ~= false end
window.GetBackgroundAlpha = function() return 0.7 end
window.SetStyle = function(self, value) self.barStyle = value end
window.SetNumberDisplayType = function(self, value) self.numbers = value end
window.SetShowBarIcons = function(self, value) self.icons = value end
window.SetUseClassColor = function(self, value) self.classColors = value end
window.SetBarHeight = function(self, value) self.barHeight = value end
window.SetTextScale = function(self, value) self.textScale = value end
window.scrollBox:SetAlpha(0.65)
window.IsEditing = function(self) return self.editing end
window.IsMinimized = function(self) return self.minimized end
window.SetSession = function(self, sessionType, id)
    self.type, self.id = sessionType, id
    self:Refresh()
end
local nativeRefresh = function(self) self.lastSession = self:GetCombatSession() end
window.Refresh = nativeRefresh
window.SetDamageMeterType = function(self, meterType) self.meterType = meterType; self:Refresh() end
window.RefreshLayout = function() end
window.SetMinimized = function(self, minimized) self.minimized = minimized end
DamageMeter = {
    windowDataList = {},
    ForEachSessionWindow = function(_, fn) fn(window) end,
    GetSessionWindow = function() return window end,
    SetupSessionWindow = function() end,
    SetSessionWindowSessionID = function(self, target, sessionType, id) target:SetSession(sessionType, id) end,
}
local root = { entries = {} }
function root:CreateTitle(text) self.entries[#self.entries + 1] = { title = text } end
function root:CreateDivider() end
function root:CreateRadio(text, selected, action)
    self.entries[#self.entries + 1] = { text = text, selected = selected, action = action }
end
function root:CreateButton(text, action) self.entries[#self.entries + 1] = { text = text, action = action } end
MenuUtil = { CreateContextMenu = function(owner, fn) root.entries = {}; fn(owner, root) end }
assert(loadfile(ADDON_PATH .. "/UI.lua"))("ForeverBossStats", ns)
ns.Install()
local info = ns.windows[window]
local function openMenu() info.button.scripts.OnClick(info.button) end
local function menuEntry(text)
    for _, entry in ipairs(root.entries) do if entry.text == text then return entry end end
    error("missing menu entry: " .. text)
end

check("native session and spell data getters are never replaced", function()
    assert(window.GetCombatSession == nativeGetSession)
    assert(source.GetCombatSessionSource == nativeGetSource)
    assert(window.Refresh == nativeRefresh)
end)
check("normal combat refresh does not touch restricted source values", function()
    setCombat(true)
    window:Refresh()
    assert(window.lastSession.native and window.lastSession.combatSources[1].name == secret)
    assert(not info.panel)
    setCombat(false)
end)
check("skull menu includes normal, individual, kills, and all-boss views", function()
    assert(info.button.point[2] == window.nativeDropdown)
    openMenu()
    local count = 0
    for _, entry in ipairs(root.entries) do
        if entry.text and entry.text:find("%(#%d+%)") then count = count + 1 end
    end
    assert(count == 4)
    menuEntry("Normal Combat Stats")
    menuEntry("Successful Boss Fights")
    menuEntry("All Boss Fights")
end)
check("all-boss view renders owned rows without calling native pipeline", function()
    local before = nativeCalls
    menuEntry("All Boss Fights").action()
    assert(info.mode == "all" and info.panel:IsShown())
    assert(info.rows[1].data.totalAmount == 540)
    assert(info.rows[1]:GetName().text == "1. Player 1")
    assert(info.rows[1]:GetStatusBar().value == 540)
    assert(nativeCalls == before and window.type == 1 and not window.id)
    assert(window.GetCombatSession == nativeGetSession)
    assert(window.scrollBox:GetAlpha() == 0)
end)
check("boss rows use native templates with safe class icons and native text scale", function()
    local row = info.rows[1]
    assert(row.template == "DamageMeterSourceEntryTemplate")
    assert(row.specIconID == 0 and row:GetIcon().atlas == "classicon-DRUID")
    assert(row:GetName():GetTextScale() == 1 and row.backgroundAlpha == 0.7)
    assert(not info.heading:IsShown())
end)
check("Edit Mode style and icon settings update boss rows", function()
    for _, style in pairs(Enum.DamageMeterStyle) do
        window:SetStyle(style)
        assert(info.rows[1].style == style)
    end
    window:SetStyle(Enum.DamageMeterStyle.Default)
    window:SetShowBarIcons(false)
    assert(not info.rows[1].showBarIcons)
    window:SetShowBarIcons(true)
    assert(info.rows[1].showBarIcons)
    window:SetUseClassColor(false)
    assert(not info.rows[1].isClassColorDesired)
    window:SetUseClassColor(true)
end)
check("short configured rows grow and class icons fit inside the fill", function()
    window:SetBarHeight(15)
    local row = info.rows[1]
    assert(row:GetHeight() == 24)
    assert(row.Icon:GetWidth() == 22 and row.Icon:GetHeight() == 22)
    assert(info.rows[2].point[3] == -26)
    assert(info.contentHeight == #info.rows * 26)
    window:SetBarHeight(32)
    assert(row:GetHeight() == 32 and row.Icon:GetHeight() == 30)
    window:SetBarHeight(20)
end)
check("large text expands row height without cropping its icon", function()
    window:SetTextScale(2)
    local row = info.rows[1]
    assert(row:GetHeight() >= 34 and row.Icon:GetHeight() == row:GetHeight() - 2)
    window:SetTextScale(1)
end)
check("bar widths follow resizing even when fight data is unchanged", function()
    info.scroller:SetWidth(425)
    info.scroller.scripts.OnSizeChanged()
    advance(0)
    assert(info.content:GetWidth() == 425 and info.rows[1]:GetWidth() == 425)
    info.scroller:SetWidth(300)
    info.scroller.scripts.OnSizeChanged()
    advance(0)
    assert(info.rows[1]:GetWidth() == 300)
end)
if BLIZZARD_ENTRY_PATH then
    check("native number formatting honors Minimal, Compact, and Complete", function()
        window:SetNumberDisplayType(Enum.DamageMeterNumbers.Minimal)
        assert(info.rows[1]:GetValue().text == "540")
        window:SetNumberDisplayType(Enum.DamageMeterNumbers.Compact)
        assert(info.rows[1]:GetValue().text:find("(", 1, true))
        window:SetNumberDisplayType(Enum.DamageMeterNumbers.Complete)
        assert(info.rows[1]:GetValue().text:find("73%%"))
        window:SetNumberDisplayType(Enum.DamageMeterNumbers.Compact)
    end)
end
check("changing meter category updates only the owned view after native refresh", function()
    menuEntry("All Boss Fights").action()
    window:SetDamageMeterType(Enum.DamageMeterType.Dps)
    assert(info.panel:IsShown() and info.rows[1].data.totalAmount == 540)
    assert(window.lastSession.native and window.Refresh == nativeRefresh)
    window:SetDamageMeterType(Enum.DamageMeterType.DamageDone)
end)
check("successful-boss view excludes wipes", function()
    menuEntry("Successful Boss Fights").action()
    assert(info.mode == "kills" and info.rows[1].data.totalAmount == 380)
    assert(info.rows[2].data.totalAmount == 150)
end)
check("original filter closes owned panel and stays native", function()
    DamageMeter:SetSessionWindowSessionID(window, 1, nil)
    assert(not info.mode and not info.id and not info.panel:IsShown())
    assert(window.lastSession.native and window.GetCombatSession == nativeGetSession)
    assert(source.GetCombatSessionSource == nativeGetSource)
    assert(window.scrollBox:GetAlpha() == 0.65)
end)
check("individual boss view preserves the native session selection", function()
    openMenu()
    local before = nativeCalls
    for _, entry in ipairs(root.entries) do
        if entry.text and entry.text:find("%(#2%)") then entry.action(); break end
    end
    assert(info.id == 2 and not info.mode and info.panel:IsShown())
    assert(info.rows[1].data.totalAmount == 300)
    assert(window.type == 1 and not window.id and nativeCalls == before)
end)
check("normal option hides boss UI without refreshing native combat data", function()
    local before = nativeCalls
    menuEntry("Normal Combat Stats").action()
    assert(not info.mode and not info.id and not info.panel:IsShown())
    assert(nativeCalls == before)
end)
check("owned boss views render cached names safely during combat", function()
    setCombat(true)
    menuEntry("All Boss Fights").action()
    assert(info.rows[1]:GetName().text == "1. Player 1")
    assert(info.rows[1].data.totalAmount == 540)
    setCombat(false)
end)
check("spell view reads owned details and returns by clicking row", function()
    menuEntry("All Boss Fights").action()
    info.rows[1].scripts.OnClick()
    assert(info.source and info.rows[1]:GetName().text:find("Spell 123", 1, true))
    assert(info.rows[1].template == "DamageMeterSpellEntryTemplate")
    assert(info.rows[1].data.totalAmount == 600)
    info.rows[1].scripts.OnClick()
    assert(not info.source and info.rows[1]:GetName().text == "1. Player 1")
end)
check("edit mode hides the owned panel without replacing native preview", function()
    window.editing = true
    ns.Render(window)
    assert(not info.panel:IsShown() and window:GetCombatSession().native)
    assert(window.scrollBox:GetAlpha() == 0.65)
    window.editing = false
    ns.Render(window)
    assert(info.panel:IsShown())
end)
check("minimizing hides the owned panel", function()
    window:SetMinimized(true)
    assert(not info.panel:IsShown())
    window:SetMinimized(false)
    assert(info.panel:IsShown())
end)
check("first combat update can follow encounter start for an existing ID", function()
    local before = #ns.Fights()
    addSession(7, "Event Ordering Boss", 1, {120})
    ns.StartEncounter(107, "Event Ordering Boss")
    ns.SessionUpdated(7)
    advance(10)
    ns.EndEncounter(107, "Event Ordering Boss", 1)
    advance(2.1)
    assert(#ns.Fights() == before + 1)
end)
check("native reset clears classifications and owned rows", function()
    ns.Reset()
    assert(#ns.Fights() == 0 and ns.Aggregate("all", 0).totalAmount == 0)
    assert(next(ns.snapshots) == nil and not info.rows[1]:IsShown())
end)
