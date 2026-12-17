# Forever Optimizer (addon)

The in-game companion to [forever-optimizer.vercel.app](https://forever-optimizer.vercel.app) for **WoW: Forever**, for every class.
The site compares your Warcraft Logs fights with the top players of your spec; the addon brings their plan into the game:

- **Before the pull:** at a ready check (or `/fo check`) it looks at your buffs and weapon oils and names what most top players of your spec have up that you do not. Out of combat only.
- **In the boss fight:** timers for your big cooldowns, on the addon's own clock: due when the top players press them, then one cooldown after your own press.
- **After the kill:** how many chances you had to press each cooldown and how many you used, and your casts per minute against the top players.

It reads no buffs in combat and never plays for you: WoW: Forever hides much of combat from addons ("secret" values), and the addon keeps to what the game allows. When the game hides which spell you cast, the timers keep the top players' rhythm instead.

> The addon is new and has **not yet been tried in the live game**. If something does not work, please open an issue with what you saw.

## Install

**WowUp:** choose *World of Warcraft Forever* at the top, go to *Get Addons → Install from URL*, paste
`https://github.com/mcbisken/forever-optimizer-addon` and install. WowUp updates it from the newest release
(each release has a `-forever.zip` and a `release.json` with the `forever` flavor).

**By hand:** download the `-forever.zip` from the [latest release](https://github.com/mcbisken/forever-optimizer-addon/releases/latest)
and unzip it so you get `World of Warcraft\_forever_\Interface\AddOns\ForeverOptimizer`.

## Use

1. On the site, open **Addon**, pick your spec and raid, and copy the plan.
2. In the game, type `/fo`, choose **Import plan**, paste (Ctrl+V) and choose **Import**.
3. That's it: the checklist shows at ready checks, the timers in boss fights.

| Command | What it does |
| --- | --- |
| `/fo` | open the window (plan, boss, settings) |
| `/fo import` | paste a plan |
| `/fo check` | check your buffs for the chosen boss (out of combat) |
| `/fo start`, `/fo stop` | run the timers by hand, e.g. on a target dummy (they stop when you leave combat) |
| `/fo reset` | put the timers back in the middle of the screen |

## The plan text

Plain lines, read with patterns only (pasted text is never run as code). The site writes it; `tests/fixtures/plan-v1.txt`
is the golden file both the site's tests and this addon's tests use.

```
FO1
spec <Class> <Spec>
date <yyyy-mm-dd>
boss <encounter id> <boss name>
n <top logs behind this boss>
pull <percent of top players> <spell ids or -> <buff name>
weapon <mainhand|offhand> <percent with a weapon oil or stone>
cd <cooldown ms> <median first press ms> <spell ids or -> <spell name>
rate <casts per active minute> <spell ids or -> <spell name>
end <number of lines between the first line and this one>
```

## Develop

Tests run the addon in Lua 5.1 against a small stand-in for the game (`tests/wowmock.lua`):

```
pip install -r tests/requirements.txt
python tests/run_tests.py
```

A release is a tag `vX.Y.Z` that matches `## Version` in `ForeverOptimizer.toc`; the workflow runs the tests, packs the zip and
`release.json`, and publishes the release.

## License

MIT. Not affiliated with Blizzard Entertainment or Warcraft Logs.
