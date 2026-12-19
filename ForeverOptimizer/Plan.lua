-- The plan text the site exports ("FO1"): plain lines, read with patterns only (pasted text is never run as code).
--
--   FO1
--   spec <Class> <Spec>
--   date <yyyy-mm-dd>
--   boss <encounterId> <boss name>
--   n <top players behind this boss>
--   pull <percent of top players> <spell ids, comma-separated, or -> <buff name>
--   weapon <mainhand|offhand> <percent with a temporary weapon enchant>
--   cd <cooldown ms> <median first press ms> <spell ids or -> <spell name>
--   rate <casts per active minute> <spell ids or -> <spell name>
--   train <what to practise, from your own fights> (before the first boss)
--   end <number of lines between the first line and this one>
--
-- Lines it does not know are skipped, so a newer site can add some; a missing or wrong "end" means the paste was cut.
local _, ns = ...

local Plan = {}
ns.Plan = Plan

Plan.VERSION = "FO1"
local MAX_TEXT = 200000
local MAX_BOSSES = 40
local MAX_ROWS = 80
local MAX_TRAIN = 8

local function ids(field)
  local out = {}
  if field ~= "-" then
    for id in string.gmatch(field, "%d+") do
      if #out < 16 then table.insert(out, tonumber(id)) end
    end
  end
  return out
end

local function trim(s)
  return (string.gsub(s, "^%s+", ""):gsub("%s+$", ""))
end

--- text -> plan, or nil and a message for the player.
function Plan.Parse(text)
  if type(text) ~= "string" then return nil, "Paste the plan from the site first." end
  if #text > MAX_TEXT then return nil, "That text is too long to be a plan." end
  local lines = {}
  for raw in string.gmatch(text .. "\n", "([^\n]*)\n") do
    local line = trim((string.gsub(raw, "\r", "")))
    if line ~= "" then table.insert(lines, line) end
  end
  if lines[1] ~= Plan.VERSION then
    if lines[1] and string.match(lines[1], "^FO%d+$") then
      return nil, "This plan is from a newer version of the site: update the addon."
    end
    return nil, "That is not a plan from " .. ns.SITE .. " (it should start with FO1)."
  end
  local plan = { bosses = {}, train = {} }
  local boss
  local ended = false
  for i = 2, #lines do
    local line = lines[i]
    local key, rest = string.match(line, "^(%a+)%s*(.*)$")
    if key == "end" then
      local count = tonumber(string.match(rest, "^(%d+)$") or "")
      if count ~= i - 2 then return nil, "The plan was cut off while copying: copy all of it again." end
      ended = true
      break
    elseif key == "spec" then
      local class, spec = string.match(rest, "^(%a+)%s+(%a+)$")
      plan.class, plan.spec = class, spec
    elseif key == "date" then
      plan.date = string.match(rest, "^(%d%d%d%d%-%d%d%-%d%d)$")
    elseif key == "train" and not boss and #plan.bosses == 0 then
      local text = string.gsub(rest, "|", "")
      if text ~= "" and #plan.train < MAX_TRAIN then table.insert(plan.train, text) end
    elseif key == "boss" then
      local id, name = string.match(rest, "^(%d+)%s+(.+)$")
      if id and #plan.bosses < MAX_BOSSES then
        boss = { id = tonumber(id), name = name, n = 0, pull = {}, weapon = {}, cds = {}, rates = {} }
        table.insert(plan.bosses, boss)
      else
        boss = nil
      end
    elseif boss and key == "n" then
      boss.n = tonumber(string.match(rest, "^(%d+)$") or "") or 0
    elseif boss and key == "pull" then
      local pct, idf, name = string.match(rest, "^(%d+)%s+([%d,%-]+)%s+(.+)$")
      if pct and #boss.pull < MAX_ROWS then table.insert(boss.pull, { pct = tonumber(pct), ids = ids(idf), name = name }) end
    elseif boss and key == "weapon" then
      local slot, pct = string.match(rest, "^(%a+)%s+(%d+)$")
      if slot == "mainhand" or slot == "offhand" then boss.weapon[slot] = tonumber(pct) end
    elseif boss and key == "cd" then
      local cd, first, idf, name = string.match(rest, "^(%d+)%s+(%d+)%s+([%d,%-]+)%s+(.+)$")
      -- Under a second is not a cooldown (and would make the rhythm loop spin).
      if cd and tonumber(cd) >= 1000 and #boss.cds < MAX_ROWS then
        table.insert(boss.cds, { cd = tonumber(cd) / 1000, first = tonumber(first) / 1000, ids = ids(idf), name = name })
      end
    elseif boss and key == "rate" then
      local per, idf, name = string.match(rest, "^(%d+%.?%d*)%s+([%d,%-]+)%s+(.+)$")
      if per and #boss.rates < MAX_ROWS then table.insert(boss.rates, { perMin = tonumber(per), ids = ids(idf), name = name }) end
    end
  end
  if not ended then return nil, "The plan was cut off while copying: copy all of it again." end
  if not plan.class or not plan.spec then return nil, "The plan names no class and spec." end
  if #plan.bosses == 0 then return nil, "The plan has no bosses." end
  return plan
end

--- Does this spell (id, or its name when the plan has no id) belong to the row?
function Plan.Matches(row, spellID, spellName)
  if spellID then
    for _, id in ipairs(row.ids) do
      if id == spellID then return true end
    end
  end
  if #row.ids == 0 and spellName then return string.lower(spellName) == string.lower(row.name) end
  return false
end

--- "Fire Mage" from a plan.
function Plan.Label(plan)
  return string.gsub(plan.spec, "(%l)(%u)", "%1 %2") .. " " .. plan.class
end
