/* eslint-disable -- 檢查工具本身，不受專案 lint 管 */
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

import { defineConfig, globalIgnores } from 'eslint/config';
import tseslint from 'typescript-eslint';

import noComment from './no-comment.mjs';

// why: ESLint 9 沒有 includeIgnoreFile，改問 git 哪些路徑被忽略
const ignored = spawnSync('git', ['ls-files', '-z', '--others', '--ignored', '--exclude-standard', '--directory'], {
  cwd: fileURLToPath(new URL('..', import.meta.url)),
  encoding: 'utf8',
  maxBuffer: 64 * 1024 * 1024,
});
const gitIgnored = (ignored.status === 0 ? ignored.stdout.split('\0') : [])
  .filter(Boolean)
  .map((path) => path.replace(/[*?[\]{}()!]/g, '\\$&'));

export default defineConfig(
  globalIgnores(['**/.claude/', '**/lint-starter/', '**/dist/', ...gitIgnored]),
  {
    files: ['**/*.{ts,tsx,mts,cts,js,jsx,mjs,cjs}'],
    languageOptions: { parser: tseslint.parser },
    plugins: { 'lint-starter': { rules: { 'no-comment': noComment } } },
    rules: { 'lint-starter/no-comment': 'error' },
  },
);
