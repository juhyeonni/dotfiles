# Input source switching

Korean/English switching happens **inside one input method**, Ongeul
([hiking90/ongeul](https://github.com/hiking90/ongeul)). Japanese stays on Apple's input method.
Switching between the two goes through [macism](https://github.com/laishulu/macism), which Karabiner
(`home/dot_config/karabiner/karabiner.json`) runs. Hammerspoon no longer switches anything
(`home/dot_hammerspoon/init.lua` is a stub that explains why).

| Key | In Ongeul | In Japanese |
|-----|-----------|-------------|
| `caps lock` | Karabiner sends a `right_option` tap, Ongeul toggles Korean ↔ English | `macism` → Ongeul (Korean) |
| `shift+cmd+space` | `macism` → Japanese | `macism` → Ongeul (Korean) |

## Setup

1. Install the package and log out and back in (the input source list only refreshes then):
   `sudo installer -pkg Ongeul-<version>.pkg -target /` (release assets on GitHub).
2. System Settings → Keyboard → Input Sources → Edit… → `+` → add **Ongeul (Korean)** and
   **Ongeul (English)**. Third-party input methods cannot be enabled from a script, only from this
   dialog. Keep Apple's Korean source as a fallback; ABC cannot be removed anyway.
3. Grant Accessibility to Ongeul (it watches the toggle key with an event tap) and Input Monitoring to
   Karabiner.
4. Make right option the Ongeul toggle, then restart the input method and select it again:
   `defaults write io.github.hiking90.inputmethod.Ongeul toggleKey rightOption`, `pkill -x Ongeul`.
   Ongeul also turns ESC into "English" by default (Vim mode); `escapeToEnglish` turns that off.
5. `chezmoi apply` puts macism v4.0.0 at `~/.local/bin/macism` (`home/.chezmoiexternal.toml.tmpl`).
   The Homebrew tap is not used: its formula is stuck at 3.1.1, which lacks the switching below.

## Why macism

`TISSelectInputSource` from another process (Karabiner's `select_input_source`, Hammerspoon,
im-select) commits the source system-wide before the focused app hears about it; for CJKV sources
the menu bar changes and the app keeps typing in the old one
([Karabiner-Elements #1602](https://github.com/pqrs-org/Karabiner-Elements/issues/1602)). macism v4
instead asks the focused app to switch through its Text Services Manager port, the way the Input
menu does, and falls back to briefly stealing focus with a temporary window.

Measured by switching and typing `a` immediately, 20 round trips each:

| Approach | TextEdit | Ghostty |
|---|---|---|
| macism (Japanese ↔ Ongeul Korean) | 0/40 wrong | 0/40 wrong |
| `TISSelectInputSource` (macism `--no-tsm`, no wait) | Japanese failed 20/20 | — |

Tried and dropped:

| Approach | Problem |
|---|---|
| Ongeul `shiftSpace`, caps lock → `shift+space` | Toggle lost while space is held: the synthetic space collides with the physical one. |
| Ongeul `hangulKey`, caps lock → `japanese_kana` | Ongeul then eats keycode 104, so かな can no longer reach Japanese. |
| 英数 → かな / ABC detours | 英数 lands in Ongeul's English mode, or in ABC, which Ongeul's `inputSourceLock` pulls back through the stale API; visible double switches and bounces back to Japanese. |
| かな / 英数 keys alone | Occasional dropped switch (1 in 10–15 in some runs). |
| macOS "Select the previous input source" shortcut | Not wanted: depends on history, not on a target. |

Ongeul's `rightOption` toggle survives a held space: a key down during the tap (space's key repeat
included) toggles at once instead of cancelling (`suppressToggleModifier`, on by default).
Ongeul's `capsLock` mode is not used: it needs the Input Monitoring permission on top of
Accessibility, and was not tried further.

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

## Karabiner details

- The old `caps_lock → f19` was in the profile's top level and in each keyboard under `devices[]`.
  Both are gone; a leftover device entry silently wins over a complex rule.
- One keyboard (vendor 1133, product 49312) has `ignore: true`, so no rule applies to it.
- `shell_command` runs `"$HOME/.local/bin/macism" <id>`, then checks and selects again if needed
  (see the Ongeul bug below). macism keeps a server
  (`macism --serve`, socket `~/.local/state/macism/sock`) after the first call, so later switches
  skip process startup.
- Caps lock held with another key sends right option + that key, which Ongeul strips back to the
  plain key (`suppressToggleModifier`).

## Ongeul bug: a switch within 0.6 s of the English toggle (worked around in Karabiner)

Reported as [hiking90/ongeul#39](https://github.com/hiking90/ongeul/issues/39). The dead toggle
described below has a fix in [#40](https://github.com/hiking90/ongeul/pull/40); the undone switch
is still open.

After a toggle, Ongeul holds back the call that tells macOS about the new mode until 0.6 s after
the last keystroke, because sending it at once stalls typing. When its session ends first, Ongeul
sends the held call right then (`deactivateServer` → `flushSelectMode()`). If the session ended
because another input source was chosen, that call re-selects Ongeul English over the new source.
Measured on Ongeul master f1576fa (0.4.2 is the same here): toggle to English, pick Japanese 0.3 s
later, and the switch is undone in 3/20 runs (Ghostty) to 6/8 runs (a test app). After 2 s it is
0/8.

Leaving that way also leaves Ongeul marked as out of sync with macOS. Coming back then puts the
menu bar on English with the engine on Korean, and the toggle key stops working (7/8 runs) until
the next round trip through Japanese.

Both `macism` commands therefore select, wait 0.1 s, read the current source, and select again when
it is not the one asked for. The second select always holds: the first one used up the held call.

| Toggle to English, 0.3 s later… | Select once | Select, check, select again |
|---|---|---|
| …go to Japanese, type | 6/8 wrong | 0/24 wrong (17 needed the second select) |
| …go to Japanese, come back, toggle twice | 7/8 wrong | 0/12 wrong |

When the second select is needed, the menu bar flickers once (Japanese → Ongeul → Japanese).

Patching Ongeul instead did not work out. Three variants were built and measured; each fixed the
switch and broke something else:

| Patch to `deactivateServer` | Breaks |
|---|---|
| Always drop the held call | Mode is lost on a quick app switch (14/15) |
| Drop it when the frontmost app is unchanged | Mode is lost when moving to another field of the same app (4/5) and through a password field (5/5) |
| Wait 30 ms, send it only if the source is still Ongeul | Mode is lost through a password field (5/5) |

The password field is the hard case: macOS seems to record the mode on entry and restore it on
exit, so the held call has to go out at the moment the session ends, and at that moment nothing
tells a source switch apart from a move to a password field.

An open "Update Available" alert in Ongeul blocks its main queue, so the held call never goes out
on its own and the 0.6 s window never closes. Dismiss the alert, or measurements are meaningless.

## Known limits

- Leaving Japanese always lands in Ongeul's Korean mode. macism v4.0.0 uses the TSM port only for
  sources whose language is CJKV, and Ongeul's English mode reports `en`; macism's master routes
  every input method through it, so returning to English becomes possible after the next release.
- Holding space while pressing caps lock is unverified on real keys (Karabiner ignores synthetic
  events); it follows from Ongeul's source, see above.
- ko → en right after switching apps still fails about one time in ten in the VM. Ongeul restores a
  per-app mode when an app activates, which is the suspect; unconfirmed.
- herdr's `switch_ascii_input_source_in_prefix` is off, because it switches the source through the
  same API. Prefix keys typed in Korean mode are not verified. Turn it back on if they stop working.
- The cursor-side 한/A indicator is off here (`TSMLanguageIndicatorEnabled=false`), so a switch
  shows only in the menu bar.
- Ongeul is young (single maintainer, 0.x). It sees every key you type, like any input method.
  The release is Developer ID signed and notarized, and its source only reaches the network for the
  GitHub update check. Apple's input method stays installed so reverting is one click.
