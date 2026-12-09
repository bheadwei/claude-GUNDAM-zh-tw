import * as path from 'path';

export type RaiseResult = { ok: boolean; method: string; matches?: number; error?: string };
type ExecError = Error & { code?: unknown };
export type ExecFile = (
    command: string,
    args: string[],
    options: { env: Record<string, string | undefined>; windowsHide: boolean; timeout: number },
    callback: (error: ExecError | null, stdout: string) => void
) => void;

export function windowTitleHints(workspaceName: string | undefined): string[] {
    if (!workspaceName) return [];
    const folder = workspaceName.replace(/ \[[^\]]*\]$/, '');
    return folder === workspaceName || folder === '' ? [workspaceName] : [workspaceName, folder];
}

export function buildRaiseInvocation(o: {
    scriptPath: string;
    hints: string[];
    codePid: number;
    env: Record<string, string | undefined>;
}) {
    return {
        // CreateProcess resolves a bare file name against the current directory first
        command: path.win32.join(o.env.SystemRoot ?? 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe'),
        args: ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', o.scriptPath],
        env: { ...o.env, CLAUDE_ATTN_HINTS: o.hints.join('\n'), CLAUDE_ATTN_CODE_PID: String(o.codePid) },
        windowsHide: true,
        timeout: 10000,
    };
}

export function parseRaiseResult(stdout: string): RaiseResult {
    const last = stdout.split(/\r?\n/).map((l) => l.trim()).filter((l) => l !== '').pop() ?? '';
    try {
        const v = JSON.parse(last);
        if (v && typeof v === 'object' && typeof v.ok === 'boolean' && typeof v.method === 'string') return v;
    } catch { /* fall through */ }
    return { ok: false, method: 'error' };
}

export function createRaiser(deps: {
    platform: string;
    execFile: ExecFile;
    openExternal: () => Promise<unknown>;
    log: (line: string) => void;
    scriptPath: string;
    codePid: number;
    env: Record<string, string | undefined>;
}): (hints: string[]) => Promise<void> {
    let warnedPlatform = false;
    let running = false;

    const fallback = async (reason: string) => {
        deps.log(`拉視窗：${reason}，改用 deep link`);
        try {
            await deps.openExternal();
        } catch (e) {
            deps.log(`拉視窗：deep link 失敗 ${(e as Error).message}`);
        }
    };

    const run = async (hints: string[]) => {
        if (hints.length === 0) return fallback('沒有視窗標題可比對');

        const inv = buildRaiseInvocation({ scriptPath: deps.scriptPath, hints, codePid: deps.codePid, env: deps.env });
        const { error, stdout } = await new Promise<{ error: ExecError | null; stdout: string }>((resolve) => {
            try {
                deps.execFile(inv.command, inv.args, { env: inv.env, windowsHide: inv.windowsHide, timeout: inv.timeout },
                    (err, out) => resolve({ error: err, stdout: String(out ?? '') }));
            } catch (e) {
                resolve({ error: e as ExecError, stdout: '' });
            }
        });
        if (error) {
            const msg = `PowerShell 失敗 ${String(error.code ?? '')} ${error.message}`.replace(/ +/g, ' ');
            deps.log(`拉視窗：${msg}`);
            return fallback('PowerShell 失敗');
        }
        const r = parseRaiseResult(stdout);
        if (r.method === 'none') return fallback(`對不到唯一視窗（命中 ${r.matches ?? 0} 個）`);
        if (r.method === 'error') {
            deps.log(`拉視窗：腳本錯誤 ${r.error ?? '(無訊息)'}`);
            return fallback('腳本錯誤');
        }
        deps.log(`拉視窗：ok=${r.ok} method=${r.method}`);
    };

    return async (hints) => {
        if (deps.platform !== 'win32') {
            if (!warnedPlatform) {
                warnedPlatform = true;
                deps.log('拉視窗：此平台不支援拉視窗');
            }
            return;
        }
        if (running) {
            deps.log('拉視窗：上一次還在執行，略過');
            return;
        }
        running = true;
        try {
            await run(hints);
        } finally {
            running = false;
        }
    };
}
