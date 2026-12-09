import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const root = new URL('../', import.meta.url);
const pkg = JSON.parse(readFileSync(new URL('package.json', root), 'utf8'));
const props = pkg.contributes.configuration.properties;

test('package.json: 身分已改離原版', () => {
    assert.notEqual(pkg.name, 'vscode-terminal-osc-notifier-enhanced');
    assert.notEqual(pkg.publisher, 'tangentyh');
    assert.deepEqual(pkg.extensionKind, ['ui']);
});

test('package.json: 設定鍵與指令 id 都在 claudeAttention. 之下', () => {
    for (const k of Object.keys(props)) assert.ok(k.startsWith('claudeAttention.'), k);
    for (const c of pkg.contributes.commands) assert.ok(c.command.startsWith('claudeAttention.'), c.command);
});

test('package.json: raiseWindow.events 預設三個值', () => {
    assert.deepEqual(props['claudeAttention.raiseWindow.events'].default, ['permission', 'question', 'done']);
    assert.equal(props['claudeAttention.raiseWindow.enabled'].default, true);
});

test('LICENSE 保留原作者著作權行', () => {
    assert.match(readFileSync(new URL('LICENSE', root), 'utf8'), /Copyright \(c\) 2024 Pan Wenbo/);
});
