# Tomo

A small focus timer for the Mac. Tomo is a tomato that sits on the side of your screen, or only in
the menu bar if you prefer, and counts down the time left to focus. When it runs out, Tomo tells you
to rest and counts that down too.

![Every state of the floating timer, the banners, the icon and the menu bar item](docs/tomo.png)

- Red means focus, green means rest, blue means the long rest.
- The floating timer stays on top of other windows, on every desktop, without taking the keyboard.
- No account, no network, no Dock icon. Needs macOS 13 or later; tested on
  macOS 15 and 26.

## Install

1. Get `Tomo.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move `Tomo` to your Applications folder and open it.
3. The first time, macOS blocks it: *"Tomo" Not Opened. Apple could not verify "Tomo" is free of
   malware that may harm your Mac or compromise your privacy.* Click **Done**, not Move to Trash.
4. Open System Settings, go to Privacy & Security, scroll down to Security and click **Open Anyway**.
   The button is there for about an hour after step 3. macOS may ask for your password.

macOS says this because Tomo is not signed with a paid Apple developer account or checked by Apple.
If you would rather not click past the warning, you can read the code and
[build it yourself](#build-it-yourself).

## Use

| Do this | To |
|---|---|
| Click Tomo | Start or pause |
| Drag Tomo | Put it anywhere on screen |
| Hover over Tomo | Restart this timer, or skip to the next part |
| Right-click Tomo, or click the menu bar icon | Everything else |

From the menu you can change the rhythm, set your own times, hide the floating timer (the menu bar
keeps counting), hide the time in the menu bar, turn sounds off, stop the next focus round from
starting by itself, and open Tomo at login.

If the Mac goes to sleep in the middle of a focus round, the round pauses, and carries on by itself
if the Mac wakes within two minutes. A rest keeps counting through sleep, because resting away from
the Mac is still resting.

## Why these times

Research has not found one best number, and the studies below disagree on whether fixed or
self-chosen breaks work better. Short breaks do tend to lift energy and cut fatigue, so the best
rhythm is one you will keep. Tomo offers three, plus your own.

| Rhythm | Focus | Rest | Where it comes from |
|---|---|---|---|
| **Classic** (default) | 25 min | 5 min, and 20 min after every 4th round | The Pomodoro rhythm, and the only one of the three that the studies below tested. |
| Long focus | 52 min | 17 min | DeskTime's 2014 look at the most productive 10% of its users. Company data, not a peer-reviewed study. |
| Deep work | 90 min | 20 min | Popular with coaches for hard creative work. The evidence for exactly 90 minutes is thin. |
| Custom | yours | yours | Starts at 30 and 5. |

What the default rests on:

- **Planned breaks can feel better than resting at will.** In a study of 87 university students, those
  on a fixed schedule (24 minutes on and 6 off, or 12 on and 3 off) reported better concentration and
  motivation and less fatigue than those who chose their own breaks, and completed about as much in
  less time ([Biwer et al., 2023](https://doi.org/10.1111/bjep.12593)). A later study of 176 students
  found the opposite for 12 on and 3 off: energy, concentration and motivation were higher with
  self-chosen breaks ([Göksu et al., 2026](https://doi.org/10.3390/bs16071158)).
- **It is a good default, not a law.** A study of 94 students found no overall difference in
  productivity or task completion between 25/5, a flexible scheme and self-chosen breaks. On strict
  25/5, motivation fell faster than with self-chosen breaks and fatigue tended to rise faster, although
  average levels did not differ ([Smits et al., 2025](https://doi.org/10.3390/bs15070861)). Skip or
  restart freely.
- **Short breaks restore some energy.** A review of 22 study samples found that breaks of up to 10
  minutes give a small but significant lift in vigor and drop in fatigue, with no significant effect
  on performance overall. Longer breaks did more for performance, and the authors suggest that very
  demanding work may need more than 10 minutes
  ([Albulescu et al., 2022](https://doi.org/10.1371/journal.pone.0272460)). The 20 minute long rest
  follows that suggestion; none of these studies tested it.
- **A 25 + 5 cycle gets you moving every half hour.** In a Columbia University lab study of 11 adults,
  a 5 minute walk every 30 minutes was the only schedule that significantly lowered blood sugar. Mood
  and fatigue improved on every schedule except 1 minute an hour
  ([Duran et al., 2023](https://doi.org/10.1249/MSS.0000000000003109), as reported by
  [NBC News](https://www.nbcnews.com/health/health-news/walking-enough-science-finds-undo-health-risks-sitting-day-rcna65575)).
- **Rest your eyes too.** Eye doctors suggest looking at something about 20 feet away for 20 seconds
  every 20 minutes ([the 20-20-20 rule](https://www.healthline.com/health/eye-health/20-20-20-rule)).

The 52/17 figure and its later updates are on [DeskTime's blog](https://desktime.com/blog/52-17).

## Build it yourself

On a Mac with Xcode or the Command Line Tools:

```sh
./build.sh --install     # builds build/Tomo.app, copies it to /Applications, opens it
swift test               # the unit tests (needs Xcode)
bash scripts/test-install.sh   # the installer's test, with made-up apps
```

The repository also builds on GitHub: **Actions, Build, Run workflow**. That run tests the timer,
builds the app, draws every state into `build/snapshots`, and drives the real app with synthetic
clicks on the runner's desktop (`scripts/smoke-test.sh`). Pushing a tag like `v1.0.2` does the same
for both Apple silicon and Intel and publishes `Tomo.zip` as a release. Set the same version in
`Resources/Info.plist` first.

## How it is put together

- `Sources/TomoCore` is the timer as plain data: rhythms, the focus and rest state machine, daily
  totals. It never reads the clock itself, so its rules can be tested without waiting (33 unit
  tests in `Tests/TomoCoreTests`).
- `Sources/Tomo` is the Mac app: the menu bar item, the floating timer, the banners, the menus
  (14 unit tests in `Tests/TomoTests`).
- `Tomo --snapshot <folder>`, `--render-icon <folder>` and a handful of `--debug-...` flags (listed
  in `Sources/Tomo/Support.swift`) exist for the build and the smoke test. Opening the app normally
  uses none of them.

## Author

Created and maintained by Wei-Han (Steven) Chen · [stvn0a0.dev](https://stvn0a0.dev)

Released under the [MIT License](LICENSE).
