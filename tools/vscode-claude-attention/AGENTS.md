# AGENTS.md — vscode-terminal-osc-notifier-enhanced

Single VS Code extension ("Terminal Notification Enhanced"): parses Ghostty-style OSC
notifications (`OSC 9;<body>` / `OSC 777;notify;<title>;<body>`, incl. tmux
passthrough) from integrated terminals and turns them into OS / VS Code
notifications; clicking focuses the originating terminal tab.

## Orientation

Read in this order when picking up the code:

1. `README.md` — user-facing behavior, settings, and platform caveats
   (especially the macOS `terminal-notifier` backend story).
2. `src/` — logic split by responsibility, in data-flow order:
   `extension.ts` (entry point: wiring, commands, shell-execution observer) →
   `osc-parser.ts` (`OscParser`: stream buffering + tmux passthrough
   unwrapping) → `terminal-focus.ts` (terminal-id maps, `vscode://` deep link,
   URI handler, click-to-focus) → `notifier.ts` (per-platform backend
   selection, macOS vendored-vs-modern terminal-notifier, notification
   senders) → `watchdog.ts` (hang watchdog) → `settings.ts` (setting
   helper).
3. `package.json` — manifest: all settings under `terminalNotification.*`,
   commands, npm scripts (`main` → `dist/extension.js`).
4. `scripts/copy-notifier-assets.js` — copies node-notifier binaries into
   top-level `vendor/`.

Packaging is the non-obvious part: esbuild bundles everything except `vscode`
into one CJS file, so CI publishes with `vsce publish --no-dependencies`;
`vendor/` is gitignored yet shipped in the `.vsix` (`.vscodeignore` excludes
`src/`, `scripts/`, `node_modules/`). Anything loaded at runtime must survive
that split.

## Dev loop

```bash
npm run typecheck   # must pass — no tests, no linter otherwise
npm run watch       # then F5 for the Extension Development Host
```

Manual testing only: emit sequences in an integrated terminal, e.g.
`printf '\e]9;hello\a'`, and check banners/click-focus.

## Critical macOS constraints (do not regress)

- **Never pass `-sender`** to the vendored legacy terminal-notifier: it
  deadlocks forever inside a TCC permission request on macOS 13+.
- Every `notify()` call goes through the 10s hang watchdog that kills stuck
  child processes.

## Release

Bump version in `package.json` (+ `CHANGELOG.md` entry), push main, then push
an annotated `v<version>` tag — CI publishes the extension. Requires
`package-lock.json` in sync.

## Conventions

- Console messages use the `[terminal-notification]` prefix.
- Document new settings both in their manifest description and `README.md`.
- Do not bump version or modify CHANGELOG unless asked.
