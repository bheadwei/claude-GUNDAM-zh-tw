import { test } from 'node:test';
import assert from 'node:assert/strict';
import { classify, readRaiseConfig, shouldRaise } from '../src/classify.ts';

const ALL = ['permission', 'question', 'done'];

test('classify: 三句本文各自對應類別', () => {
    assert.equal(classify({ title: 'Claude Code · shop', body: '需要你確認' }), 'permission');
    assert.equal(classify({ title: 'Claude Code · shop', body: '有問題要你回答' }), 'question');
    assert.equal(classify({ title: 'Claude Code · shop', body: '做完了' }), 'done');
});

test('classify: 標題只有 Claude Code 也算', () => {
    assert.equal(classify({ title: 'Claude Code', body: '做完了' }), 'done');
});

test('classify: 標題不符回 null', () => {
    assert.equal(classify({ title: 'Other App', body: '需要你確認' }), null);
    assert.equal(classify({ title: 'Claude Codex · x', body: '需要你確認' }), null);
});

test('classify: 本文必須整串相等', () => {
    assert.equal(classify({ title: 'Claude Code · shop', body: '需要你確認 ' }), null);
    assert.equal(classify({ title: 'Claude Code · shop', body: '需要你確認吧' }), null);
});

test('readRaiseConfig: 空物件給預設', () => {
    assert.deepEqual(readRaiseConfig({}), { enabled: true, events: ALL });
});

test('readRaiseConfig: enabled 不是 boolean 當 true', () => {
    assert.equal(readRaiseConfig({ enabled: 'no' }).enabled, true);
    assert.equal(readRaiseConfig({ enabled: false }).enabled, false);
});

test('readRaiseConfig: events 驗證', () => {
    assert.deepEqual(readRaiseConfig({ events: ['question', 'bogus'] }).events, ['question']);
    assert.deepEqual(readRaiseConfig({ events: 'question' }).events, ALL);
    assert.deepEqual(readRaiseConfig({ events: [] }).events, []);
});

test('shouldRaise: 類別不在 events 內為 false', () => {
    assert.equal(shouldRaise('permission', { enabled: true, events: ['question', 'done'] }, { windowFocused: false }), false);
});

test('shouldRaise: 條件全滿足為 true', () => {
    for (const c of ALL) {
        assert.equal(shouldRaise(c, { enabled: true, events: ALL }, { windowFocused: false }), true);
    }
});

test('shouldRaise: enabled false、category null、視窗有焦點都為 false', () => {
    for (const c of ALL) {
        assert.equal(shouldRaise(c, { enabled: false, events: ALL }, { windowFocused: false }), false);
    }
    assert.equal(shouldRaise(null, { enabled: true, events: ALL }, { windowFocused: false }), false);
    assert.equal(shouldRaise('done', { enabled: true, events: ALL }, { windowFocused: true }), false);
});
