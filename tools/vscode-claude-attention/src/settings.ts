import * as vscode from 'vscode';

export const SETTINGS_SECTION = 'claudeAttention';

export function getSetting<T>(key: string, defaultValue: T): T {
    return vscode.workspace.getConfiguration(SETTINGS_SECTION).get<T>(key, defaultValue);
}
