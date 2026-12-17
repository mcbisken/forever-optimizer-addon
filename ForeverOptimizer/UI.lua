-- The window (/fo), the import box, the checklist and the timers.
local _, ns = ...

local UI = {}
ns.UI = UI

local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
}
local BG = { 0.03, 0.05, 0.09, 0.92 }
local EDGE = { 0.61, 0.76, 1, 0.35 }
local ACCENT = "|cff9cc3ff"
local MUTED = "|cff8f9ab3"
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local NOT_READY = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local MAX_TIMER_ROWS = 6
local MAX_CHECK_ROWS = 12

local function panel(name, w, h, parent)
  local f = CreateFrame("Frame", name, parent or UIParent, "BackdropTemplate")
  f:SetSize(w, h)
  f:SetBackdrop(BACKDROP)
  f:SetBackdropColor(unpack(BG))
  f:SetBackdropBorderColor(unpack(EDGE))
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  return f
end

local function movable(f, onStop)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    if not ns.inCombat() then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if onStop then onStop(self) end
  end)
end

local function text(parent, size, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", size == "big" and "GameFontNormalLarge" or "GameFontHighlight")
  if color then fs:SetTextColor(unpack(color)) end
  fs:SetJustifyH("LEFT")
  return fs
end

local function button(parent, label, w)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 120, 24)
  b:SetText(label)
  return b
end

local function check(parent, label, get, set)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(24, 24)
  local t = text(parent)
  t:SetPoint("LEFT", c, "RIGHT", 4, 0)
  t:SetText(label)
  c:SetScript("OnShow", function(self) self:SetChecked(get()) end)
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  c.label = t
  return c
end

-- The main window ---------------------------------------------------------------------------------

function UI.Window()
  if UI.window then return UI.window end
  local f = panel("ForeverOptimizerFrame", 440, 300)
  f:SetPoint("CENTER")
  movable(f)
  f:Hide()
  table.insert(UISpecialFrames, "ForeverOptimizerFrame")

  local title = text(f, "big")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText(ACCENT .. "Forever Optimizer|r")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)

  f.plan = text(f)
  f.plan:SetPoint("TOPLEFT", 16, -44)
  f.plan:SetWidth(408)

  f.prev = button(f, "<", 28)
  f.prev:SetPoint("TOPLEFT", 16, -72)
  f.boss = text(f)
  f.boss:SetPoint("LEFT", f.prev, "RIGHT", 8, 0)
  f.boss:SetWidth(330)
  f.next = button(f, ">", 28)
  f.next:SetPoint("TOPRIGHT", -16, -72)
  f.prev:SetScript("OnClick", function() UI.StepBoss(-1) end)
  f.next:SetScript("OnClick", function() UI.StepBoss(1) end)

  f.detail = text(f, nil, { 0.56, 0.6, 0.7 })
  f.detail:SetPoint("TOPLEFT", 16, -104)
  f.detail:SetWidth(408)

  f.import = button(f, "Import plan", 126)
  f.import:SetPoint("TOPLEFT", 16, -140)
  f.import:SetScript("OnClick", function() UI.ShowImport() end)
  f.check = button(f, "Check now", 126)
  f.check:SetPoint("LEFT", f.import, "RIGHT", 8, 0)
  f.check:SetScript("OnClick", function() ns.Checklist.Run(ns.currentBoss()) end)
  f.test = button(f, "Test timers", 126)
  f.test:SetPoint("LEFT", f.check, "RIGHT", 8, 0)
  f.test:SetScript("OnClick", function()
    if ns.Timers.Running() then ns.Timers.Stop(false) else ns.Timers.Start(ns.currentBoss(), nil) end
    UI.Refresh()
  end)

  f.timers = check(f, "Show cooldown timers in boss fights", function() return ns.char.timers end, function(v) ns.char.timers = v end)
  f.timers:SetPoint("TOPLEFT", 14, -178)
  f.ready = check(f, "Check my buffs at ready checks", function() return ns.char.checklistOnReadyCheck end, function(v) ns.char.checklistOnReadyCheck = v end)
  f.ready:SetPoint("TOPLEFT", 14, -204)

  local foot = text(f, nil, { 0.56, 0.6, 0.7 })
  foot:SetPoint("BOTTOMLEFT", 16, 14)
  foot:SetWidth(408)
  foot:SetText("Make a plan at " .. ns.SITE .. ": pick your spec and bosses, then Export for the addon.")

  f:SetScript("OnShow", function() UI.Refresh() end)
  UI.window = f
  return f
