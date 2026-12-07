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
Ongeul's `capsLock` mode is out because it does not support Karabiner's virtual HID keyboard.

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
- `shell_command` runs `"$HOME/.local/bin/macism" <id>`. macism keeps a server
  (`macism --serve`, socket `~/.local/state/macism/sock`) after the first call, so later switches
  skip process startup.
- Caps lock held with another key sends right option + that key, which Ongeul strips back to the
  plain key (`suppressToggleModifier`).

## Open issue: English → Japanese within 0.6 s (Ongeul bug, in progress)

Status as of 2026-12-07. Not reported upstream yet.

**Symptom.** Toggle Ongeul to English, keep typing, press `shift+cmd+space` within about 0.6 s of
the last key: the menu bar flickers and you land back in Ongeul English instead of Japanese. From
Korean mode, or after a pause, the switch works. macism is not at fault.

**Cause.** After a toggle Ongeul defers `client.selectMode` (the menu bar / TIS sync) until
0.6 s after the last keystroke (`selectModeIdleInterval`, hard-coded, restarted by every key). If
the session deactivates first, `deactivateServer` calls `flushSelectMode()`, and that selectMode
re-selects Ongeul English over the source macism just chose. The `isOngeulActiveInputSource()`
guard added in Ongeul #38 catches only some of these, because TIS often still reads Ongeul at that
moment.

**Measurements** (synthetic keys, a throwaway Ghostty window, 15 runs each):

| Scenario | Ongeul master f1576fa | Patch below |
|---|---|---|
| A. toggle to English, 0.3 s later macism → Japanese, type | 13/15 wrong | 0/15 wrong |
| B. toggle to English, switch app and back within 0.6 s, type | 0/15 wrong | 14/15 wrong (Korean) |
| C. toggle to English, wait 1 s, read TIS | 15/15 English | 0/15 English |

The official 0.4.1 failed A 10/10. B was confirmed by hand: Korean → English → `cmd+tab` away and
back within a second lands in Korean.

**Patch tried** (`OngeulApp/Sources/OngeulInputController.swift`, `deactivateServer`):

```diff
-        // 보류된 selectMode를 지금 호출 — 입력은 끝났으니 stall이 더 이상 의미 없다.
-        flushSelectMode()
+        // 보류된 selectMode는 폐기한다. deactivate는 다른 입력 소스로의 전환 도중에도 오는데,
+        // 이때 flush하면 Ongeul 모드가 방금 선택된 소스를 덮어쓴다. tisDirty가 남아 있으므로
+        // 다음 activateServer가 모드 불일치를 보고 동기화한다.
+        cancelSelectMode()
```

It fixes A and breaks B: on an app switch the flush is what records English, so dropping it lets
the stale TIS (Korean) win when the app comes back. Why C breaks is not understood.

**Next idea, not built yet.** Flush on an app switch, drop on a source switch. At
`deactivateServer` time an app switch has already changed
`NSWorkspace.shared.frontmostApplication`; a source switch has not. So: drop the pending
selectMode when the frontmost app is still `currentBundleId`, flush otherwise. macism's
TemporaryWindow fallback steals focus and would look like an app switch; it only runs when the
TSM request fails.

**Testing a build.** `./scripts/build.sh` in a clone of hiking90/ongeul gives an ad-hoc signed
`build/aarch64-apple-darwin/Ongeul.app`. Replace `/Library/Input Methods/Ongeul.app` with it
(sudo), `pkill -x Ongeul`, then remove and re-add Ongeul in System Settings → Privacy & Security →
Device Control and Data Access (formerly Accessibility): every ad-hoc build has a new signature.
Revert by reinstalling the official pkg.

**This machine right now** runs the patched ad-hoc build (scenario B broken). Reinstall the
official pkg or a master build to get B back.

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
