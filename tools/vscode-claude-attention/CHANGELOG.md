# Changelog

## 0.1.6

### Added

- `terminalNotification.soundOsx` / `terminalNotification.soundWindows`
  (default empty): platform-specific overrides for `terminalNotification.sound`,
  used instead of the base value when set. Sound names are platform dependent
  (macOS NSSound names vs Windows toast sound names), so a single Settings
  Sync'd value cannot be valid on every OS — these let each platform pick a
  valid sound, following VS Code's per-platform setting convention. They accept
  the same values as the base setting plus `none` (see below); leave empty to
  inherit the base setting. There is no `soundLinux` override — Linux
  notifications cannot play sounds.
- `none` as a sound value: an explicit alias for no sound, accepted by
  `terminalNotification.sound` and both platform overrides. Unlike an empty
  string, `none` is expressible in an override, where `""` means "not set,
  inherit the base setting". Existing configurations behave unchanged.

## 0.1.5

### Fixed

- **macOS 13+: notifications never appeared** for OSC 9 / OSC 777 sequences.
  The extension passed `-sender com.microsoft.VSCode` to node-notifier's
  vendored, unsigned terminal-notifier 1.7.x (2014-era `NSUserNotification`
  API), which deadlocks the child process forever inside a TCC permission
  request on recent macOS versions — no banner was ever shown and one process
  leaked per notification.
  - The extension no longer passes `-sender` on any backend.
  - An external, UN-framework based terminal-notifier >= 2.x is used only when
    explicitly configured via the new `terminalNotification.notifierPath`
    setting (e.g. Homebrew's `/usr/local/bin/terminal-notifier` or
    `/opt/homebrew/bin/terminal-notifier`); there is no automatic probing of
    well-known install locations. By default node-notifier's vendored copy is
    used (without `-sender`). Selection is gated on real capability detection
    (binary exists and reports version >= 2), falling back to the vendored copy
    otherwise.
- **macOS notifications vanished after a fixed 5-second window.** The legacy
  backend now keeps its helper alive so banners persist (honoring
  `terminalNotification.timeout`, or an internal long window by default) and
  clicks keep focusing the originating terminal while the helper is alive.
- **Notification clicks focused the wrong window.** Clicks now route through a
  `vscode://` deep link stamped with the sending window's ID
  (`vscode.env.asExternalUri`), so VS Code focuses the originating window and
  terminal tab even when another VS Code window is frontmost. This also gives
  the modern terminal-notifier >= 2.x backend full click-to-focus instead of
  only app-level activation.
- **macOS played the wrong sound for `sound: "default"`**: the real
  system-default notification sound is now used.

### Added

- `terminalNotification.timeout` (default `0`): seconds an OS notification
  stays visible before auto-dismissal. `0` means no timeout — banners remain
  until clicked or dismissed, where the platform supports it. Windows does not
  support custom durations.
- `terminalNotification.skipWhenActive` (default `false`): skip the
  notification when VS Code is focused and the emitting terminal is the
  currently active terminal. Useful for REPL-style tools (e.g. Claude Code)
  that emit OSC 9 on every response.
- `terminalNotification.sound` (default `"default"`): sound to play with the
  OS notification. macOS: system sound names like `"Glass"`, `"Ping"`,
  `"Hero"`, `"Submarine"`, or `"default"` for the system default. Windows:
  `"IM"`, `"Mail"`, `"Reminder"`, `"SMS"`, etc. Linux: not supported. Empty
  for no sound.

### Known limitations

- With the bundled legacy backend on macOS, clicks are only forwarded while
  its helper process is alive; afterwards (or for older notifications) clicks
  fall back to the `vscode://` deep link. See README for backend details.
