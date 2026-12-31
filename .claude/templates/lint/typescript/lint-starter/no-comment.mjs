/* eslint-disable -- 檢查工具本身，不受專案 lint 管 */
const MESSAGE =
  '不准新增註解。先刪掉；想說明程式在做什麼就改名或抽函式；真的有程式表達不了的原因，才寫「why: 原因」（最多 2 行）。';
const WHY_MAX_LINES = 2;
const WHY_MAX_LENGTH = 120;

const LINE_DIRECTIVE = /^\s*(eslint-disable(?:-next-line|-line))(?![\w-])(.*)$/s;
const BLOCK_DIRECTIVE = /^\s*(eslint-disable(?:-next-line|-line)?|eslint-enable|eslint)(?![\w-])(.*)$/s;
const RULE_NAMES = /^[\w@/-]+(?:\s*,\s*[\w@/-]+)*\s*,?$/;
const SETTING = `["']?[\\w@/-]+["']?\\s*:\\s*(?:["']?(?:off|warn|error)["']?|[012]|\\[(?:[^\\[\\]]|\\[[^\\[\\]]*\\])*\\])`;
const RULE_SETTINGS = new RegExp(`^${SETTING}(?:\\s*,\\s*${SETTING})*\\s*,?$`);
const USE_DIRECTIVE = /^use [a-z]+(?:[ :-]+[a-z]+)*$/;
const REFERENCE =
  /^\/\s*<reference\s+(?:path|types|lib|no-default-lib)\s*=\s*(?:"[^"]*"|'[^']*')(?:\s+(?:resolution-mode|preserve)\s*=\s*(?:"[^"]*"|'[^']*'))*\s*\/>\s*$/;
const TS_IN_LINE = /^\/?\s*(@ts-(?:ignore|expect-error)|@[tT][sS]-[nN][oO][cC][hH][eE][cC][kK])(.*)$/;
const TS_IN_BLOCK = /^(?:\/|\*)*\s*(@ts-(?:ignore|expect-error))(.*)$/;

// why: TypeScript 只認區塊註解最後一行的指令，@ts-nocheck 只認 // 開頭的
function tsDirective(comment) {
  if (comment.type === 'Line') return TS_IN_LINE.exec(comment.value);
  return TS_IN_BLOCK.exec(`/*${comment.value}`.split(/\r?\n/).at(-1).trim());
}

function isAllowedDirective(comment) {
  const pattern = comment.type === 'Line' ? LINE_DIRECTIVE : BLOCK_DIRECTIVE;
  const match = tsDirective(comment) ?? pattern.exec(comment.value);
  if (!match) return undefined;
  const [, name, rest] = match;
  const [, target = rest, reason] = /^(.*?)\s-{2,}\s+(.*)$/s.exec(rest) ?? [];
  if (name === 'eslint-enable') return RULE_NAMES.test(target.trim());
  if (!reason?.trim()) return false;
  if (name.startsWith('@')) return name === '@ts-expect-error';
  return (name === 'eslint' ? RULE_SETTINGS : RULE_NAMES).test(target.trim());
}

export default {
  meta: { type: 'suggestion', schema: [], messages: { comment: MESSAGE } },
  create(context) {
    const { sourceCode } = context;

    const startsItsLine = (comment) => {
      const before = sourceCode.lines[comment.loc.start.line - 1].slice(0, comment.loc.start.column);
      if (/^\s*$/.test(before)) return true;
      if (!/^\s*\{\s*$/.test(before)) return false;
      const node = sourceCode.getNodeByRangeIndex(comment.range[0]);
      return node?.type === 'JSXExpressionContainer' || node?.type === 'JSXEmptyExpression';
    };

    const isWhy = (comment) =>
      comment.loc.start.line === comment.loc.end.line &&
      /^\s*why:\s*\S/.test(comment.value) &&
      [...sourceCode.getText(comment)].length <= WHY_MAX_LENGTH &&
      startsItsLine(comment);

    const isExportDoc = (comment) => {
      if (comment.type !== 'Block' || !comment.value.startsWith('*')) return false;
      const next = sourceCode.getTokenAfter(comment);
      const exported =
        next?.value === 'export' ||
        sourceCode.ast.body.some(
          (node) => node.type.startsWith('Export') && node.declaration?.decorators?.[0]?.range[0] === next?.range[0],
        );
      return (
        exported &&
        /^[ \t]*(\r?\n)?[ \t]*$/.test(sourceCode.text.slice(comment.range[1], next.range[0]))
      );
    };

    const licenseHeader = (comments) => {
      const firstToken = sourceCode.ast.tokens[0];
      const header = comments.filter(
        (c) => (c.type === 'Line' || c.type === 'Block') && (!firstToken || c.range[1] <= firstToken.range[0]),
      );
      const blocks = [];
      for (const comment of header) {
        const block = blocks.at(-1);
        if (block && comment.loc.start.line <= block.at(-1).loc.end.line + 1) block.push(comment);
        else blocks.push([comment]);
      }
      return new Set(
        blocks.filter((block) => block.some((c) => /SPDX-License-Identifier|Copyright/.test(c.value))).flat(),
      );
    };

    const isStrayString = (node) => {
      const { expression, directive } = node;
      const isString =
        expression.type === 'TemplateLiteral' || (expression.type === 'Literal' && typeof expression.value === 'string');
      if (!isString || (directive !== undefined && USE_DIRECTIVE.test(directive))) return false;
      return sourceCode.getAncestors(node).some((ancestor) => /Function/.test(ancestor.type));
    };

    return {
      ExpressionStatement(node) {
        if (isStrayString(node)) context.report({ node, messageId: 'comment' });
      },
      Program() {
        const comments = sourceCode.getAllComments();
        const license = licenseHeader(comments);
        let whyLine = 0;
        let whyRun = 0;
        for (const comment of comments) {
          if (comment.type === 'Shebang' || comment.type === 'Hashbang') continue;
          if (comment.type === 'Line' && REFERENCE.test(comment.value)) continue;
          const directive = isAllowedDirective(comment);
          if (directive === true) continue;
          if (directive === undefined) {
            if (license.has(comment) || isExportDoc(comment)) continue;
            if (isWhy(comment)) {
              whyRun = comment.loc.start.line === whyLine + 1 ? whyRun + 1 : 1;
              whyLine = comment.loc.start.line;
              if (whyRun <= WHY_MAX_LINES) continue;
            }
          }
          context.report({ loc: comment.loc, messageId: 'comment' });
        }
      },
    };
  },
};
