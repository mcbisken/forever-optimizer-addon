-- Forever Optimizer tests (run by tests/run_tests.py). Every test starts from MOCK.reset().
local ns = FO
local Plan, Checklist, Timers, UI = ns.Plan, ns.Checklist, ns.Timers, ns.UI

-- No fight, window state or setting carries over from the test before.
MOCK.onReset = function()
  Timers.Stop(true)
  ns.char.timers, ns.char.checklistOnReadyCheck, ns.char.bossId = true, true, nil
  if UI.checklist then UI.checklist:Hide() end
end

local function importFixture()
  ns.db.plans = {}
  local ok, msg = UI.Import(FIXTURE_PLAN)
  return ok, msg
end

-- The plan text -----------------------------------------------------------------------------------

TEST("the golden plan (the same text the site's test writes) reads in full", function()
  local p, err = Plan.Parse(FIXTURE_PLAN)
  CHECK(p ~= nil, err)
  EQ(p.class, "Mage"); EQ(p.spec, "Fire"); EQ(p.date, "2026-12-17")
  EQ(#p.bosses, 2)
  local b = p.bosses[1]
  EQ(b.id, 3337); EQ(b.name, "Bandalar, Summit Guardian"); EQ(b.n, 20)
  EQ(#b.pull, 3)
  EQ(b.pull[2].name, "Greater Arcane Elixir"); EQ(b.pull[2].pct, 90); EQ(b.pull[2].ids[1], 11390); EQ(b.pull[2].ids[2], 17539)
  EQ(#b.pull[3].ids, 0, "no ids written as -")
  EQ(b.weapon.mainhand, 85); EQ(b.weapon.offhand, nil)
  EQ(#b.cds, 2); EQ(b.cds[2].name, "Combustion"); EQ(b.cds[2].cd, 180); EQ(b.cds[2].first, 6.5)
  EQ(#b.rates, 1); EQ(b.rates[1].perMin, 21.4)
  EQ(p.bosses[2].name, "Second Boss"); EQ(#p.bosses[2].cds, 0)
  EQ(Plan.Label(p), "Fire Mage")
end)

TEST("pasted with Windows line ends, spaces around and blank lines: the same plan", function()
  local messy = "  \r\n" .. string.gsub(FIXTURE_PLAN, "\n", "\r\n  \r\n") .. "\r\n "
  local p, err = Plan.Parse(messy)
  CHECK(p ~= nil, err)
  EQ(p and #p.bosses, 2)
end)

TEST("a cut-off paste is refused, and says to copy all of it", function()
  local cut = string.sub(FIXTURE_PLAN, 1, string.find(FIXTURE_PLAN, "boss 3338") - 1)
  local p, err = Plan.Parse(cut)
  EQ(p, nil)
  CHECK(string.find(err, "cut off", 1, true), err)
  local wrong = string.gsub(FIXTURE_PLAN, "end 14", "end 13")
  EQ((Plan.Parse(wrong)), nil, "a wrong line count")
end)

TEST("not a plan, a newer plan, nothing: refused with a reason", function()
  local p, err = Plan.Parse("hello")
  EQ(p, nil); CHECK(string.find(err, "should start with FO1", 1, true), err)
  p, err = Plan.Parse("FO2\nspec Mage Fire\nend 1")
  EQ(p, nil); CHECK(string.find(err, "update the addon", 1, true), err)
  p, err = Plan.Parse(nil)
  EQ(p, nil)
  p, err = Plan.Parse("FO1\nspec Mage Fire\nend 1")
  EQ(p, nil); CHECK(string.find(err, "no bosses", 1, true), err)
  p, err = Plan.Parse(string.rep("x", 200001))
  EQ(p, nil)
end)

TEST("text is only read, never run: Lua in a name stays a name", function()
  local evil = "FO1\nspec Mage Fire\nboss 1 os.exit() end\nn 3\npull 90 1 ]]..error('x')..[[\nend 4"
  local p, err = Plan.Parse(evil)
  CHECK(p ~= nil, err)
  EQ(p.bosses[1].name, "os.exit() end")
  EQ(p.bosses[1].pull[1].name, "]]..error('x')..[[")
end)

TEST("unknown lines (a newer site) are skipped; bad numbers drop the row", function()
  local p, err = Plan.Parse("FO1\nspec Mage Fire\nfuture thing 1 2\nboss 7 B\nn x\ncd abc 1 2 Bad\ncd 0 1 2 Zero\nrate 3.5 - Frostbolt\nend 7")
  CHECK(p ~= nil, err)
  EQ(p.bosses[1].n, 0); EQ(#p.bosses[1].cds, 0); EQ(p.bosses[1].rates[1].name, "Frostbolt")
end)

TEST("a spell matches a row by id; by name only when the row has no ids", function()
  local row = { ids = { 11129 }, name = "Combustion" }
  CHECK(Plan.Matches(row, 11129, "Combustion"), "id")
  CHECK(not Plan.Matches(row, 1, "Combustion"), "another id, same name")
  local named = { ids = {}, name = "Rumsey Rum Black Label" }
  CHECK(Plan.Matches(named, 5, "rumsey rum black label"), "name, any case")
end)

-- Import ------------------------------------------------------------------------------------------

TEST("import keeps the plan for the class and picks its first boss", function()
  local ok, msg = importFixture()
  CHECK(ok, msg)
  CHECK(string.find(msg, "Fire Mage imported: 2 bosses", 1, true), msg)
  EQ(ns.char.bossId, 3337)
  EQ(ns.currentPlan().bosses[2].id, 3338)
  EQ(ns.currentBoss().name, "Bandalar, Summit Guardian")
end)

TEST("a plan for another class is refused and nothing is kept", function()
  ns.db.plans = {}
  MOCK.class = "WARRIOR"
  local ok, msg = UI.Import(FIXTURE_PLAN)
  CHECK(not ok, "refused")
  EQ(msg, "This plan is for Fire Mage; this character is a Warrior.")
  EQ(ns.db.plans.Mage, nil)
  EQ(ns.currentPlan(), nil)
end)

TEST("the import box: a bad paste shows why and stays open; a good one closes and says so", function()
  ns.db.plans = {}
  UI.ShowImport()
  local f = UI.import
  f.box:SetText("nonsense")
  MOCK.click(f.ok)
  CHECK(f:IsShown(), "still open")
  CHECK(string.find(f.error:GetText(), "FO1", 1, true), f.error:GetText())
  f.box:SetText(FIXTURE_PLAN)
  MOCK.click(f.ok)
  CHECK(not f:IsShown(), "closed")
  CHECK(MOCK.printed("plan for Fire Mage imported"), MOCK.lastPrint())
end)

-- The checklist -----------------------------------------------------------------------------------

TEST("checklist: by spell id, and by name for a buff with no id; weapon oil when most top players use one", function()
  importFixture()
  MOCK.auras = { { spellId = 17628, name = "Supreme Power" }, { spellId = 999, name = "Rumsey Rum Black Label" } }
  local rows = Checklist.For(ns.currentBoss())
  EQ(#rows, 4)
  EQ(rows[1].name, "Supreme Power"); CHECK(rows[1].have, "flask up"); CHECK(rows[1].needed, "needed")
  EQ(rows[2].name, "Greater Arcane Elixir"); CHECK(not rows[2].have, "elixir missing")
  CHECK(rows[3].have, "rum by name"); CHECK(not rows[3].needed, "35%: not needed")
  EQ(rows[4].name, "Weapon oil or stone (main hand)"); CHECK(not rows[4].have, "no oil")
  local missing = Checklist.Missing(rows)
  EQ(table.concat(missing, ", "), "Greater Arcane Elixir, Weapon oil or stone (main hand)")
end)

TEST("checklist: the second rank of an elixir counts (any of the ids)", function()
  importFixture()
  MOCK.auras = { { spellId = 11390, name = "Arcane Elixir" } }
  CHECK(Checklist.For(ns.currentBoss())[2].have, "11390")
end)

TEST("checklist: never in combat, and a hidden or throwing aura read is no error", function()
  importFixture()
  MOCK.combat = true
  local rows, why = Checklist.For(ns.currentBoss())
  EQ(rows, nil); EQ(why, "combat")
  MOCK.combat = false
  MOCK.auraLock = true
  rows, why = Checklist.For(ns.currentBoss())
  EQ(rows, nil); EQ(why, "hidden")
  MOCK.auraLock = false
  MOCK.auras = { { spellId = MOCK.SECRET, name = "x" } }
  rows, why = Checklist.For(ns.currentBoss())
  EQ(rows, nil); EQ(why, "hidden")
  MOCK.auras = {}
  MOCK.weaponSecret = true
  rows = Checklist.For(ns.currentBoss())
  EQ(#rows, 3, "weapon row left out when hidden")
end)

TEST("checklist: the off hand only when it holds a weapon", function()
  ns.db.plans = {}
  UI.Import("FO1\nspec Mage Fire\nboss 1 B\nn 5\nweapon mainhand 90\nweapon offhand 90\nend 5")
  MOCK.weapon = { main = true, off = false, offWeapon = false }
  EQ(#Checklist.For(ns.currentBoss()), 1)
  MOCK.weapon.offWeapon = true
  local rows = Checklist.For(ns.currentBoss())
  EQ(#rows, 2); CHECK(not rows[2].have, "off hand bare")
end)

TEST("ready check: checks quietly and shows the list; entering combat hides it", function()
  importFixture()
  MOCK.auras = {}
  MOCK.fire("READY_CHECK", "Leader", 30)
  CHECK(MOCK.printed("missing Supreme Power"), MOCK.lastPrint())
  CHECK(UI.checklist:IsShown(), "shown")
  EQ(UI.checklist.rows[1].icon.texture, "Interface\\RaidFrame\\ReadyCheck-NotReady")
  MOCK.fire("PLAYER_REGEN_DISABLED")
  CHECK(not UI.checklist:IsShown(), "hidden in combat")
end)

TEST("ready check with the option off, or no plan: nothing", function()
  importFixture()
  ns.char.checklistOnReadyCheck = false
  MOCK.fire("READY_CHECK", "Leader", 30)
  EQ(#MOCK.prints, 0)
  ns.char.checklistOnReadyCheck = true
  ns.db.plans = {}
  MOCK.fire("READY_CHECK", "Leader", 30)
  EQ(#MOCK.prints, 0, "no plan: quiet at a ready check")
end)

-- The timers --------------------------------------------------------------------------------------

TEST("encounter start: the boss from the plan by its id, timers due at the top players' first press", function()
  importFixture()
  ns.char.bossId = 3338
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  CHECK(Timers.Running(), "running")
  EQ(ns.char.bossId, 3337, "switched to the boss being pulled")
  local rows = Timers.Rows()
  EQ(rows[1].name, "Evocation"); EQ(rows[1].left, 2)
  EQ(rows[2].name, "Combustion"); EQ(rows[2].left, 6.5)
  CHECK(UI.timers:IsShown(), "timers shown")
end)

TEST("your cast moves the next one a cooldown later; the frame says now when due", function()
  importFixture()
  MOCK.spells[11129] = "Combustion"
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.advance(7)
  EQ(UI.TimeText(Timers.Rows()[1].left), "|cff5fd49dnow|r")
  MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11129)
  local combust
  for _, r in ipairs(Timers.Rows()) do if r.name == "Combustion" then combust = r end end
  EQ(combust.left, 180); EQ(combust.casts, 1)
  MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "guid", 11129)
  EQ(combust.casts, 1, "someone else's cast")
end)

TEST("a hidden spell id: the top players' rhythm, no error, and no count of your casts at the end", function()
  importFixture()
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", MOCK.SECRET)
  MOCK.advance(50)
  local at50 = {}
  for _, r in ipairs(Timers.Rows()) do at50[r.name] = r.left end
  CHECK(math.abs(at50.Evocation - 72) < 1e-9, "Evocation counts down to its next slot (2:02): " .. at50.Evocation)
  CHECK(math.abs(at50.Combustion - 136.5) < 1e-9, "Combustion counts down to 3:06.5: " .. at50.Combustion)
  MOCK.advance(140)
  local combust
  for _, r in ipairs(Timers.Rows()) do if r.name == "Combustion" then combust = r end end
  CHECK(math.abs(combust.left - (186.5 - 190)) < 1e-9, "next slot at 3:06.5: " .. combust.left)
  MOCK.fire("ENCOUNTER_END", 3337, "Bandalar", 14, 20, 1)
  CHECK(MOCK.printed("hid your casts"), MOCK.lastPrint())
  CHECK(not Timers.Running(), "stopped")
end)

TEST("after the fight: chances to press each cooldown, and casts per minute against the top players", function()
  importFixture()
  MOCK.spells = { [11129] = "Combustion", [25306] = "Fireball" }
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.advance(10)
  MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 11129)
  for _ = 1, 40 do MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 25306) end
  MOCK.advance(190)
  MOCK.fire("ENCOUNTER_END", 3337, "Bandalar", 14, 20, 1)
  CHECK(MOCK.printed("Bandalar, Summit Guardian, 3:20:"), MOCK.prints[1])
  CHECK(MOCK.printed("Combustion: pressed 1 of 2 chances (top players: first at 0:07, then every 3:00)."), table.concat(MOCK.prints, " / "))
  CHECK(MOCK.printed("Evocation: pressed 0 of 2 chances"), table.concat(MOCK.prints, " / "))
  CHECK(MOCK.printed("Fireball: 12.0 per minute (top players 21.4 per active minute)."), table.concat(MOCK.prints, " / "))
end)

TEST("a death in an encounter does not end it; a short fight (a reset) says nothing", function()
  importFixture()
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.fire("PLAYER_REGEN_ENABLED")
  CHECK(Timers.Running(), "still running after leaving combat")
  MOCK.advance(5)
  MOCK.fire("ENCOUNTER_END", 3337, "Bandalar", 14, 20, 0)
  CHECK(not Timers.Running(), "stopped")
  EQ(#MOCK.prints, 0, "under 15 s: quiet")
end)

TEST("no plan: an encounter starts nothing; a hidden encounter id is no error", function()
  ns.db.plans = {}
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  CHECK(not Timers.Running(), "no plan")
  importFixture()
  MOCK.fire("ENCOUNTER_START", MOCK.SECRET, "Bandalar, Summit Guardian", 14, 20)
  CHECK(Timers.Running(), "a hidden id: found by its name")
  EQ(Timers.Fight().boss.id, 3337)
  Timers.Stop(true)
end)

TEST("/fo start by hand ends when you leave combat; timers off: no frame", function()
  importFixture()
  ns.char.timers = false
  ns.Command("start")
  CHECK(Timers.Running(), "running")
  CHECK(not (UI.timers and UI.timers:IsShown()), "no frame with timers off")
  MOCK.advance(20)
  MOCK.fire("PLAYER_REGEN_ENABLED")
  CHECK(not Timers.Running(), "stopped")
  ns.char.timers = true
end)

-- The window --------------------------------------------------------------------------------------

TEST("the window: plan, boss, stepping through bosses, buttons off without a plan", function()
  ns.db.plans = {}
  UI.Window():Hide()
  UI.Toggle()
  local f = UI.window
  CHECK(f:IsShown(), "open")
  EQ(f.plan:GetText(), "No plan for Mage yet: import one from the site.")
  CHECK(not f.check:IsEnabled(), "check off")
  importFixture()
  CHECK(string.find(f.plan:GetText(), "Fire Mage", 1, true), f.plan:GetText())
  EQ(f.boss:GetText(), "Bandalar, Summit Guardian")
  EQ(f.detail:GetText(), "3 buffs at the pull, 2 cooldowns, from 20 top players.")
  MOCK.click(f.next)
  EQ(f.boss:GetText(), "Second Boss")
  MOCK.click(f.next)
  EQ(f.boss:GetText(), "Bandalar, Summit Guardian", "wraps around")
  MOCK.click(f.prev)
  EQ(f.boss:GetText(), "Second Boss")
  MOCK.click(f.test)
  CHECK(Timers.Running(), "test timers")
  EQ(f.test:GetText(), "Stop timers")
  MOCK.click(f.test)
  CHECK(not Timers.Running(), "stopped")
end)

TEST("slash commands: help for anything unknown", function()
  ns.Command("what")
  CHECK(MOCK.printed("/fo import"), MOCK.lastPrint())
  EQ(SlashCmdList.FOREVEROPTIMIZER, ns.Command)
end)

TEST("what to practise (train lines, from your own fights): read before the bosses, at most 8, unknown to older plans", function()
  local text = "FO1\nspec Mage Fire\ntrain Keep Scorch up\ntrain Hit by Flame Wreath 6 times\nboss 7 B\ntrain not here\nend 5"
  local p, err = Plan.Parse(text)
  CHECK(p ~= nil, err)
  EQ(#p.train, 2); EQ(p.train[1], "Keep Scorch up"); EQ(p.train[2], "Hit by Flame Wreath 6 times")
  EQ(#Plan.Parse(FIXTURE_PLAN).train, 0)
  local many = { "FO1", "spec Mage Fire" }
  for i = 1, 12 do table.insert(many, "train T" .. i) end
  table.insert(many, "boss 7 B"); table.insert(many, "end " .. (#many - 1))
  EQ(#Plan.Parse(table.concat(many, "\n")).train, 8)
end)

TEST("the checklist names what you practise (also at a ready check)", function()
  ns.db.plans = {}
  local ok, msg = UI.Import("FO1\nspec Mage Fire\ntrain Keep Scorch up\nboss 3337 Bandalar\npull 100 17628 Supreme Power\nend 4")
  CHECK(ok, msg)
  Checklist.Run(ns.currentBoss())
  CHECK(MOCK.printed("Practise: Keep Scorch up"), MOCK.lastPrint())
end)

TEST("the checklist disappears after 30 seconds", function()
  importFixture()
  Checklist.Run(ns.currentBoss())
  CHECK(UI.checklist:IsShown(), "shown")
  MOCK.advance(31)
  CHECK(not UI.checklist:IsShown(), "gone")
end)

TEST("casts: the game sends only your own (a unit event for the player); the addon never compares the unit", function()
  EQ(ns.eventFrame.unitEvents.UNIT_SPELLCAST_SUCCEEDED, "player")
  CHECK(not ns.eventFrame.events.UNIT_SPELLCAST_SUCCEEDED, "not a plain event (every raid member's casts)")
end)

TEST("a hidden rhythm slot stays 'now' for a few seconds, then counts to the next", function()
  importFixture()
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", MOCK.SECRET)
  MOCK.advance(9)
  local c
  for _, r in ipairs(Timers.Rows()) do if r.name == "Combustion" then c = r end end
  CHECK(math.abs(c.left - (6.5 - 9)) < 1e-9, "2.5 s after its slot: still now " .. c.left)
  MOCK.advance(3)
  for _, r in ipairs(Timers.Rows()) do if r.name == "Combustion" then c = r end end
  CHECK(math.abs(c.left - (186.5 - 12)) < 1e-9, "5.5 s after: the next slot " .. c.left)
end)

TEST("weapon oils read with C_PaperDollInfo (WoW: Forever), the old globals only as a fallback", function()
  MOCK.weapon = { main = true, off = false, offWeapon = true }
  local w = Checklist.ReadWeapons()
  EQ(w.mainhand, true); EQ(w.offhand, false); EQ(w.offWeapon, true)
  MOCK.oldWeaponApi(true)
  w = Checklist.ReadWeapons()
  EQ(w.mainhand, true, "fallback"); EQ(w.offWeapon, true, "fallback")
  MOCK.oldWeaponApi(false)
  MOCK.weaponSecret = true
  EQ(Checklist.ReadWeapons(), nil, "hidden")
end)

TEST("a cooldown this character does not know (a racial, another spec's spell) is left out of the timers", function()
  importFixture()
  MOCK.known = { [11129] = true }
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  local rows = Timers.Rows()
  EQ(#rows, 1); EQ(rows[1].name, "Combustion")
end)

TEST("a cooldown long overdue (never pressed) sorts below the ones coming up", function()
  importFixture()
  MOCK.spells[11129] = "Combustion"
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.advance(8)
  MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11129)
  MOCK.advance(30)
  local rows = Timers.Rows()
  EQ(rows[1].name, "Combustion", "coming up first"); EQ(rows[2].name, "Evocation")
end)

TEST("a boss the plan does not have: no timers (never another boss's); its name still finds it when the ids differ", function()
  importFixture()
  MOCK.fire("ENCOUNTER_START", 9999, "Onyxia", 14, 20)
  CHECK(not Timers.Running(), "no timers for a boss outside the plan")
  CHECK(MOCK.printed("no plan for Onyxia"), MOCK.lastPrint())
  MOCK.fire("ENCOUNTER_END", 9999, "Onyxia", 14, 20, 1)
  MOCK.fire("ENCOUNTER_START", 1084, "Second Boss", 14, 20)
  CHECK(Timers.Running(), "found by name")
  EQ(Timers.Fight().boss.id, 3338)
  EQ(ns.char.bossId, 3338)
end)

TEST("plans are kept per spec: a Frost plan does not replace the Fire plan; each character uses the one it imported", function()
  importFixture()
  local frost = string.gsub(FIXTURE_PLAN, "spec Mage Fire", "spec Mage Frost")
  local ok = UI.Import(frost)
  CHECK(ok, "frost imported")
  CHECK(ns.db.plans["Mage-Fire"] ~= nil, "fire kept")
  CHECK(ns.db.plans["Mage-Frost"] ~= nil, "frost kept")
  EQ(ns.currentPlan().spec, "Frost")
  ns.char.planKey = "Mage-Fire"
  EQ(ns.currentPlan().spec, "Fire", "the other character")
  ns.char.planKey = nil
  CHECK(ns.currentPlan() ~= nil, "a new character of the class gets one of them")
end)

TEST("a cooldown under a second in a pasted plan is not a cooldown (skipped)", function()
  local tiny = string.gsub(FIXTURE_PLAN, "cd 120000 2000", "cd 1 2000")
  local p = Plan.Parse(tiny)
  CHECK(p ~= nil, "still a plan")
  EQ(#p.bosses[1].cds, 1, "the 1 ms row is skipped")
end)

TEST("the timers let clicks through in combat (they can be dragged out of combat only)", function()
  importFixture()
  MOCK.fire("ENCOUNTER_START", 3337, "Bandalar", 14, 20)
  MOCK.combat = true
  MOCK.fire("PLAYER_REGEN_DISABLED")
  EQ(UI.timers.mouse, false)
  MOCK.combat = false
  MOCK.fire("PLAYER_REGEN_ENABLED")
  EQ(UI.timers.mouse, true)
end)

TEST("/fo debug shows the last error the addon caught (or that there is none)", function()
  ns.lastError = nil
  ns.Command("debug")
  CHECK(MOCK.printed("no errors"), MOCK.lastPrint())
  ns.lastError = "Timers.lua:1: boom"
  ns.Command("debug")
  CHECK(MOCK.printed("Timers.lua:1: boom"), MOCK.lastPrint())
end)
