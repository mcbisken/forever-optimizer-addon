-- Before the pull, out of combat only: the buffs most top players of your spec have at the pull, and weapon oils or stones.
local _, ns = ...

local Checklist = {}
ns.Checklist = Checklist

--- Buffs most top players have count as needed; fewer than this share, as "some top players".
Checklist.NEEDED_PCT = 50

--- Your buffs now, by spell id and by lower-case name; nil and a reason when they cannot be read.
function Checklist.ReadBuffs()
  if ns.inCombat() then return nil, "combat" end
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil, "unavailable" end
  local byId, byName = {}, {}
  for i = 1, 80 do
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
    if not ok then return nil, "hidden" end
    if ns.isSecret(aura) then return nil, "hidden" end
    if aura == nil then break end
    local id, name = aura.spellId, aura.name
    if ns.isSecret(id) or ns.isSecret(name) then return nil, "hidden" end
    if type(id) == "number" then byId[id] = true end
    if type(name) == "string" then byName[string.lower(name)] = true end
  end
  return { byId = byId, byName = byName }
end

local function has(buffs, row)
  for _, id in ipairs(row.ids) do
    if buffs.byId[id] then return true end
  end
  return buffs.byName[string.lower(row.name)] == true
end

--- Weapon enchants now: mainhand, offhand (nil when it cannot be read), and whether the off hand holds a weapon.
-- WoW: Forever has these in C_PaperDollInfo (the globals are only a fallback the game may leave out).
local function tempEnchant(slot)
  local ok, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, slot)
  if not ok or ns.isSecret(info) then return nil end
  return info ~= nil
end

function Checklist.ReadWeapons()
  local main, off, offWeapon
  if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
    main, off = tempEnchant(INVSLOT_MAINHAND or 16), tempEnchant(INVSLOT_OFFHAND or 17)
    if main == nil or off == nil then return nil end
    local ok, w = pcall(C_PaperDollInfo.OffhandHasWeapon)
    offWeapon = ok and not ns.isSecret(w) and w == true
  elseif GetWeaponEnchantInfo then
    local ok, m, _, _, _, o = pcall(GetWeaponEnchantInfo)
    if not ok or ns.isSecret(m) or ns.isSecret(o) then return nil end
    main, off = m and true or false, o and true or false
    local ok2, w = pcall(OffhandHasWeapon or function() return false end)
    offWeapon = ok2 and not ns.isSecret(w) and w and true or false
  else
    return nil
  end
  return { mainhand = main, offhand = off, offWeapon = offWeapon }
end

--- The checklist for one boss: rows { name, have, needed, pct }, or nil and a reason ("combat", "hidden", "unavailable").
function Checklist.For(boss)
  local buffs, why = Checklist.ReadBuffs()
  if not buffs then return nil, why end
  local rows = {}
  for _, p in ipairs(boss.pull) do
    table.insert(rows, { name = p.name, have = has(buffs, p), needed = p.pct >= Checklist.NEEDED_PCT, pct = p.pct })
  end
  local w = Checklist.ReadWeapons()
  if w then
    if (boss.weapon.mainhand or 0) >= Checklist.NEEDED_PCT then
      table.insert(rows, { name = "Weapon oil or stone (main hand)", have = w.mainhand, needed = true, pct = boss.weapon.mainhand })
    end
    if (boss.weapon.offhand or 0) >= Checklist.NEEDED_PCT and w.offWeapon then
      table.insert(rows, { name = "Weapon oil or stone (off hand)", have = w.offhand, needed = true, pct = boss.weapon.offhand })
    end
  end
  return rows
end

--- What is missing among the needed rows.
function Checklist.Missing(rows)
  local out = {}
  for _, r in ipairs(rows) do
    if r.needed and not r.have then table.insert(out, r.name) end
  end
  return out
end

local REASONS = {
  combat = "the checklist works out of combat only.",
  hidden = "the game hides your buffs right now; try again out of combat.",
  unavailable = "this game client gives no buff information.",
}

--- Check now, show it in the window and say it in chat. Returns the rows (or nil).
function Checklist.Run(boss, quiet)
  if not boss then
    if not quiet then ns.print("no plan yet: open the site, pick your spec and bosses, and import the plan (/fo).") end
    return nil
  end
  local rows, why = Checklist.For(boss)
  if not rows then
    if not quiet then ns.print("cannot check: " .. (REASONS[why] or why)) end
    return nil
  end
  local missing = Checklist.Missing(rows)
  if #missing == 0 then
    ns.print(boss.name .. ": everything most top players have at the pull is up.")
  else
    ns.print(boss.name .. ": missing " .. table.concat(missing, ", ") .. ".")
  end
  -- What you practise (from your own fights on the site): a reminder before each pull.
  local plan = ns.currentPlan()
  if plan and plan.train and #plan.train > 0 then ns.print("Practise: " .. table.concat(plan.train, "; ") .. ".") end
  if ns.UI and ns.UI.ShowChecklist then ns.UI.ShowChecklist(boss, rows) end
  return rows
end

ns.on("READY_CHECK", function()
  if ns.char and ns.char.checklistOnReadyCheck then Checklist.Run(ns.currentBoss(), true) end
end)

ns.on("PLAYER_REGEN_DISABLED", function()
  if ns.UI and ns.UI.HideChecklist then ns.UI.HideChecklist() end
end)
