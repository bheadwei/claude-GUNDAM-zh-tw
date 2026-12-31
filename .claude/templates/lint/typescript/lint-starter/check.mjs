/* eslint-disable -- 檢查工具本身，不受專案 lint 管 */
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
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

const readRegistry = () => (existsSync(registryPath) ? JSON.parse(readFileSync(registryPath, 'utf8')) : undefined);

function runEslint(mode) {
  const eslint = join(dirname(createRequire(import.meta.url).resolve('eslint/package.json')), 'bin/eslint.js');
  const scratch = mkdtempSync(join(tmpdir(), 'lint-starter-'));
  try {
    let location = registryPath;
    if (mode === '--register' || !existsSync(registryPath)) {
      // why: 一定要指定登記檔，否則 ESLint 會讀專案自己的 eslint-suppressions.json
      location = join(scratch, 'comments.json');
      if (mode !== '--register') writeFileSync(location, '{}');
    }
    const extra = { '--register': ['--suppress-all'], '--prune': ['--prune-suppressions'] }[mode] ?? [];
    const result = spawnSync(
      process.execPath,
      [
        eslint,
        '--config', join(here, 'comments.config.mjs'),
        '--no-inline-config',
        '--quiet',
        '--no-error-on-unmatched-pattern',
        '--suppressions-location', location,
        ...extra,
        '.',
      ],
      { cwd: root, encoding: 'utf8', stdio: ['ignore', 'inherit', 'pipe'] },
    );
    const unused = result.status === 2 && result.stderr.includes('suppressions left');
    if (!unused && result.status !== 0 && result.status !== 1) {
      throw new Broken(result.stderr || `ESLint 結束碼 ${result.status}`);
    }
    if (mode === '--register') writeFileSync(registryPath, readFileSync(location));
    if (unused) console.error(`註解比登記的少，收回名額：${PRUNE}`);
    return result.status === 0;
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

function checkDeletedFiles() {
  const missing = Object.keys(readRegistry() ?? {}).filter((file) => !existsSync(join(root, file)));
  if (missing.length === 0) return true;
  console.error(`登記的檔已經不在：${missing.join('、')}`);
  console.error(`收回名額：${PRUNE}（檔案只是改名的話，接著跑 --register）`);
  return false;
}

function localDefaultBranch() {
  const remote = git('remote')?.split('\n')[0];
  const names = [git('config', 'init.defaultBranch'), 'main', 'master'].filter(Boolean);
  const candidates = remote
    ? [git('symbolic-ref', '--quiet', `refs/remotes/${remote}/HEAD`), ...names.map((n) => `${remote}/${n}`)]
    : names;
  return candidates.filter(Boolean).find(commitOf);
}

function forkPoint(ref, name) {
  const commit = git('merge-base', ref, 'HEAD');
  if (!commit) throw new Broken(`取不到與 ${name} 的分岔點，請抓完整歷史`);
  return { commit };
}

function findBase() {
  const wanted = process.env.LINT_BASE;
  if (wanted && /^0+$/.test(wanted)) return { skip: 'LINT_BASE 全是 0' };
  if (wanted) {
    const commit = commitOf(wanted);
    if (!commit) throw new Broken(`取不到 LINT_BASE 指定的 ${wanted}，CI 要抓完整歷史`);
    return forkPoint(commit, wanted);
  }
  if (git('rev-parse', '--show-prefix') === undefined) return { skip: '不是 git repo' };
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
  const before = totalOf(JSON.parse(git('show', path)));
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
  const results = [runEslint(mode), checkDeletedFiles(), checkAgainstBase()];
  if (mode === '--register') console.log(`已登記 ${totalOf(readRegistry())} 個註解到 ${REGISTRY}`);
  process.exitCode = results.every(Boolean) ? 0 : 1;
} catch (error) {
  console.error(error instanceof Broken ? error.message : error);
  process.exitCode = 2;
}
