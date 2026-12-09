import * as vscode from 'vscode';
import * as path from 'path';
import * as fs from 'fs';
import { execFileSync } from 'child_process';

// -- node-notifier: choose a backend appropriate for each platform --
// eslint-disable-next-line @typescript-eslint/no-var-requires
const BaseNotifier = require('node-notifier');
// These sub-reporters are exposed as part of the public API
// eslint-disable-next-line @typescript-eslint/no-var-requires
const NotificationCenter = require('node-notifier/notifiers/notificationcenter');
// eslint-disable-next-line @typescript-eslint/no-var-requires
const WindowsToaster = require('node-notifier/notifiers/toaster');
// eslint-disable-next-line @typescript-eslint/no-var-requires
const NotifySend = require('node-notifier/notifiers/notifysend');

import { getSetting } from './settings';
import { focusTerminalById, terminalDeepLink } from './terminal-focus';
import { notifyWithHangWatchdog } from './watchdog';

export type Notifier = {
    notify: (opts: Record<string, any>, cb?: (...args: any[]) => void) => void;
    on?: (event: string, handler: (...args: any[]) => void) => void;
};

let notifier: Notifier;               // Platform-specific notifier instance
let iconPathForOS: string | undefined; // VS Code icon path (absolute)

// macOS capability flags, resolved by createPlatformNotifier():
//   usingModernTerminalNotifier: a UN-framework based terminal-notifier >= 2.x
//     (only when explicitly configured via terminalNotification.notifierPath)
//     will be used instead of node-notifier's vendored legacy copy.
//   notifierBinaryPath: absolute path of the terminal-notifier binary we spawn
//     on macOS, used by the hang watchdog to identify stuck child processes.
let usingModernTerminalNotifier = false;
let notifierBinaryPath: string | undefined;

// Resolve the built-in VS Code icon path across platforms
// Windows: prefer common sizes (256 or 128)
// macOS: use the .icns asset so Notification Center shows the app icon
// Linux: use the PNG asset
function resolveVSCodeIconPath(): string | undefined {
    try {
        const root = vscode.env.appRoot; // .../resources/app
        if (process.platform === 'darwin') {
            const p = path.join(root, 'resources', 'darwin', 'code.icns');
            return fs.existsSync(p) ? p : undefined;
        }
        if (process.platform === 'win32') {
            const candidates = ['code_256x256x32.png', 'code_128x128x32.png', 'code_64x64x32.png'];
            for (const f of candidates) {
                const p = path.join(root, 'resources', 'win32', f);
                if (fs.existsSync(p)) return p;
            }
            return undefined;
        }
        // linux
        const p = path.join(root, 'resources', 'linux', 'code.png');
        return fs.existsSync(p) ? p : undefined;
    } catch {
        return undefined;
    }
}

// -- macOS notification backend selection --
// Default (and always-safe) backend: node-notifier's vendored unsigned
// terminal-notifier 1.7.x (2014-era, NSUserNotification API). On recent macOS
// versions that binary deadlocks forever inside a TCC permission request when
// invoked with `-sender`, so no notification would ever be shown and the child
// process leaks. This extension therefore never passes `-sender`, which makes
// the vendored binary usable everywhere (including click-to-focus via
// node-notifier's JSON channel).
//
// A modern UN-framework based terminal-notifier >= 2.x (e.g. Homebrew's,
// which ignores `-sender` and performs native click-to-activation via
// `-activate`) is used ONLY when the user opts in via
// `terminalNotification.notifierPath` — no automatic probing of well-known
// install locations.

// Vendored legacy binary, as resolved by the esbuild bundle:
// __dirname points at dist/, and scripts/copy-notifier-assets.js places the
// vendor tree next to it at the extension root.
function vendoredTerminalNotifierPath(): string {
    return path.join(
        __dirname, '..', 'vendor', 'mac.noindex',
        'terminal-notifier.app', 'Contents', 'MacOS', 'terminal-notifier'
    );
}

// Returns the major version of a terminal-notifier binary, or undefined if the
// binary cannot be executed or its version cannot be parsed.
function probeTerminalNotifierMajorVersion(binPath: string): number | undefined {
    try {
        const out = execFileSync(binPath, ['-version'], { encoding: 'utf8', timeout: 5000 });
        const m = /(\d+)\./.exec(out);
        return m ? Number(m[1]) : undefined;
    } catch {
        return undefined;
    }
}

// Use an external terminal-notifier only if the user explicitly configured one
// via terminalNotification.notifierPath, AND it actually exists and reports
// version >= 2.x (capability detection, not blind trust). Otherwise fall back
// to node-notifier's vendored legacy copy.
function resolveModernTerminalNotifier(): string | undefined {
    const configured = getSetting<string>('notifierPath', '').trim();
    if (!configured) return undefined;

    try {
        if (!fs.existsSync(configured)) {
            console.warn(
                `[terminal-notification] terminalNotification.notifierPath points to a missing file: ${configured}. ` +
                'Falling back to the vendored notifier.'
            );
            return undefined;
        }
    } catch {
        return undefined;
    }

    const major = probeTerminalNotifierMajorVersion(configured);
    if (major === undefined || major < 2) {
        console.warn(
            `[terminal-notification] terminalNotification.notifierPath does not look like a terminal-notifier >= 2.x binary: ${configured}. ` +
            'Falling back to the vendored notifier.'
        );
        return undefined;
    }
    return configured;
}

