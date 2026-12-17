-- In the fight: when your big cooldowns are due, on the addon's own clock (from the pull).
-- Before you press one, it is due when the top players press it (their median first press); after, one cooldown later.
-- When the game hides which spell you cast (a secret spell id), the timers keep the top players' rhythm instead:
-- first press, then every cooldown. No aura is read in combat.
local _, ns = ...

local Timers = {}
ns.Timers = Timers

Timers.TICK = 0.2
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
    table.insert(fight.rows, { plan = cd, next = cd.first, casts = 0 })
  end
  for _, r in ipairs(boss.rates) do
    table.insert(fight.rates, { plan = r, casts = 0 })
  end
  if ns.UI and ns.UI.ShowTimers and ns.char.timers and #fight.rows > 0 then ns.UI.ShowTimers() end
  if C_Timer and C_Timer.NewTicker then
    fight.ticker = C_Timer.NewTicker(Timers.TICK, function() Timers.Update() end)
  end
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
      while row.next + row.plan.cd <= t do row.next = row.next + row.plan.cd end
    end
    table.insert(out, { name = row.plan.name, ids = row.plan.ids, left = row.next - t, casts = row.casts })
  end
  table.sort(out, function(a, b) return a.left < b.left end)
  return out
end

function Timers.Update()
  if fight and ns.UI and ns.UI.UpdateTimers then ns.UI.UpdateTimers(Timers.Rows()) end
end

--- A spell you cast (from UNIT_SPELLCAST_SUCCEEDED).
function Timers.OnCast(spellID)
  if not fight then return end
  if spellID == nil or ns.isSecret(spellID) then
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

-- The pull: the boss from the encounter when the plan has it, otherwise the one chosen in the window.
-- Only boss encounters start the timers (no trash pull); "/fo start" starts them by hand (a target dummy).
ns.on("ENCOUNTER_START", function(encounterID)
  local plan = ns.currentPlan()
  if not plan then return end
  local id = ns.num(encounterID)
  for _, b in ipairs(plan.bosses) do
    if b.id == id then
      ns.char.bossId = b.id
      Timers.Start(b, id)
      return
    end
  end
  Timers.Start(ns.currentBoss(plan), id or 0)
end)

ns.on("ENCOUNTER_END", function()
  Timers.Stop(false)
end)

ns.on("PLAYER_REGEN_ENABLED", function()
  -- In an encounter, leaving combat (a death) does not end the fight: ENCOUNTER_END does. A fight started by hand ends here.
  if fight and fight.encounter == nil then Timers.Stop(false) end
end)

ns.on("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
  if unit ~= "player" then return end
  Timers.OnCast(spellID)
end)
