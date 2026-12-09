import * as vscode from 'vscode';
import { execFile } from 'child_process';
import * as path from 'path';
import { getSetting } from './settings';
import { classify, readRaiseConfig, shouldRaise } from './classify';
import { createRaiser, windowTitleHints } from './raise-windows';
import { OscParser } from './osc-parser';
import { getOrAssignTerminalId, initTerminalFocus, registerFocusUriHandler } from './terminal-focus';
import { initNotifications, sendOsNotification, sendVsCodeNotification } from './notifier';

// -- Entry point --
let enabled = true;

export function activate(ctx: vscode.ExtensionContext) {
    initTerminalFocus(ctx);
    initNotifications();
    const output = vscode.window.createOutputChannel('Claude Attention');
    ctx.subscriptions.push(output);

    const raiser = createRaiser({
        platform: process.platform,
        execFile: execFile as unknown as Parameters<typeof createRaiser>[0]['execFile'],
        openExternal: async () => vscode.env.openExternal(
            await vscode.env.asExternalUri(vscode.Uri.parse(`${vscode.env.uriScheme}://${ctx.extension.id}/raise`))
        ),
        log: (line) => output.appendLine(`[${new Date().toISOString()}] ${line}`),
        scriptPath: path.join(ctx.extensionPath, 'media', 'raise-window.ps1'),
        codePid: process.ppid,
        env: process.env,
    });
    const raiseWindow = () => { void raiser(windowTitleHints(vscode.workspace.name)); };

    // Commands: enable/disable parsing
    ctx.subscriptions.push(
        vscode.commands.registerCommand('claudeAttention.enable', () => { enabled = true; vscode.window.showInformationMessage('Terminal notifications enabled'); }),
        vscode.commands.registerCommand('claudeAttention.disable', () => { enabled = false; vscode.window.showInformationMessage('Terminal notifications disabled'); }),
        vscode.commands.registerCommand('claudeAttention.testRaise', () => {
            vscode.window.showInformationMessage('3 秒後測試拉視窗，請先切到別的視窗');
            setTimeout(() => {
                if (!readRaiseConfig({ enabled: getSetting<unknown>('raiseWindow.enabled', undefined) }).enabled) {
                    output.appendLine(`[${new Date().toISOString()}] 測試拉視窗：raiseWindow.enabled 為 false，略過`);
                    return;
                }
                output.appendLine(`[${new Date().toISOString()}] 測試拉視窗`);
                raiseWindow();
            }, 3000);
        }),
    );

    ctx.subscriptions.push(registerFocusUriHandler(ctx));

    // Observe raw command execution output (VS Code Shell Integration API 1.93+)
    ctx.subscriptions.push(
        vscode.window.onDidStartTerminalShellExecution(async (event: vscode.TerminalShellExecutionStartEvent) => {
            if (!enabled) return;

            const term = event.terminal;
            const execution = event.execution;
            const tid = getOrAssignTerminalId(term);

            const parser = new OscParser(
                (n) => {
                    const title = n.kind === 'osc777' ? (n.title || 'Terminal') : 'Terminal';
                    const body = n.body;
                    const category = classify({ title, body });
                    const raiseCfg = readRaiseConfig({
                        enabled: getSetting<unknown>('raiseWindow.enabled', undefined),
                        events: getSetting<unknown>('raiseWindow.events', undefined),
                    });
                    const raise = shouldRaise(category, raiseCfg, { windowFocused: vscode.window.state.focused });
                    // Skip when the emitting terminal is already the focused one
                    // (user is clearly watching it — no need to interrupt).
                    if (getSetting('skipWhenActive', false)) {
                        const vscodeFocused = vscode.window.state.focused;
                        const isActiveTerm = vscode.window.activeTerminal === term;
                        if (vscodeFocused && isActiveTerm) {
                            output.appendLine(`[${new Date().toISOString()}] category=${category ?? 'none'} skipped (skipWhenActive) title=${JSON.stringify(title)}`);
                            return;
                        }
                    }
                    output.appendLine(`[${new Date().toISOString()}] category=${category ?? 'none'} shouldRaise=${raise} title=${JSON.stringify(title)}`);
                    if (raise) raiseWindow();
                    sendOsNotification(tid, title, body);
                    sendVsCodeNotification(tid, title, body);
                },
                getSetting('ignoreProgressOsc9_4', true)
            );

            const stream = execution.read();
            try {
                for await (const data of stream) {
                    parser.feed(String(data));
                }
            } catch (e) {
                console.warn('Terminal data stream ended with error:', e);
            }
        })
    );

}

export function deactivate() {
    // noop
}