// Create a more controllable notifier per platform
function createPlatformNotifier(): Notifier {
    try {
        if (process.platform === 'darwin') {
            // Modern external terminal-notifier only when explicitly configured.
            const modern = resolveModernTerminalNotifier();
            if (modern) {
                usingModernTerminalNotifier = true;
                notifierBinaryPath = modern;
                return new NotificationCenter({ withFallback: false, customPath: modern });
            }
            // Fall back to the vendored legacy copy. It still works, but must
            // NEVER receive `-sender` (deadlocks on recent macOS; see
            // sendOsNotification).
            usingModernTerminalNotifier = false;
            notifierBinaryPath = vendoredTerminalNotifierPath();
            return new NotificationCenter({ withFallback: false });
        }
        if (process.platform === 'win32') {
            // Windows: rely on the SnoreToast toaster and set appID so VS Code's name/icon are shown
            return new WindowsToaster({ withFallback: false, appID: 'Visual Studio Code' });
        }
        // Linux: rely on notify-send
        return new NotifySend({ withFallback: false });
    } catch {
        // Fallback
        return BaseNotifier;
    }
}

// Shared click handler for backends that emit node-notifier click events
// (Windows' SnoreToast pipe channel). The macOS legacy backend delivers
// clicks via the `vscode://` deep link instead, and the modern one activates
// VS Code natively, so neither fires this handler.
function installGlobalNotifierClickHandler() {
    if (!notifier?.on) return;
    // Avoid duplicate registration
    const anyNotifier = notifier as any;
    if (anyNotifier.__terminalNotificationClickHooked) return;
    anyNotifier.__terminalNotificationClickHooked = true;

    notifier.on!('click', (_obj: any, options: any) => {
        const tid = options?.tid as string | undefined;
        if (tid) focusTerminalById(tid);
    });
}

// One-time initialization: resolve the icon, pick the platform backend and
// hook its click events. Must be called from activate() before the first
// notification is sent.
export function initNotifications() {
    iconPathForOS = resolveVSCodeIconPath();
    notifier = createPlatformNotifier();
    installGlobalNotifierClickHandler();
}

// macOS legacy vendored notifier: click-forwarding window (seconds) used
// when terminalNotification.timeout is 0. The helper must stay alive to
// forward clicks to node-notifier's `click` event; 1h keeps notifications
// effectively persistent while bounding how long idle helpers linger.
const LEGACY_CLICK_WINDOW_FALLBACK_SEC = 3600;

// Resolve the effective `sound` value for the current platform. Sound names
// are platform dependent (macOS NSSound names vs Windows toast sound names),
// so a platform-suffixed override (`soundOsx` / `soundWindows`, mirroring
// VS Code's own `.osx`/`.windows` convention) wins over the base `sound`
// when set — e.g. for Settings Sync across different OSes. There is no
// `soundLinux`: notify-send has no sound support. The `none` sentinel means
// explicit silence; unlike an empty string it is expressible in an override
// (where "" means "not set, inherit the base setting").
function resolveSoundSetting(): string {
    const overrideKey =
        process.platform === 'darwin' ? 'soundOsx' :
        process.platform === 'win32' ? 'soundWindows' :
        undefined;
    const override = overrideKey ? getSetting<string>(overrideKey, '') : '';
    const resolved = override || getSetting<string>('sound', 'default');
    return resolved === 'none' ? '' : resolved;
}

