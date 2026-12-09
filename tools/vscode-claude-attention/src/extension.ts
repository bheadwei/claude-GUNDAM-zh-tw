import * as vscode from 'vscode';
import { getSetting } from './settings';
import { classify, readRaiseConfig, shouldRaise } from './classify';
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

    // Commands: enable/disable parsing
    ctx.subscriptions.push(
        vscode.commands.registerCommand('claudeAttention.enable', () => { enabled = true; vscode.window.showInformationMessage('Terminal notifications enabled'); }),
        vscode.commands.registerCommand('claudeAttention.disable', () => { enabled = false; vscode.window.showInformationMessage('Terminal notifications disabled'); }),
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
                    output.appendLine(`[${new Date().toISOString()}] category=${category ?? 'none'} shouldRaise=${raise} title=${JSON.stringify(title)}`);
                    // Skip when the emitting terminal is already the focused one
                    // (user is clearly watching it — no need to interrupt).
                    if (getSetting('skipWhenActive', false)) {
                        const vscodeFocused = vscode.window.state.focused;
                        const isActiveTerm = vscode.window.activeTerminal === term;
                        if (vscodeFocused && isActiveTerm) return;
                    }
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
