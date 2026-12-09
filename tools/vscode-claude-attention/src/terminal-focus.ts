import * as vscode from 'vscode';

// -- Terminal/notification association and focus --
// Focus the matching terminal tab when a system notification is clicked

let extensionCtx: vscode.ExtensionContext;

const terminalIdMap = new Map<vscode.Terminal, string>();
const idToTerminal = new Map<string, vscode.Terminal>();

export function initTerminalFocus(ctx: vscode.ExtensionContext) {
    extensionCtx = ctx;
}

export function getOrAssignTerminalId(t: vscode.Terminal): string {
    const existing = terminalIdMap.get(t);
    if (existing) return existing;

    // Use crypto.randomUUID when available to produce a stable per-session ID
    const id = (globalThis as any).crypto?.randomUUID?.() ?? String(Math.random());
    terminalIdMap.set(t, id);
    idToTerminal.set(id, t);
    return id;
}

export async function focusTerminalById(tid: string) {
    const term = idToTerminal.get(tid);
    if (term) {
        try { term.show(); } catch { /* ignore */ }
    } else {
        // If not found, prefer opening the terminal panel instead of creating a new terminal
        try {
            await vscode.commands.executeCommand('workbench.action.terminal.focus');
        } catch {
            await vscode.commands.executeCommand('workbench.action.terminal.toggleTerminal');
        }
    }
}

// Deep link back to this VS Code instance; handled by the URI handler below.
// Note: use vscode.env.uriScheme (vscode / vscode-insiders / code-oss).
//
// The URI is resolved through vscode.env.asExternalUri, which on desktop
// stamps it with a `windowId` query parameter for THIS window. VS Code's URL
// router routes vscode:// URIs carrying `windowId` to exactly that window;
// without it, the URI goes to whichever window happens to be focused. That
// matters both in production (several windows: the focused one would claim
// the URI, miss the tid in its terminal map, and raise the wrong window) and
// under F5 (the parent window, where the dev extension is not installed,
// would claim it and try to install the extension from the marketplace).
// Per the API contract the resolved URI is not cached; resolve it freshly
// for every notification.
export async function terminalDeepLink(tid: string): Promise<string> {
    const scheme = vscode.env.uriScheme;
    const extId = extensionCtx.extension.id;
    const uri = await vscode.env.asExternalUri(
        vscode.Uri.parse(`${scheme}://${extId}/focus?tid=${encodeURIComponent(tid)}`)
    );
    // Debugging aid: shows the windowId stamp added on desktop. A URI without
    // it is delivered to the currently focused window instead of this one.
    // toString(true) keeps the query canonical (?tid=…&windowId=…): the
    // default toString() percent-encodes '=' and '&' (encodeURIComponentFast),
    // which hides the windowId param from anything that inspects the raw URL.
    const link = uri.toString(true);
    console.info(`[terminal-notification] deep link: ${link}`);
    return link;
}

// URI handler: fallback for Linux or other runtimes without click events
export function registerFocusUriHandler(ctx: vscode.ExtensionContext): vscode.Disposable {
    return vscode.window.registerUriHandler({
        handleUri: (uri) => {
            if (uri.path === '/focus') {
                const tid = new URLSearchParams(uri.query).get('tid') || '';
                focusTerminalById(tid);
            } else if (uri.path === '/raise') {
                console.info('[terminal-notification] raise deep link received');
            }
        }
    });
}
