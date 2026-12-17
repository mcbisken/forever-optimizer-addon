"""Runs Forever Optimizer in Lua 5.1 (lupa) against tests/wowmock.lua, then tests/tests.lua.

Usage:  python tests/run_tests.py   (needs: pip install -r tests/requirements.txt)
"""
import os
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ADDON = os.path.join(ROOT, "ForeverOptimizer")
TOC = os.path.join(ADDON, "ForeverOptimizer.toc")

# Globals the addon may write; anything else is a leak (a missing "local").
# GetWeaponEnchantInfo, OffhandHasWeapon and C_PaperDollInfo: written by the stand-in game (MOCK.oldWeaponApi), not the addon.
ALLOWED = {"FO", "ForeverOptimizerDB", "ForeverOptimizerCharDB", "SLASH_FOREVEROPTIMIZER1", "SLASH_FOREVEROPTIMIZER2", "GetWeaponEnchantInfo", "OffhandHasWeapon", "C_PaperDollInfo"}


def toc_files():
    with open(TOC, encoding="utf-8") as f:
        return [line.strip() for line in f if line.strip() and not line.startswith("#")]


def main():
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    g = rt.globals()

    def run_file(path, *args):
        with open(path, encoding="utf-8") as f:
            src = f.read()
        load = rt.eval("function(src, name) local f, err = loadstring(src, name); if not f then error(err) end; return f end")
        return load(src, "@" + os.path.relpath(path, ROOT))(*args)

    run_file(os.path.join(HERE, "wowmock.lua"))
    with open(os.path.join(HERE, "fixtures", "plan-v1.txt"), encoding="utf-8") as f:
        g.FIXTURE_PLAN = f.read()
    rt.execute("""
        GLOBAL_WRITES = {}
        setmetatable(_G, { __newindex = function(t, k, v) GLOBAL_WRITES[k] = true; rawset(t, k, v) end })
    """)
    ns = rt.table()
    g.FO = ns
    for rel in toc_files():
        run_file(os.path.join(ADDON, rel), "ForeverOptimizer", ns)
    rt.execute('MOCK.fire("ADDON_LOADED", "ForeverOptimizer")')
    run_file(os.path.join(HERE, "tests.lua"))

    leaks = sorted(str(k) for k in g.GLOBAL_WRITES.keys() if str(k) not in ALLOWED and not str(k).startswith("ForeverOptimizer"))
    res = g.RESULTS
    for line in res.lines.values():
        print(line)
    if leaks:
        print("Globals written by the addon (missing local?):", ", ".join(leaks))
    print(f"{res['pass']} passed, {res['fail']} failed")
    return 1 if (res["fail"] or leaks) else 0


if __name__ == "__main__":
    sys.exit(main())
