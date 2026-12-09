import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { windowTitleHints, buildRaiseInvocation, parseRaiseResult, createRaiser } from '../src/raise-windows.ts';

test('buildRaiseInvocation: 動態值只走環境變數，args 固定', () => {
    const hint = "x'; Remove-Item C:\\ -Recurse #";
    const inv = buildRaiseInvocation({ scriptPath: 'C:\\x\\raise-window.ps1', hints: [hint], codePid: 123, env: { A: '1' } });
    assert.equal(inv.command, 'C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe');
    assert.deepEqual(inv.args, ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', 'C:\\x\\raise-window.ps1']);
    assert.equal(inv.env.CLAUDE_ATTN_HINTS, hint);
    assert.equal(inv.env.CLAUDE_ATTN_CODE_PID, '123');
    assert.equal(inv.env.A, '1');
    assert.equal(inv.windowsHide, true);
    assert.equal(inv.timeout, 10000);
});

test('buildRaiseInvocation: command 用 SystemRoot 的完整路徑', () => {
    const inv = buildRaiseInvocation({ scriptPath: 's', hints: [], codePid: 1, env: { SystemRoot: 'D:\\Win' } });
    assert.equal(inv.command, 'D:\\Win\\System32\\WindowsPowerShell\\v1.0\\powershell.exe');
});

test('buildRaiseInvocation: 多個 hint 以換行相接，不改動傳入的 env', () => {
    const env = { A: '1' };
    const inv = buildRaiseInvocation({ scriptPath: 's', hints: ['a', 'b'], codePid: 1, env });
    assert.equal(inv.env.CLAUDE_ATTN_HINTS, 'a\nb');
    assert.deepEqual(env, { A: '1' });
});

test('windowTitleHints: 去掉尾端的 [...] 後綴', () => {
    assert.deepEqual(windowTitleHints('claude-GUNDAM-zh-tw [SSH: remote-KM]'), ['claude-GUNDAM-zh-tw [SSH: remote-KM]', 'claude-GUNDAM-zh-tw']);
    assert.deepEqual(windowTitleHints('test'), ['test']);
    assert.deepEqual(windowTitleHints(''), []);
    assert.deepEqual(windowTitleHints(undefined), []);
});

test('parseRaiseResult: 取最後一個非空行', () => {
    assert.deepEqual(parseRaiseResult('Add-Type...\n{"ok":true,"method":"plain","matches":1}\n'), { ok: true, method: 'plain', matches: 1 });
    assert.deepEqual(parseRaiseResult('{"ok":false,"method":"none","matches":2}\r\n\r\n'), { ok: false, method: 'none', matches: 2 });
});

test('parseRaiseResult: 解析失敗給 error', () => {
    assert.deepEqual(parseRaiseResult('garbage'), { ok: false, method: 'error' });
    assert.deepEqual(parseRaiseResult(''), { ok: false, method: 'error' });
    assert.deepEqual(parseRaiseResult('null'), { ok: false, method: 'error' });
});

test('raise-window.ps1: 含必要 API 與環境變數，不含禁用寫法，全檔 ASCII', () => {
    const ps = readFileSync(new URL('../media/raise-window.ps1', import.meta.url), 'latin1');
    for (const s of ['SetForegroundWindow', 'GetForegroundWindow', 'ShowWindow', 'IsIconic', 'keybd_event', 'EnumWindows', 'GetWindowThreadProcessId', 'CLAUDE_ATTN_HINTS', 'CLAUDE_ATTN_CODE_PID']) {
        assert.ok(ps.includes(s), `缺 ${s}`);
    }
    for (const s of ['-like', 'Get-Process', 'Invoke-Expression']) {
        assert.ok(!ps.includes(s), `不應含 ${s}`);
    }
    assert.ok(/^[\x00-\x7f]*$/.test(ps), '含非 ASCII 字元');
});

test('src/**/*.ts 不含 terminalNotification', () => {
    for (const f of readdirSync(new URL('../src/', import.meta.url))) {
        if (!f.endsWith('.ts')) continue;
        assert.ok(!readFileSync(new URL(`../src/${f}`, import.meta.url), 'utf8').includes('terminalNotification'), f);
    }
});

function harness(platform, reply) {
    const calls = { exec: [], open: 0, logs: [] };
    const raiser = createRaiser({
        platform,
        execFile: (cmd, args, opts, cb) => { calls.exec.push({ cmd, args, opts }); reply(cb); },
        openExternal: async () => { calls.open++; },
        log: (l) => calls.logs.push(l),
        scriptPath: 'C:\\s.ps1',
        codePid: 7,
        env: {},
    });
    return { calls, raiser };
}

test('createRaiser: 非 win32 不呼叫 execFile，只記一次不支援', async () => {
    const { calls, raiser } = harness('linux', () => assert.fail('不該呼叫'));
    await raiser(['x']);
    await raiser(['x']);
    assert.equal(calls.exec.length, 0);
    assert.equal(calls.logs.filter((l) => l.includes('此平台不支援拉視窗')).length, 1);
    assert.equal(calls.logs.length, 1);
});

test('createRaiser: ENOENT 寫 log 不丟例外，改走 fallback', async () => {
    const { calls, raiser } = harness('win32', (cb) => cb(Object.assign(new Error('spawn powershell.exe ENOENT'), { code: 'ENOENT' }), ''));
    await raiser(['x']);
    assert.equal(calls.open, 1);
    assert.equal(calls.logs.filter((l) => l.includes('ENOENT')).length, 1);
});

test('createRaiser: 逾時或非 0 結束也只寫 log', async () => {
    const { calls, raiser } = harness('win32', (cb) => cb(Object.assign(new Error('Command failed'), { code: 1 }), ''));
    await raiser(['x']);
    assert.equal(calls.open, 1);
    assert.ok(calls.logs.length >= 1);
});

test('createRaiser: none 呼叫 openExternal 一次並寫原因', async () => {
    const { calls, raiser } = harness('win32', (cb) => cb(null, '{"ok":false,"method":"none","matches":2}\n'));
    await raiser(['x']);
    assert.equal(calls.open, 1);
    assert.equal(calls.logs.filter((l) => l.includes('對不到唯一視窗')).length, 1);
});

test('createRaiser: alt 成功不走 openExternal，execFile 收到換行相接的 hints', async () => {
    const { calls, raiser } = harness('win32', (cb) => cb(null, '{"ok":true,"method":"alt","matches":1}\n'));
    await raiser(['a', 'b']);
    assert.equal(calls.open, 0);
    assert.equal(calls.exec.length, 1);
    assert.ok(calls.exec[0].cmd.endsWith('powershell.exe'));
    assert.equal(calls.exec[0].opts.env.CLAUDE_ATTN_HINTS, 'a\nb');
    assert.equal(calls.exec[0].opts.env.CLAUDE_ATTN_CODE_PID, '7');
});

test('createRaiser: hints 為空直接走 openExternal，不跑 PowerShell', async () => {
    const { calls, raiser } = harness('win32', () => assert.fail('不該呼叫'));
    await raiser([]);
    assert.equal(calls.exec.length, 0);
    assert.equal(calls.open, 1);
});

test('createRaiser: openExternal 失敗只寫 log', async () => {
    const calls = { logs: [] };
    const raiser = createRaiser({
        platform: 'win32',
        execFile: (c, a, o, cb) => cb(null, '{"ok":false,"method":"none","matches":0}'),
        openExternal: async () => { throw new Error('boom'); },
        log: (l) => calls.logs.push(l),
        scriptPath: 's', codePid: 1, env: {},
    });
    await raiser(['x']);
    assert.ok(calls.logs.some((l) => l.includes('boom')));
});

test('createRaiser: execFile 同步拋錯不丟例外且走 fallback', async () => {
    const { calls, raiser } = harness('win32', () => { throw new Error('sync-boom'); });
    await raiser(['x']);
    assert.equal(calls.open, 1);
    assert.ok(calls.logs.some((l) => l.includes('sync-boom')));
});

test('createRaiser: method=error 時 log 含 error 並走 fallback', async () => {
    const { calls, raiser } = harness('win32', (cb) => cb(null, '{"ok":false,"method":"error","matches":0,"error":"X"}\n'));
    await raiser(['x']);
    assert.equal(calls.open, 1);
    assert.ok(calls.logs.some((l) => l.includes('X')));
});

test('createRaiser: 解析失敗也走 fallback', async () => {
    const { calls, raiser } = harness('win32', (cb) => cb(null, 'garbage'));
    await raiser(['x']);
    assert.equal(calls.open, 1);
});

test('parseRaiseResult: 保留 error 欄位', () => {
    assert.deepEqual(parseRaiseResult('{"ok":false,"method":"error","matches":0,"error":"X"}'), { ok: false, method: 'error', matches: 0, error: 'X' });
});

test('createRaiser: 執行中再呼叫略過，結束後可再跑', async () => {
    let pending;
    const { calls, raiser } = harness('win32', (cb) => { pending = cb; });
    const first = raiser(['x']);
    await raiser(['x']);
    assert.equal(calls.exec.length, 1);
    assert.ok(calls.logs.some((l) => l.includes('上一次還在執行')));
    pending(null, '{"ok":true,"method":"plain","matches":1}');
    await first;
    const second = raiser(['x']);
    assert.equal(calls.exec.length, 2);
    pending(null, '{"ok":true,"method":"plain","matches":1}');
    await second;
});

test('raise-window.ps1: catch 輸出 error 欄位並濾掉非 ASCII', () => {
    const ps = readFileSync(new URL('../media/raise-window.ps1', import.meta.url), 'latin1');
    assert.ok(ps.includes('GetType().Name'));
    assert.ok(ps.includes('[^\\x20-\\x7E]'));
});
