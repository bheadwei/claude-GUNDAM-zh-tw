import { execFile } from 'child_process';
import type { Notifier } from './notifier';

// -- Hang protection --
// A misbehaving notification backend may block forever inside a spawned child
// process (that is exactly what the vendored terminal-notifier 1.7.x does on
// recent macOS when handed `-sender`). Each hung call leaks one process and
// never delivers anything. Wrap every notify() in a watchdog that kills stuck
// children, whatever the cause, so a future regression cannot go silent.
const NOTIFY_WATCHDOG_MS = 10_000; // healthy backends exit well within 1s

export function notifyWithHangWatchdog(
    notifier: Notifier,
    binPath: string | undefined,
    opts: Record<string, unknown>,
    timeoutSec = 0
): void {
    if (process.platform !== 'darwin' || !binPath) {
        notifier.notify(opts);
        return;
    }

    // A user-configured notification timeout legitimately keeps the helper
    // alive longer than a healthy no-timeout delivery; stretch the deadline
    // accordingly instead of killing the (still working) process.
    const watchdogMs = Math.max(NOTIFY_WATCHDOG_MS, timeoutSec * 1000 + 5_000);

    let settled = false;
    const timer = setTimeout(() => {
        if (settled) return;
        settled = true;
        console.warn(
            `[terminal-notification] ${binPath} did not exit within ${watchdogMs}ms; ` +
            'killing hung notification process(es).'
        );
        killHungNotifierProcesses(binPath);
    }, watchdogMs);
    timer.unref?.(); // never keep the extension host alive for this

    try {
        // The callback fires exactly once when the child exits (success or
        // error); on a hang it simply never fires and the watchdog takes over.
        notifier.notify(opts, () => {
            settled = true;
            clearTimeout(timer);
        });
    } catch (err) {
        settled = true;
        clearTimeout(timer);
        throw err;
    }
}

// Kill terminal-notifier child processes spawned by this extension host whose
// parent is us and whose executable matches the binary we configured.
function killHungNotifierProcesses(binPath: string): void {
    execFile('/bin/ps', ['-axo', 'pid=,ppid=,command='], { encoding: 'utf8' }, (err, stdout) => {
        if (err || !stdout) return;
        for (const line of stdout.split('\n')) {
            const m = /^\s*(\d+)\s+(\d+)\s+(.+)$/.exec(line);
            if (!m) continue;
            const pid = Number(m[1]);
            const ppid = Number(m[2]);
            const command = m[3];
            if (ppid !== process.pid) continue; // only our own children
            if (command !== binPath && !command.startsWith(binPath + ' ')) continue;
            try {
                process.kill(pid, 'SIGKILL');
                console.warn(`[terminal-notification] killed hung notification process pid=${pid}`);
            } catch {
                /* process already gone */
            }
        }
    });
}
