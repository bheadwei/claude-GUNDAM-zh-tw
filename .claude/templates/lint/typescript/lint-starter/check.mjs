/* eslint-disable -- 檢查工具本身，不受專案 lint 管 */
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const REGISTRY = 'lint-starter/comments.json';
const PRUNE = 'node lint-starter/check.mjs --prune';
const here = dirname(fileURLToPath(import.meta.url));
const root = dirname(here);
const registryPath = join(root, REGISTRY);

class Broken extends Error {}

function git(...args) {
  const result = spawnSync('git', ['-C', root, ...args], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  return result.status === 0 ? result.stdout.trim() : undefined;
}

const commitOf = (ref) => git('rev-parse', '--verify', '--quiet', `${ref}^{commit}`);

const totalOf = (registry) =>
  Object.values(registry)
    .flatMap((rules) => Object.values(rules))
    .reduce((sum, { count }) => sum + count, 0);

const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);

function parseRegistry(text, where) {
  const registry = JSON.parse(text);
  const valid =
    isObject(registry) &&
    Object.values(registry).every(
      (rules) =>
        isObject(rules) && Object.values(rules).every((entry) => Number.isInteger(entry?.count) && entry.count >= 0),
    );
  if (!valid) throw new Broken(`${where}的 ${REGISTRY} 格式不對：數量要是 0 以上的整數`);
  return registry;
}

const readRegistry = () =>
  existsSync(registryPath) ? parseRegistry(readFileSync(registryPath, 'utf8'), '目前') : undefined;

const relativePath = (file) => relative(root, file).split(sep).join('/');

function lint(location, extra) {
  const eslint = join(dirname(createRequire(import.meta.url).resolve('eslint/package.json')), 'bin/eslint.js');
  const result = spawnSync(
    process.execPath,
    [
      eslint,
      '--config', join(here, 'comments.config.mjs'),
      '--no-inline-config',
      '--no-error-on-unmatched-pattern',
      '--format', 'json',
      '--suppressions-location', location,
      ...extra,
      '.',
    ],
    { cwd: root, encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 },
  );
  const unused = result.status === 2 && result.stderr.includes('suppressions left');
  const crashed = !result.stdout?.trimStart().startsWith('[');
  if (crashed || (!unused && result.status !== 0 && result.status !== 1)) {
    throw new Broken(result.stderr || result.error?.message || `ESLint 結束碼 ${result.status}`);
  }
  return { files: JSON.parse(result.stdout), unused, clean: result.status === 0 };
}