end

function UI.StepBoss(step)
  local plan = ns.currentPlan()
  if not plan then return end
  local at = 1
  local current = ns.currentBoss(plan)
  for i, b in ipairs(plan.bosses) do
    if b == current or b.id == current.id then at = i end
  end
  at = ((at - 1 + step) % #plan.bosses) + 1
  ns.char.bossId = plan.bosses[at].id
  UI.Refresh()
end

function UI.Refresh()
  local f = UI.window
  if not f then return end
  local plan = ns.currentPlan()
  local has = plan ~= nil
  if not has then
    local class = ns.playerClass()
    f.plan:SetText("No plan for " .. (class or "this class") .. " yet: import one from the site.")
    f.boss:SetText("")
    f.detail:SetText("")
  else
    local saved = ns.db.plans[ns.planKey(plan)]
    f.plan:SetText(ns.Plan.Label(plan) .. MUTED .. string.format(" (%d bosses, made %s)|r", #plan.bosses, plan.date or (saved and saved.imported) or "?"))
    local b = ns.currentBoss(plan)
    f.boss:SetText(b.name)
    f.detail:SetText(string.format("%d buffs at the pull, %d cooldowns, from %d top players.", #b.pull, #b.cds, b.n))
  end
  for _, w in ipairs({ f.prev, f.next, f.check, f.test }) do
    if has then w:Enable() else w:Disable() end
  end
  f.test:SetText(ns.Timers.Running() and "Stop timers" or "Test timers")
end

function UI.Toggle()
  local f = UI.Window()
  if f:IsShown() then f:Hide() else f:Show() end
end

-- Import ------------------------------------------------------------------------------------------

function UI.ImportBox()
  if UI.import then return UI.import end
  local f = panel("ForeverOptimizerImport", 460, 300)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("DIALOG")
  movable(f)
  f:Hide()
  table.insert(UISpecialFrames, "ForeverOptimizerImport")
  local title = text(f, "big")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText(ACCENT .. "Import a plan|r")
  local hint = text(f, nil, { 0.56, 0.6, 0.7 })
  hint:SetPoint("TOPLEFT", 16, -40)
  hint:SetWidth(428)
  hint:SetText("On the site, choose Export for the addon, copy it, and paste it here (Ctrl+V).")

  local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 16, -64)
  scroll:SetPoint("BOTTOMRIGHT", -36, 76)
  local box = CreateFrame("EditBox", nil, scroll)
  box:SetMultiLine(true)
  box:SetMaxLetters(0)
  box:SetAutoFocus(true)
  box:SetFontObject("ChatFontNormal")
  box:SetWidth(400)
  box:SetScript("OnEscapePressed", function() f:Hide() end)
  scroll:SetScrollChild(box)
  f.box = box

  f.error = text(f, nil, { 1, 0.48, 0.48 })
  f.error:SetPoint("BOTTOMLEFT", 16, 48)
  f.error:SetWidth(428)

  local ok = button(f, "Import", 120)
  ok:SetPoint("BOTTOMRIGHT", -140, 14)
  ok:SetScript("OnClick", function()
    local done, msg = UI.Import(box:GetText())
    if done then
      f:Hide()
      ns.print(msg)
    else
      f.error:SetText(msg)
    end
  end)
  f.ok = ok
  local cancel = button(f, "Cancel", 120)
  cancel:SetPoint("BOTTOMRIGHT", -14, 14)
  cancel:SetScript("OnClick", function() f:Hide() end)
  UI.import = f
  return f
end

function UI.ShowImport()
  local f = UI.ImportBox()
  f.box:SetText("")
  f.error:SetText("")
  f:Show()
end

--- Read and keep a pasted plan: true and a message, or false and why not.
function UI.Import(textIn)
  local plan, err = ns.Plan.Parse(textIn)
  if not plan then return false, err end
  local class = ns.playerClass()
  if class and plan.class ~= class then
    return false, "This plan is for " .. ns.Plan.Label(plan) .. "; this character is a " .. class .. "."
  end
  ns.db.plans[ns.planKey(plan)] = { text = textIn, imported = date and date("%Y-%m-%d") or nil }
  ns.char.planKey = ns.planKey(plan)
  ns.char.bossId = plan.bosses[1].id
  UI.Refresh()
  return true, string.format("plan for %s imported: %d bosses.", ns.Plan.Label(plan), #plan.bosses)
end

-- The checklist -----------------------------------------------------------------------------------

function UI.ChecklistFrame()
  if UI.checklist then return UI.checklist end
  local f = panel("ForeverOptimizerChecklist", 300, 60)
  f:SetPoint("TOP", 0, -140)
  movable(f)
  f:Hide()
  f.title = text(f)
  f.title:SetPoint("TOPLEFT", 12, -10)
  f.title:SetWidth(276)
  f.rows = {}
  for i = 1, MAX_CHECK_ROWS do
    local icon = f:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("TOPLEFT", 12, -12 - i * 18)
    local label = text(f)
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetWidth(256)
    f.rows[i] = { icon = icon, label = label }
  end
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  UI.checklist = f
  return f
end

function UI.ShowChecklist(boss, rows)
  local f = UI.ChecklistFrame()
  f.title:SetText(ACCENT .. boss.name .. "|r: before the pull")
  local shown = 0
  for i, row in ipairs(f.rows) do
    local r = rows[i]
    if r then
      shown = i
      row.icon:SetTexture(r.have and READY or NOT_READY)
      row.icon:Show()
      local note = r.needed and "" or string.format(MUTED .. " (%d%% of top players)|r", r.pct)
      row.label:SetText(r.name .. note)
      row.label:Show()
    else
      row.icon:Hide()
      row.label:Hide()
    end
  end
  f:SetHeight(24 + (shown + 1) * 18)
  f:Show()
  if C_Timer and C_Timer.After then
    f.shownAt = GetTime()
    local at = f.shownAt
    C_Timer.After(30, function()
      if f.shownAt == at then f:Hide() end
    end)
  end
end

function UI.HideChecklist()
  if UI.checklist then UI.checklist:Hide() end
end

-- The timers --------------------------------------------------------------------------------------

function UI.TimersFrame()
  if UI.timers then return UI.timers end
  local f = panel("ForeverOptimizerTimers", 220, 24 + MAX_TIMER_ROWS * 22)
  local p = ns.char.timersPoint
  if type(p) == "table" and p[1] then
    f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
  else
    f:SetPoint("CENTER", 300, -120)
  end
  movable(f, function(self)
    local point, _, rel, x, y = self:GetPoint()
    ns.char.timersPoint = { point, rel, x, y }
  end)
  f:Hide()
  f.rows = {}
  for i = 1, MAX_TIMER_ROWS do
    local icon = f:CreateTexture(nil, "OVERLAY")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 8, -4 - (i - 1) * 22)
    local label = text(f)
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetWidth(120)
    local time = text(f)
    time:SetPoint("TOPRIGHT", -8, -6 - (i - 1) * 22)
    time:SetJustifyH("RIGHT")
    f.rows[i] = { icon = icon, label = label, time = time }
  end
  UI.timers = f
  return f
end

function UI.ShowTimers()
  UI.TimersFrame():Show()
  UI.UpdateTimers(ns.Timers.Rows())
end

function UI.HideTimers()
  if UI.timers then UI.timers:Hide() end
  UI.Refresh()
end

--- "now" when due (or overdue), else the time left.
function UI.TimeText(left)
  if left <= 0.5 then return "|cff5fd49dnow|r" end
  return ns.clock(left)
end

function UI.UpdateTimers(rows)
  local f = UI.timers
  if not f or not f:IsShown() then return end
  local shown = 0
  for i, w in ipairs(f.rows) do
    local r = rows[i]
    if r then
      shown = i
      local tex = r.ids[1] and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(r.ids[1])
      if ns.isSecret(tex) then tex = nil end
      w.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
      w.label:SetText(r.name)
      w.time:SetText(UI.TimeText(r.left))
      w.icon:Show(); w.label:Show(); w.time:Show()
    else
      w.icon:Hide(); w.label:Hide(); w.time:Hide()
    end
  end
  f:SetHeight(8 + math.max(1, shown) * 22)
end

-- In combat the timers let clicks and camera drags through; out of combat they can be moved again.
ns.on("PLAYER_REGEN_DISABLED", function()
  if UI.timers then UI.timers:EnableMouse(false) end
end)
ns.on("PLAYER_REGEN_ENABLED", function()
  if UI.timers then UI.timers:EnableMouse(true) end
end)
