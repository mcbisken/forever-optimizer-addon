-- In the fight: when your big cooldowns are due, on the addon's own clock (from the pull).
-- Before you press one, it is due when the top players press it (their median first press); after, one cooldown later.
-- When the game hides which spell you cast (a secret spell id), the timers keep the top players' rhythm instead:
-- first press, then every cooldown. No aura is read in combat.
local _, ns = ...

local Timers = {}
ns.Timers = Timers

Timers.TICK = 0.2
--- A slot of the top players' rhythm reads "now" this many seconds, then the timer counts to the next.
Timers.GRACE = 5
--- A cooldown overdue longer than this (never pressed) sorts below the ones coming up.
Timers.OVERDUE = 10
local fight -- { boss, start, encounter, tracking, rows = { { plan row, next, casts, last } }, rates = { { plan row, casts } } }

local function now() return GetTime() end

function Timers.Running() return fight ~= nil end
function Timers.Fight() return fight end

--- Start a fight for this boss at this moment (the pull).
function Timers.Start(boss, encounterId)
  if not boss then return end
  if fight then Timers.Stop(true) end
  fight = { boss = boss, start = now(), encounter = encounterId, tracking = true, hidden = false, rows = {}, rates = {} }
  for _, cd in ipairs(boss.cds) do
    if Timers.Knows(cd) then table.insert(fight.rows, { plan = cd, next = cd.first, casts = 0 }) end
  end
  for _, r in ipairs(boss.rates) do
    table.insert(fight.rates, { plan = r, casts = 0 })
  end
  if ns.UI and ns.UI.ShowTimers and ns.char.timers and #fight.rows > 0 then ns.UI.ShowTimers() end
  if C_Timer and C_Timer.NewTicker then
    fight.ticker = C_Timer.NewTicker(Timers.TICK, function() Timers.Update() end)
  end
end

--- Does this character have the spell? Rows without ids, or when the game cannot say, count as known.
function Timers.Knows(row)
  if #row.ids == 0 or not (C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook) then return true end
  local answered = false
  for _, id in ipairs(row.ids) do
    local ok, known = pcall(C_SpellBook.IsSpellKnownOrInSpellBook, id)
    if ok and not ns.isSecret(known) then
      answered = true
      if known == true then return true end
    end
  end
  return not answered
end

--- Seconds from the pull.
function Timers.Elapsed()
  return fight and (now() - fight.start) or 0
end

--- Rows sorted by when they are due, with the seconds left (negative: overdue).
function Timers.Rows()
  if not fight then return {} end
  local t = Timers.Elapsed()
  local out = {}
  for _, row in ipairs(fight.rows) do
    if not fight.tracking then
      -- The top players' rhythm: the next slot from the first press on, one cooldown apart.
      while row.next + Timers.GRACE < t do row.next = row.next + row.plan.cd end
    end
    table.insert(out, { name = row.plan.name, ids = row.plan.ids, left = row.next - t, casts = row.casts })
  end
  local function key(r) return r.left < -Timers.OVERDUE and 1e6 + r.left or r.left end
  table.sort(out, function(a, b) return key(a) < key(b) end)
  return out
end

function Timers.Update()
  if fight and ns.UI and ns.UI.UpdateTimers then ns.UI.UpdateTimers(Timers.Rows()) end
end

--- A spell you cast (from UNIT_SPELLCAST_SUCCEEDED).
function Timers.OnCast(spellID)
  if not fight then return end
  if ns.isSecret(spellID) or spellID == nil then
    -- Hidden by the game: from now on, the rhythm of the top players (and no summary of your casts).
    fight.tracking = false
    fight.hidden = true
    return
  end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
  if ns.isSecret(name) then name = nil end
  local t = Timers.Elapsed()
  for _, row in ipairs(fight.rows) do
    if ns.Plan.Matches(row.plan, spellID, name) then
      row.casts = row.casts + 1
      row.last = t
      if fight.tracking then row.next = t + row.plan.cd end
    end
  end
  for _, r in ipairs(fight.rates) do
    if ns.Plan.Matches(r.plan, spellID, name) then r.casts = r.casts + 1 end
  end
end

--- Chances to press a cooldown in a fight this long, on the top players' rhythm.
function Timers.Chances(cd, duration)
  if duration < cd.first then return 0 end
  return math.floor((duration - cd.first) / cd.cd) + 1
end

--- Lines for the chat after the fight.
function Timers.Summary(f, duration)
  local lines = {}
  if f.hidden then
    table.insert(lines, "the game hid your casts in this fight, so there is no count of them.")
    return lines
  end
  for _, row in ipairs(f.rows) do
    local chances = Timers.Chances(row.plan, duration)
    if chances > 0 then
      table.insert(lines, string.format("%s: pressed %d of %d chances (top players: first at %s, then every %s).",
        row.plan.name, row.casts, chances, ns.clock(row.plan.first), ns.clock(row.plan.cd)))
    end
  end
  local minutes = duration / 60
  if minutes >= 0.5 then
    for _, r in ipairs(f.rates) do
      table.insert(lines, string.format("%s: %.1f per minute (top players %.1f per active minute).", r.plan.name, r.casts / minutes, r.plan.perMin))
    end
  end
  return lines
end

--- End the fight; say the summary unless quiet.
function Timers.Stop(quiet)
  if not fight then return end
  local f, duration = fight, Timers.Elapsed()
  fight = nil
  if f.ticker then f.ticker:Cancel() end
  if ns.UI and ns.UI.HideTimers then ns.UI.HideTimers() end
  if quiet or duration < 15 then return end
  ns.print(string.format("%s, %s:", f.boss.name, ns.clock(duration)))
  for _, line in ipairs(Timers.Summary(f, duration)) do ns.print("  " .. line) end
end

-- The pull: the plan's boss with this encounter id, or else with this name (in case the game's ids differ from
-- Warcraft Logs'). A boss the plan does not have starts nothing: never another boss's timers.
-- Only boss encounters start the timers (no trash pull); "/fo start" starts them by hand (a target dummy).
function Timers.BossFor(plan, encounterID, encounterName)
  local id = ns.num(encounterID)
  for _, b in ipairs(plan.bosses) do
    if id and b.id == id then return b end
  end
  if not ns.isSecret(encounterName) and type(encounterName) == "string" then
    local name = string.lower(encounterName)
    for _, b in ipairs(plan.bosses) do
      if string.lower(b.name) == name then return b end
    end
  end
  return nil
end

ns.on("ENCOUNTER_START", function(encounterID, encounterName)
  local plan = ns.currentPlan()
  if not plan then return end
  local b = Timers.BossFor(plan, encounterID, encounterName)
  if not b then
    local name = (not ns.isSecret(encounterName) and type(encounterName) == "string") and encounterName or "this boss"
    ns.print("no plan for " .. name .. ": get the plan for its raid on the site.")
    return
  end
  ns.char.bossId = b.id
  Timers.Start(b, ns.num(encounterID) or 0)
end)

ns.on("ENCOUNTER_END", function()
  Timers.Stop(false)
end)

ns.on("PLAYER_REGEN_ENABLED", function()
  -- In an encounter, leaving combat (a death) does not end the fight: ENCOUNTER_END does. A fight started by hand ends here.
  if fight and fight.encounter == nil then Timers.Stop(false) end
end)

-- Your own casts only: the game filters by unit, so the unit (which may be secret) is never compared.
ns.onUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(_, _, spellID)
  Timers.OnCast(spellID)
end)
