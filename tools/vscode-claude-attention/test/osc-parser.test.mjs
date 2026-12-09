import { test } from 'node:test';
import assert from 'node:assert/strict';
import { OscParser } from '../src/osc-parser.ts';

test('OscParser: 解析 hook 的 OSC 777', () => {
    const got = [];
    new OscParser((n) => got.push(n), true).feed('\x1b]777;notify;Claude Code · shop;需要你確認\x07');
    assert.equal(got.length, 1);
    assert.equal(got[0].title, 'Claude Code · shop');
    assert.equal(got[0].body, '需要你確認');
});
