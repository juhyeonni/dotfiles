# Input source switching

Korean/English switching happens **inside one input method**, Ongeul
([hiking90/ongeul](https://github.com/hiking90/ongeul)). Japanese stays on Apple's input method and
is reached with the OS-native 英数/かな keys. Karabiner
(`home/dot_config/karabiner/karabiner.json`) is the only program involved; Hammerspoon no longer
switches anything (`home/dot_hammerspoon/init.lua` is a stub that explains why).

| Key | Karabiner sends | Result |
|-----|-----------------|--------|
| `caps lock` | `shift+space` | Ongeul toggles Korean ↔ English. In Japanese it leaves Japanese for the Ongeul mode you were in before. |
| `shift+cmd+space` | `japanese_kana` / `japanese_eisuu` | Ongeul → Japanese. From Japanese back to the Ongeul mode (Korean or English) you left. |

## Why Ongeul

With Apple's Korean input method every Korean ↔ English switch changes the OS input source
(`TISSelectInputSource`). For CJK sources that call can update the menu bar and TIS while the
focused app's text input client keeps the old source, so Korean is shown and English is typed
([Karabiner-Elements #1602](https://github.com/pqrs-org/Karabiner-Elements/issues/1602)). Everything
that still goes through that API failed in testing: holding keys during the switch, selecting the
source twice, a delayed second select, bouncing through another source, re-focusing the focused UI
element through Accessibility. Only the app-switch case improved (with the bounce), a focused app
still failed a few percent of the time.

Measured in a Tart VM with the same harness (synthetic typing into TextEdit right after a switch):

| | Apple Korean | Ongeul |
|---|---|---|
| en → ko, app already focused (A) | 25/40 wrong | 0/40 |
| ko → en, app already focused (A) | 0/40 | 0/40 |
| switch app, then toggle (C) | en → ko failed every time on the host | en → ko 0/24, ko → en 3/24 |

Ongeul keeps Korean and English in one input source, so there is no OS switch to go stale.

## Setup

1. Install the package and log out and back in (the input source list only refreshes then):
   `sudo installer -pkg Ongeul-<version>.pkg -target /` (release assets on GitHub).
2. System Settings → Keyboard → Input Sources → Edit… → `+` → add **Ongeul (Korean)** and
   **Ongeul (English)**. Third-party input methods cannot be enabled from a script, only from this
   dialog. Keep Apple's Korean source as a fallback; ABC cannot be removed anyway.
3. Grant Accessibility to Ongeul (it watches Shift+Space with an event tap) and Input Monitoring to
   Karabiner.
4. Make Shift+Space the toggle, then restart the input method and select it again:
   `defaults write io.github.hiking90.inputmethod.Ongeul toggleKey shiftSpace`, `pkill -x Ongeul`.
   Ongeul also turns ESC into "English" by default (Vim mode); `escapeToEnglish` turns that off.

## Karabiner details

- The old `caps_lock → f19` was in the profile's top level and in each keyboard under `devices[]`.
  Both are gone; a leftover device entry silently wins over a complex rule.
- One keyboard (vendor 1133, product 49312) has `ignore: true`, so no rule applies to it.
- Going Ongeul → Japanese stores the mode in the Karabiner variable `ongeul_prev_mode`. Coming back
  presses 英数 (ABC) first and selects the stored source 300 ms later through
  `to_delayed_action`. Selecting Ongeul straight from Japanese failed almost every time in testing,
  going through ABC first did not. The variable resets when Karabiner restarts.
- Right option is unmapped.

## Known limits

- ko → en right after switching apps still fails about one time in ten in the VM. Ongeul restores a
  per-app mode when an app activates, which is the suspect; unconfirmed.
- herdr's `switch_ascii_input_source_in_prefix` is off, because it switches the source through the
  same API. Prefix keys typed in Korean mode are not verified. Turn it back on if they stop working.
- The cursor-side 한/A indicator is off here (`TSMLanguageIndicatorEnabled=false`), so a switch
  shows only in the menu bar.
- Ongeul is young (single maintainer, 0.x). It sees every key you type, like any input method.
  The release is Developer ID signed and notarized, and its source only reaches the network for the
  GitHub update check. Apple's input method stays installed so reverting is one click.
