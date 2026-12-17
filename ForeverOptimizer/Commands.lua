-- /fo and /foptimizer.
local _, ns = ...

local HELP = {
  "/fo  open the window",
  "/fo import  paste a plan from the site",
  "/fo check  check your buffs for the chosen boss (out of combat)",
  "/fo start  start the timers by hand (a target dummy); they stop when you leave combat",
  "/fo stop  stop the timers",
  "/fo reset  put the timers back in the middle of the screen",
  "/fo debug  show the last error the addon caught (for a bug report)",
}

function ns.Command(msg)
  local cmd = string.lower(string.match(msg or "", "^%s*(%S*)") or "")
  if cmd == "" then
    ns.UI.Toggle()
  elseif cmd == "import" then
    ns.UI.ShowImport()
  elseif cmd == "check" then
    ns.Checklist.Run(ns.currentBoss())
  elseif cmd == "start" then
    local boss = ns.currentBoss()
    if boss then ns.Timers.Start(boss, nil) else ns.print("no plan yet: /fo import") end
  elseif cmd == "stop" then
    ns.Timers.Stop(false)
  elseif cmd == "debug" then
    ns.print(ns.lastError and ("last error: " .. ns.lastError) or "no errors caught since the game started.")
  elseif cmd == "reset" then
    ns.char.timersPoint = nil
    if ns.UI.timers then
      ns.UI.timers:ClearAllPoints()
      ns.UI.timers:SetPoint("CENTER", 300, -120)
    end
  else
    for _, line in ipairs(HELP) do ns.print(line) end
  end
end

SLASH_FOREVEROPTIMIZER1 = "/fo"
SLASH_FOREVEROPTIMIZER2 = "/foptimizer"
SlashCmdList.FOREVEROPTIMIZER = ns.Command