// Async because the click-to-focus deep link must be resolved through
// vscode.env.asExternalUri (see terminalDeepLink). Never rejects: the whole
// body runs inside try/catch, so the fire-and-forget call in the OSC parser
// callback cannot produce an unhandled rejection.
export async function sendOsNotification(tid: string, title: string, message: string) {
    const preferOs = getSetting('preferOsNotifications', true);
    if (!preferOs) return;

    try {
        // Auto-dismiss timeout for OS notifications, in seconds.
        // 0 (default) = no timeout: banners stay until the user interacts
        // with them, where the platform supports it. (The macOS legacy
        // backend substitutes an internal click window for 0 — see below.)
        const timeoutSec = getSetting<number>('timeout', 0);
        // Effective value handed to the backend and the hang watchdog; only
        // the macOS legacy path overrides it (clicks need a live helper).
        let effectiveTimeoutSec = timeoutSec;
        const opts: any = {
            title: title || 'Terminal',
            message: message || '',
            tid,          // Custom field retrieved later in the click callback
        };

        // Optional sound. Valid values are platform dependent (macOS NSSound
        // names vs Windows toast sound names), so a platform-suffixed setting
        // can override the base `sound` value — see resolveSoundSetting().
        // Passed through to node-notifier; platform support varies:
        //   macOS: terminal-notifier natively understands `-sound default` as
        //          the system default sound (both the vendored legacy binary
        //          and modern >= 2.x builds document it), so the literal
        //          string is forwarded untouched. It must NOT be converted to
        //          `sound: true`: node-notifier's mapToMac rewrites that to
        //          the fixed 'Bottle' sound, never the system default.
        //   Windows Toaster: node-notifier maps `sound: true` to its
        //          'Notification.Default' sound; named sounds like "IM",
        //          "Mail", "Reminder", "SMS" pass through.
        //   Linux notify-send: no sound support (and no soundLinux override).
        const sound = resolveSoundSetting();
        if (sound) {
            opts.sound = sound === 'default' && process.platform !== 'darwin'
                ? true
                : sound;
        }

        // Try to set the VS Code icon (each platform uses a different mechanism)
        if (process.platform === 'darwin') {
            // Never pass `-sender`: with the vendored legacy binary it deadlocks
            // the child process forever inside a TCC permission request on
            // recent macOS versions (no banner, leaked process), and modern
            // terminal-notifier >= 2.x ignores it anyway because the UN
            // framework forbids bundle-id spoofing.
            if (iconPathForOS) opts.contentImage = iconPathForOS; // Display as the notification content image (not the header badge)
            if (usingModernTerminalNotifier) {
                // Modern terminal-notifier >= 2.x: `-activate` natively
                // activates VS Code on click (app-level). A numeric `timeout`
                // becomes `-timeout N`, which in 2.x only limits how long the
                // CLI waits for a response — the notification itself is
                // governed by macOS System Settings. Without a timeout,
                // `wait: true` keeps the default ~5s helper lifetime.
                if (timeoutSec > 0) {
                    opts.timeout = timeoutSec;
                } else {
                    opts.wait = true;
                }
                // 2.x also honors `-open`, so the windowId-stamped deep link
                // gives this backend the same window-targeted focus as the
                // legacy one: VS Code raises the originating window (even
                // when another VS Code window is frontmost) and focuses the
                // exact terminal tab. `-activate` stays as belt-and-braces
                // app-level activation for environments where protocol
                // routing is unavailable.
                opts.open = await terminalDeepLink(tid);
                opts.activate = 'com.microsoft.VSCode';
            } else {
                // Legacy vendored binary: a numeric `-timeout N` keeps the
                // helper alive for N seconds, forwarding clicks to
                // node-notifier's in-process `click` event; afterwards it
                // force-removes the notification (banner AND Notification
                // Center history) and exits. Without a numeric timeout the
                // helper exits right after delivery (verified against the
                // vendored 1.7.2 binary), so NO click event can ever fire —
                // click-to-focus would depend solely on the `-open` deep
                // link (which does route to this exact window — including an
                // F5 dev host — via the windowId parameter embedded by
                // terminalDeepLink) at the cost of a helper-relaunch hop.
                // So always give the helper a click window:
                // the user's explicit timeout when set, otherwise a generous
                // internal fallback that keeps notifications effectively
                // persistent while bounding how long idle helpers linger.
                effectiveTimeoutSec = timeoutSec > 0
                    ? timeoutSec
                    : LEGACY_CLICK_WINDOW_FALLBACK_SEC;
                opts.timeout = effectiveTimeoutSec;
                // Click-to-focus also rides the persisted `-open` deep link
                // (same mechanism as Linux): it covers notifications older
                // than the most recent one (node-notifier only emits click
                // events for the newest notification) and clicks after the
                // helper has exited, provided the extension is installed.
                // Clicking relaunches the helper (LSUIElement, no Dock
                // bounce), which opens the vscode:// URI; our URI handler
                // then focuses the originating terminal.
                opts.open = await terminalDeepLink(tid);
            }
        } else if (process.platform === 'win32') {
            // Windows: appID is already configured; also pass an icon for consistency
            if (iconPathForOS) opts.icon = iconPathForOS;
        } else {
            // Linux: notify-send accepts icon paths but does not support wait/click events
            if (iconPathForOS) opts.icon = iconPathForOS;

            // node-notifier maps a numeric `timeout` (seconds) to
            // notify-send's `--expire-time` (ms); 0 becomes `-t 0`, which the
            // freedesktop spec defines as "never expire" (the default).
            // (The previously used `wait: true` was a fixed 5s.)
            opts.timeout = timeoutSec;

            // Linux fallback: deep link back to the current VS Code instance when clicked
            opts.open = await terminalDeepLink(tid);
        }

        notifyWithHangWatchdog(notifier, notifierBinaryPath, opts, effectiveTimeoutSec);
    } catch (err) {
        console.error('OS notification failed', err);
    }
}

export function sendVsCodeNotification(tid: string, title: string, message: string) {
    const show = getSetting('showVsCodeNotification', true);
    if (!show) return;

    const text = title ? `${title}: ${message}` : message;
    vscode.window.showInformationMessage(text, 'Focus Terminal').then(sel => {
        if (sel === 'Focus Terminal') focusTerminalById(tid);
    });
}
