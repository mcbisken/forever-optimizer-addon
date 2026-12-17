-- Forever Optimizer: shared helpers, saved data and events.
-- Rules for WoW: Forever: no aura is read in combat (it throws), and any value the game may hide ("secret")
-- is tested with issecretvalue before it is compared or used.
local ADDON, ns = ...

ns.NAME = "Forever Optimizer"
ns.SITE = "https://forever-optimizer.vercel.app"

--- True when the game hides this value from addons (a "secret" value).
function ns.isSecret(v)
  if issecretvalue == nil then return false end
  local ok, secret = pcall(issecretvalue, v)
  return ok and secret == true
end

--- A plain number we may use, or nil (nil, a secret, or not a number).
function ns.num(v)
  if ns.isSecret(v) or type(v) ~= "number" then return nil end
  return v
end

function ns.inCombat()
  return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

--- "m:ss" for seconds (negative shown as 0:00).
function ns.clock(sec)
  sec = math.max(0, math.floor((sec or 0) + 0.5))
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

function ns.print(msg)
  print("|cff9cc3ffForever Optimizer|r: " .. msg)
end

-- The player's class as the site writes it ("Mage", "Warrior", ...), from the class token.
local CLASS_NAMES = {
  WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
  SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}
function ns.playerClass()
  local token = UnitClassBase and UnitClassBase("player")
  if ns.isSecret(token) or type(token) ~= "string" then return nil end
  return CLASS_NAMES[token]
end

-- Saved data: plans per spec ("Mage-Fire", account-wide), and per character its settings and the plan it uses.
ns.defaults = { timers = true, checklistOnReadyCheck = true, timersPoint = nil }

function ns.initDB()
  ForeverOptimizerDB = type(ForeverOptimizerDB) == "table" and ForeverOptimizerDB or {}
  ForeverOptimizerDB.plans = type(ForeverOptimizerDB.plans) == "table" and ForeverOptimizerDB.plans or {}
  ForeverOptimizerCharDB = type(ForeverOptimizerCharDB) == "table" and ForeverOptimizerCharDB or {}
  for k, v in pairs(ns.defaults) do
    if ForeverOptimizerCharDB[k] == nil then ForeverOptimizerCharDB[k] = v end
  end
  ns.db = ForeverOptimizerDB
  ns.char = ForeverOptimizerCharDB
end

--- The key a plan is kept under.
function ns.planKey(plan) return plan.class .. "-" .. plan.spec end

--- The plan this character uses (the one it imported last, else one of its class), parsed again from the saved text; or nil.
function ns.currentPlan()
  local class = ns.playerClass()
  if not class or not ns.db then return nil end
  local key = ns.char and ns.char.planKey
  local saved = type(key) == "string" and string.sub(key, 1, #class + 1) == class .. "-" and ns.db.plans[key] or nil
  if not saved then
    local keys = {}
    for k in pairs(ns.db.plans) do
      if type(k) == "string" and string.sub(k, 1, #class + 1) == class .. "-" then table.insert(keys, k) end
    end
    table.sort(keys)
    saved = keys[1] and ns.db.plans[keys[1]]
  end
  if not saved or type(saved.text) ~= "string" then return nil end
  return (ns.Plan.Parse(saved.text))
end

--- The boss chosen in the window (or met at the pull), from the current plan.
function ns.currentBoss(plan)
  plan = plan or ns.currentPlan()
  if not plan or #plan.bosses == 0 then return nil end
  local id = ns.char.bossId
  for _, b in ipairs(plan.bosses) do
    if b.id == id then return b end
  end
  return plan.bosses[1]
end

-- Events: one frame, handlers by event name (several modules may listen to one event).
local handlers = {}
local frame = CreateFrame("Frame")
ns.eventFrame = frame
function ns.on(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.lastError = tostring(err) end
  end
end)

--- An event for one unit only: the game filters it, so the handler never compares a unit that may be secret.
function ns.onUnit(event, unit, fn)
  if not handlers[event] then
    handlers[event] = {}
    if frame.RegisterUnitEvent then frame:RegisterUnitEvent(event, unit) end
  end
  table.insert(handlers[event], fn)
end

ns.on("ADDON_LOADED", function(name)
  if name == ADDON then ns.initDB() end
end)