function checkComments(mode) {
  const current = mode === '--register' ? undefined : readRegistry();
  const scratch = mkdtempSync(join(tmpdir(), 'lint-starter-'));
  try {
    // why: ESLint 只改暫存副本，確定沒有語法錯誤才寫回，名額才不會被收掉
    // why: 一定要指定登記檔，否則 ESLint 會讀專案自己的 eslint-suppressions.json
    const location = join(scratch, 'comments.json');
    if (mode !== '--register') writeFileSync(location, JSON.stringify(current ?? {}));
    const extra = { '--register': ['--suppress-all'], '--prune': ['--prune-suppressions'] }[mode] ?? [];
    const { files, unused, clean } = lint(location, extra);

    const broken = files.flatMap(({ filePath, messages }) =>
      messages.filter((m) => m.fatal).map((m) => `${relativePath(filePath)}:${m.line}:${m.column}  ${m.message}`),
    );
    if (broken.length > 0) throw new Broken(`解析不了，登記檔沒有更動：\n${broken.join('\n')}`);
    for (const { filePath, messages } of files) {
      for (const m of messages.filter((message) => message.severity === 2)) {
        console.log(`${relativePath(filePath)}:${m.line}:${m.column}  ${m.message}`);
      }
    }

    const linted = new Set(files.map(({ filePath }) => relativePath(filePath)));
    if (mode === '--register' || (mode === '--prune' && current)) {
      const registry = JSON.parse(readFileSync(location, 'utf8'));
      const kept = Object.entries(registry).filter(([file]) => linted.has(file));
      writeFileSync(registryPath, JSON.stringify(Object.fromEntries(kept), null, 2));
    }
    if (unused) console.error(`註解比登記的少，收回名額：${PRUNE}`);
    return { clean, linted };
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

function checkGoneFiles(linted) {
  const gone = Object.keys(readRegistry() ?? {}).filter((file) => !linted.has(file));
  if (gone.length === 0) return true;
  console.error(`登記的檔已經刪掉或不再檢查：${gone.join('、')}`);
  console.error(`收回名額：${PRUNE}（檔案只是改名的話，接著跑 --register）`);
  return false;
}

function localDefaultBranch() {
  const remotes = git('remote')?.split('\n').filter(Boolean) ?? [];
  const remote = remotes.includes('origin') ? 'origin' : remotes[0];
  const names = [git('config', 'init.defaultBranch'), 'main', 'master'].filter(Boolean);
  const remoteRefs = remote
    ? [git('symbolic-ref', '--quiet', `refs/remotes/${remote}/HEAD`), ...names.map((n) => `refs/remotes/${remote}/${n}`)]
    : [];
  return [...remoteRefs, ...names.map((n) => `refs/heads/${n}`)].filter(Boolean).find(commitOf);
}

function forkPoint(ref, name) {
  const commit = git('merge-base', ref, 'HEAD');
  if (!commit) throw new Broken(`取不到與 ${name} 的分岔點，請抓完整歷史`);
  return { commit };
}

function hasGitFolder(dir) {
  return existsSync(join(dir, '.git')) || (dirname(dir) !== dir && hasGitFolder(dirname(dir)));
}

function findBase() {
  const wanted = process.env.LINT_BASE;
  if (wanted && /^0+$/.test(wanted)) return { skip: 'LINT_BASE 全是 0' };
  if (wanted) {
    const commit = commitOf(wanted);
    if (!commit) throw new Broken(`取不到 LINT_BASE 指定的 ${wanted}，CI 要抓完整歷史`);
    return forkPoint(commit, wanted);
  }
  if (git('rev-parse', '--show-prefix') === undefined) {
    if (hasGitFolder(root)) throw new Broken('這裡是 git repo，但 git 跑不起來');
    return { skip: '不是 git repo' };
  }
  if (!commitOf('HEAD')) return { skip: '還沒有任何 commit' };
  const branch = localDefaultBranch();
  if (!branch) throw new Broken('找不到預設分支，請用 LINT_BASE 指定基底');
  return forkPoint(branch, branch);
}

function checkAgainstBase() {
  const base = findBase();
  if (base.skip) {
    console.log(`略過偷登記比對：${base.skip}`);
    return true;
  }
  const current = readRegistry();
  const path = `${base.commit}:${git('rev-parse', '--show-prefix')}${REGISTRY}`;
  if (git('cat-file', '-e', path) === undefined) {
    if (current) console.log(`基底沒有登記檔，視為第一次安裝，登記了 ${totalOf(current)} 個註解`);
    return true;
  }
  if (!current) {
    console.error(`登記檔被刪掉：${REGISTRY}`);
    return false;
  }
  const before = totalOf(parseRegistry(git('show', path), '基底'));
  const after = totalOf(current);
  if (after <= before) return true;
  console.error(`登記的註解從 ${before} 增加到 ${after}，登記檔只能減少`);
  return false;
}

try {
  const [mode, ...rest] = process.argv.slice(2);
  if (rest.length > 0 || ![undefined, '--register', '--prune'].includes(mode)) {
    throw new Broken('用法：node lint-starter/check.mjs [--register | --prune]');
  }
  const { clean, linted } = checkComments(mode);
  const results = [clean, checkGoneFiles(linted), checkAgainstBase()];
  if (mode === '--register') console.log(`已登記 ${totalOf(readRegistry())} 個註解到 ${REGISTRY}`);
  process.exitCode = results.every(Boolean) ? 0 : 1;
} catch (error) {
  console.error(error instanceof Broken ? error.message : error);
  process.exitCode = 2;
}
