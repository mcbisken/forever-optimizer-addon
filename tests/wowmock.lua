-- A small stand-in for the WoW: Forever client: frames, events, timers, auras, spells.
MOCK = {
  now = 1000, combat = false, class = "MAGE", auras = {}, auraLock = false,
  weapon = { main = false, off = false, offWeapon = false }, inInstance = { true, "raid" },
  spells = {}, prints = {}, frames = {}, tickers = {}, afters = {},
}
MOCK.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })

function issecretvalue(v) return v == MOCK.SECRET end
function GetTime() return MOCK.now end
function InCombatLockdown() return MOCK.combat end
function UnitAffectingCombat() return MOCK.combat end
function UnitClassBase() return MOCK.class end
function IsInInstance() return MOCK.inInstance[1], MOCK.inInstance[2] end
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
-- Weapon enchants as WoW: Forever has them (C_PaperDollInfo); the old globals only in MOCK.oldWeaponApi.
C_PaperDollInfo = {
  GetTemporaryEnchantmentInfo = function(slot)
    if MOCK.weaponSecret then return MOCK.SECRET end
    local has = (slot == 16 and MOCK.weapon.main) or (slot == 17 and MOCK.weapon.off)
    if has then return { enchantID = 1, remainingTimeMs = 1, chargesRemaining = 0, hasExpirationTime = true } end
    return nil
  end,
  OffhandHasWeapon = function() return MOCK.weapon.offWeapon end,
}
MOCK.paperDoll = C_PaperDollInfo
function MOCK.oldWeaponApi(on)
  if on then
    C_PaperDollInfo = nil
    GetWeaponEnchantInfo = function() return MOCK.weapon.main, 0, 0, 0, MOCK.weapon.off, 0, 0, 0 end
    OffhandHasWeapon = function() return MOCK.weapon.offWeapon end
  else
    C_PaperDollInfo, GetWeaponEnchantInfo, OffhandHasWeapon = MOCK.paperDoll, nil, nil
  end
end
-- Spells you know: all, unless a test lists them.
C_SpellBook = {
  IsSpellKnownOrInSpellBook = function(id) return MOCK.known == nil or MOCK.known[id] == true end,
}
function print(...) local t = {}; for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end; table.insert(MOCK.prints, table.concat(t, " ")) end
function date(fmt) return "2026-12-17" end

C_UnitAuras = {
  GetAuraDataByIndex = function(unit, i, filter)
    if MOCK.auraLock then error("Auras cannot be accessed when secret while tainted") end
    return MOCK.auras[i]
  end,
}
C_Spell = {
  GetSpellName = function(id) return MOCK.spells[id] end,
  GetSpellTexture = function(id) return MOCK.spells[id] and ("icon" .. id) or nil end,
}
C_Timer = {
  NewTicker = function(sec, fn)
    local t = { fn = fn, cancelled = false }
    function t:Cancel() self.cancelled = true end
    table.insert(MOCK.tickers, t)
    return t
  end,
  After = function(sec, fn) table.insert(MOCK.afters, { at = MOCK.now + sec, fn = fn }) end,
}
UISpecialFrames = {}
SlashCmdList = {}

-- Widgets: every method exists (a no-op), the ones tests look at keep state.
local Widget = {}
Widget.__index = function(self, k)
  local m = rawget(Widget, k)
  if m then return m end
  return function() end
end
function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function Widget:Hide() self.shown = false end
function Widget:IsShown() return self.shown end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:SetChecked(v) self.checked = v and true or false end
function Widget:GetChecked() return self.checked end
function Widget:Enable() self.enabled = true end
function Widget:Disable() self.enabled = false end
function Widget:IsEnabled() return self.enabled end
function Widget:SetTexture(t) self.texture = t end
function Widget:RegisterEvent(e) self.events[e] = true end
function Widget:RegisterUnitEvent(e, unit) self.unitEvents[e] = unit end
function Widget:EnableMouse(on) self.mouse = on and true or false end
function Widget:GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
function Widget:CreateFontString() return MOCK.widget("FontString") end
function Widget:CreateTexture() return MOCK.widget("Texture") end

function MOCK.widget(kind, name)
  local w = setmetatable({ kind = kind, name = name, scripts = {}, events = {}, unitEvents = {}, shown = true, enabled = true }, Widget)
  table.insert(MOCK.frames, w)
  if name then _G[name] = w end
  return w
end
function CreateFrame(kind, name) return MOCK.widget(kind, name) end
UIParent = MOCK.widget("Frame", "UIParent")

function MOCK.click(w) w.scripts.OnClick(w) end
function MOCK.fire(event, ...)
  for _, f in ipairs(MOCK.frames) do
    -- A unit event reaches a frame only for the unit it registered (the game filters, the addon never compares).
    local fires = f.events[event] or (f.unitEvents[event] ~= nil and f.unitEvents[event] == select(1, ...))
    if fires and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end
function MOCK.advance(sec)
  MOCK.now = MOCK.now + sec
  for _, t in ipairs(MOCK.tickers) do if not t.cancelled then t.fn() end end
  local due = {}
  for i = #MOCK.afters, 1, -1 do
    if MOCK.afters[i].at <= MOCK.now then table.insert(due, table.remove(MOCK.afters, i)) end
  end
  for _, a in ipairs(due) do a.fn() end
end
function MOCK.lastPrint() return MOCK.prints[#MOCK.prints] end
function MOCK.printed(pattern)
  for _, p in ipairs(MOCK.prints) do if string.find(p, pattern, 1, true) then return true end end
  return false
end
function MOCK.reset()
  MOCK.now, MOCK.combat, MOCK.class, MOCK.auras, MOCK.auraLock = 1000, false, "MAGE", {}, false
  MOCK.weapon = { main = false, off = false, offWeapon = false }
  MOCK.weaponSecret = false
  MOCK.known = nil
  MOCK.oldWeaponApi(false)
  MOCK.inInstance = { true, "raid" }
  MOCK.prints, MOCK.tickers, MOCK.afters = {}, {}, {}
end

-- A tiny test harness.
RESULTS = { pass = 0, fail = 0, lines = {} }
local current = "?"
function TEST(name, fn)
  current = name
  MOCK.reset()
  if MOCK.onReset then MOCK.onReset() end
  local ok, err = pcall(fn)
  if not ok then
    RESULTS.fail = RESULTS.fail + 1
    table.insert(RESULTS.lines, "FAIL " .. name .. ": " .. tostring(err))
  end
end
function CHECK(cond, what)
  if cond then
    RESULTS.pass = RESULTS.pass + 1
  else
    RESULTS.fail = RESULTS.fail + 1
    table.insert(RESULTS.lines, "FAIL " .. current .. ": " .. tostring(what))
  end
end
function EQ(a, b, what) CHECK(a == b, (what or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a)) end
