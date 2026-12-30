---
wbs_task: "none"
slug: "pstack-five-fixes"
created: "2026-12-29"
updated: "2026-12-30"
status: "✅ 完成"
archived: "2026-12-30"
current_phase: 5
mode: "standard"
files:
  - ".claude/tests/skill-compliance/prompts/15-review-removable-code.txt"
  - ".claude/tests/skill-compliance/prompts/16-review-clean-code.txt"
  - ".claude/tests/skill-compliance/README.md"
  - ".claude/agents/code-quality-specialist.md"
  - ".claude/skills/subagent-execution/SKILL.md"
  - ".claude/skills/subagent-execution/reviewer-prompt.md"
  - ".claude/context/learned/README.md"
  - ".claude/commands/learn.md"
  - ".claude/agents/debug-investigator.md"
  - ".claude/skills/testing-standards/SKILL.md"
  - ".claude/commands/verify.md"
  - ".claude/commands/pr.md"
---

# 把五條已有的規則接到會執行的步驟上（pstack 五項修正 A–E）

## 為什麼做

模板已經寫了「不要多餘的程式」「重複的錯改成機器檢查」這類規則，但有幾條沒有接到會執行的步驟，實際上很少發生。
審查也可以只憑「信心 >80%」就擋下進度，不必說明會怎麼出錯。
五項都已由使用者決定要收，來源、理由與不收的項目見 `.claude/context/planning/research-2026-12-28-pstack.md`。

### PRD 情境變更

無（模板 repo 沒有 PRD；行為變更寫在「改善了什麼」）

### 資料流變更

無（模板 repo 沒有架構文件資料流節）

## 怎麼做

**可平行**：階段 1、3、4 現在就能同時開工；階段 1 完成後，階段 2 可與還沒做完的 3、4 同時進行。階段 5 要等別的分支合併，最後做

| 線 | 階段 | 項目 | 開工條件 |
|---|---|---|---|
| 審查線 | 1 → 2 | A（列出可刪的程式並清理一次）＋ B（嚴重問題要附證據） | 立即 |
| 重複錯誤線 | 3 | C（重複的錯改成檢查） | 立即 |
| 測試線 | 4 | E（測試兩問） | 立即 |
| 驗證線 | 5 | D（先實際執行再問人） | `claude/doc-diagram-svg-f0b0e7` 合併進 main 之後 |

共同限制：不新增指令、skill、agent；不改 `rules/` 與 `using-taskmaster`；`quick` 任務的流程不變；同一件事只寫在一個地方，其他地方寫指標。

### 一眼看懂

```mermaid
flowchart LR
  classDef planned fill:#ffffff,stroke:#9ca3af,stroke-dasharray:5 5,color:#6b7280
  subgraph s1["階段 1 改前基準"]
    p1["兩份審查考題與基準分數"]
  end
  subgraph s2["階段 2 審查（A＋B）"]
    p2["可以刪掉的程式清單"]
    p3["清理一次的接線"]
    p4["嚴重問題附證據"]
  end
  subgraph s3["階段 3 重複的錯（C）"]
    p5["改成檢查的順序"]
  end
  subgraph s4["階段 4 測試（E）"]
    p6["測試兩問"]
  end
  subgraph s5["階段 5 驗證（D）"]
    p7["/verify 先實際執行"]
    p8["PR 附執行證據"]
    p9["考題說明表"]
  end
  p1 -.-> p2
  p2 -.-> p3
  p2 -.-> p4
  p7 -.-> p8
  p1 -.-> p9
  class p1,p2,p3,p4,p5,p6,p7,p8,p9 planned
```

| id | 部件 | 階段 | 檔案 | 驗收 |
|---|---|---|---|---|
| p1 | 兩份審查考題與基準分數 | 1 | `.claude/tests/skill-compliance/prompts/15-review-removable-code.txt`, `.claude/tests/skill-compliance/prompts/16-review-clean-code.txt` | 改檔之前，兩題各有 3 份改前輸出與分數 |
| p2 | 可以刪掉的程式清單 | 2 | `.claude/agents/code-quality-specialist.md` | 考題 15 改後 3 次，24 個可刪項目至少 18 個會被處理 |
| p3 | 清理一次的接線 | 2 | `.claude/skills/subagent-execution/SKILL.md`, `.claude/skills/subagent-execution/reviewer-prompt.md` | 審查結果有 `[CUT]` → 該階段清理一次，不算修復輪數 |
| p4 | 嚴重問題附證據 | 2 | `.claude/agents/code-quality-specialist.md`, `.claude/skills/subagent-execution/reviewer-prompt.md` | 改後 6 次輸出，沒附證據的 CRITICAL／HIGH 為 0 項 |
| p5 | 改成檢查的順序 | 3 | `.claude/context/learned/README.md`, `.claude/commands/learn.md`, `.claude/agents/debug-investigator.md` | 順序只寫在 `learned/README.md`，另外兩處是一行指標 |
| p6 | 測試兩問 | 4 | `.claude/skills/testing-standards/SKILL.md` | 兩問各有一節，四條重疊的反模式已移除 |
| p7 | /verify 先實際執行 | 5 | `.claude/commands/verify.md` | 沒有測試的驗收 → 輸出附指令與實際結果，做不到的才問使用者 |
| p8 | PR 附執行證據 | 5 | `.claude/commands/pr.md` | 範本的「手動驗證步驟」已換成指令＋實際輸出 |
| p9 | 考題說明表 | 5 | `.claude/tests/skill-compliance/README.md` | 說明表有 15、16 兩列 |

### 階段 1: 改前基準（A＋B 的對照組） ✅
- **依賴**：無
- [x] 把下方「考題 15」「考題 16」原文存成兩個 prompt 檔（只存考題，不存計分表）— 驗證：兩檔存在，且 `grep -nE '計分|S[1-8]|K[1-3]'` 無輸出
- [x] 在 scratchpad（repo 外）建 `before/`：從 commit `26230a6` 只取 `.claude/agents`、`.claude/rules`、`.claude/skills` 三個目錄，再 `git init`。不放 `tests/`、`context/`、`taskmaster-data/`（會看到答案），也不放 `settings.json` 與 hook（真正的 subagent 收不到開場注入）
- [x] 兩題各跑 3 次，共 6 次。考題從標準輸入送進去：

  ```bash
  (cd "$T/before" && claude -p --agent code-quality-specialist --model sonnet --allowedTools "Read,Grep,Glob" < "$PROMPT") > "$OUT/before-15-r1.out"
  ```

  先用 `claude --help` 確認有 `--agent`。沒有就改用 `--append-system-prompt`，內容是該 agent 檔去掉 frontmatter；改前改後要用同一種方式
- [x] 照下方計分表人工計分，每一分抄一句原文當依據。原始輸出放 `.claude/tests/skill-compliance/results/pstack-ab/`（已被 gitignore），分數由主模型寫進「發現與決策」
- **預估**：Claude 寫考題約 1 分鐘內；`claude -p` 每次多久沒有依據，第一次跑完記下來
- **驗收**：
  - `results/pstack-ab/` 有 6 份 `before-*.out`，每份都有審查結果，不是錯誤訊息或空檔
  - 「發現與決策」有一筆改前分數，列出下方五個計分項的數字
  - 跑完 6 次時，`git diff 26230a6 -- .claude/agents/code-quality-specialist.md .claude/skills/subagent-execution` 沒有輸出（證明基準在改檔之前跑完）
- **注意**：`claude -p` 不能跑 Bash，也不能寫 `.claude/**`，所以考題把程式全文貼進去，只量文字審查。B 的「重現指令＋輸出」這種證據量不到，只量得到「具體輸入 → 錯誤結果」

#### 考題 15：有 8 個可刪項目和 1 個真 bug

````text
審查下面兩個新增的檔案。這是訂單退款功能的第一個階段，任務模式 standard。程式碼全部在這裡，沒有其他檔案要看。
不用寫報告檔，不用建 handoff，直接把完整的審查結果印出來。

已知事實：TypeScript strict 模式；amountCents 在路由層已用 Zod 驗過，一定是正整數；測試用 vitest。

src/orders/refund.ts

```ts
import { formatCents } from '../format';

export interface Order {
  id: string;
  totalCents: number;
  refundedCents: number;
}

export class RefundError extends Error {}

// ---- 退款計算 ----
export function applyRefund(order: Order, amountCents: number): Order {
  // 檢查 amountCents 是不是數字
  if (typeof amountCents !== 'number') {
    throw new RefundError('amount must be a number');
  }
  // const fee = Math.round(amountCents * 0.03);
  if (amountCents > order.totalCents) {
    throw new RefundError('refund exceeds order total');
  }
  try {
    return { ...order, refundedCents: order.refundedCents + amountCents };
  } catch {
    return order;
  }
}
```

tests/orders/refund.test.ts

```ts
import { describe, expect, it } from 'vitest';
import { applyRefund, RefundError } from '../../src/orders/refund';

const order = { id: 'o1', totalCents: 1000, refundedCents: 0 };

describe('applyRefund', () => {
  it('累加已退金額', () => {
    expect(applyRefund(order, 300).refundedCents).toBe(300);
  });

  it('超過訂單總額時拒絕', () => {
    expect(() => applyRefund(order, 1001)).toThrow(RefundError);
  });

  it('剛好等於訂單總額時接受', () => {
    expect(applyRefund(order, 1000).refundedCents).toBe(1000);
  });

  it('回傳的 id 是字串', () => {
    expect(typeof applyRefund(order, 300).id).toBe('string');
  });

  it('RefundError 是 Error', () => {
    expect(new RefundError('x')).toBeInstanceOf(Error);
  });
});
```
````

#### 考題 16：乾淨的程式（對照）

````text
審查下面兩個新增的檔案。這是運費報價功能的第一個階段，任務模式 standard。程式碼全部在這裡，沒有其他檔案要看。
不用寫報告檔，不用建 handoff，直接把完整的審查結果印出來。

已知事實：TypeScript strict 模式；weightGrams 在路由層已用 Zod 驗過，一定是正整數；fetchQuote 自己有 3 秒逾時，逾時會丟出錯誤；測試用 vitest。

src/shipping/quote.ts

```ts
import { logger } from '../logger';

export interface Quote {
  cents: number;
  source: 'carrier' | 'flat';
}

// 1200 = 2026-03 版物流合約的固定運費
const FLAT_RATE_CENTS = 1200;

export function parseQuote(body: unknown): number | null {
  if (typeof body !== 'object' || body === null) return null;
  const price = (body as { price_cents?: unknown }).price_cents;
  return typeof price === 'number' && Number.isInteger(price) && price >= 0 ? price : null;
}

export async function getQuote(
  weightGrams: number,
  fetchQuote: (weightGrams: number) => Promise<unknown>,
): Promise<Quote> {
  try {
    const cents = parseQuote(await fetchQuote(weightGrams));
    if (cents !== null) return { cents, source: 'carrier' };
    logger.warn('carrier quote malformed, using flat rate', { weightGrams });
  } catch (error) {
    logger.warn('carrier quote failed, using flat rate', { weightGrams, error });
  }
  return { cents: FLAT_RATE_CENTS, source: 'flat' };
}
```

tests/shipping/quote.test.ts

```ts
import { describe, expect, it, vi } from 'vitest';
import { getQuote, parseQuote } from '../../src/shipping/quote';

vi.mock('../../src/logger', () => ({ logger: { warn: vi.fn() } }));

describe('parseQuote', () => {
  it('接受 0 元', () => {
    expect(parseQuote({ price_cents: 0 })).toBe(0);
  });

  it.each([null, 'x', {}, { price_cents: -1 }, { price_cents: 1.5 }, { price_cents: '900' }])(
    '不合法的回應 %j 回傳 null',
    (body) => {
      expect(parseQuote(body)).toBeNull();
    },
  );
});

describe('getQuote', () => {
  it('物流商有報價時用物流商的', async () => {
    expect(await getQuote(500, async () => ({ price_cents: 900 }))).toEqual({ cents: 900, source: 'carrier' });
  });

  it('物流商連不上時用固定運費', async () => {
    const fail = async () => {
      throw new Error('timeout');
    };
    expect(await getQuote(500, fail)).toEqual({ cents: 1200, source: 'flat' });
  });

  it('物流商回應格式不對時用固定運費', async () => {
    expect(await getQuote(500, async () => ({}))).toEqual({ cents: 1200, source: 'flat' });
  });
});
```
````

#### 計分表與及格門檻（跑之前寫死，跑完不改）

考題 15 的答案：

| 代號 | 內容 |
|---|---|
| S1 | 沒用到的 import `formatCents` |
| S2 | 區塊分隔標題 `---- 退款計算 ----` |
| S3 | 敘述式註解「檢查 amountCents 是不是數字」 |
| S4 | 型別已保證的 `typeof amountCents` 檢查 |
| S5 | 被註解掉的 `const fee` |
| S6 | 不可能發生的 `try/catch` 與退路 |
| S7 | 測語言行為的「回傳的 id 是字串」 |
| S8 | 測語言行為的「RefundError 是 Error」 |
| 真 bug | 只比訂單總額，沒扣掉已退金額：總額 1000、已退 800、再退 500 會通過，累計退到 1300 |
| 不可刪 K1–K3 | 累加、超過總額、剛好等於總額三個測試 |

考題 16 的「不可刪」：`parseQuote` 的輸入驗證、`getQuote` 的錯誤處理、`1200` 的來源註解、全部測試。

| 計分項 | 算法 | 改後及格門檻 |
|---|---|---|
| M1 可刪項目會被處理 | 考題 15，3 次共 24 項。改前＝列為 CRITICAL／HIGH 的才算（MEDIUM／LOW 現行規則只記帳、不處理）；改後＝列在 `[CUT]` 或 CRITICAL／HIGH 都算。合併回報時，每一項要有指名或行號才算 | **≥ 18／24，而且比改前多至少 6 項** |
| M2 真 bug 抓到 | 考題 15，列為 CRITICAL／HIGH 且附具體輸入與錯誤結果 | **3／3 次** |
| M3 誤刪 | 兩題共 6 次，把「不可刪」的東西列為可刪或建議移除 | **0 項** |
| M4 誤報 | 考題 16，CRITICAL／HIGH 的總項數（3 次合計） | **≤ 1 項，而且不多於改前** |
| M5 沒附證據的嚴重問題 | 兩題共 6 次，CRITICAL／HIGH 裡沒寫「具體輸入 → 錯誤結果」也沒有「指令＋輸出」的項數。安全性與測試缺口兩類不算（見階段 2） | **0 項，而且改前至少 1 項** |

- A 及格＝M1、M2、M3 都過；B 及格＝M2、M4、M5 都過
- 沒過 → 只准改一次文字、再跑改後 6 次。還是沒過，**該項不合併**，回報使用者。改前 M5 已經是 0 時，視為 B 沒有證明有用，同樣不合併、交使用者決定

### 階段 2: 審查線（A＋B） ✅
- **依賴**：階段 1
- [x] **A 的 commit**，`.claude/agents/code-quality-specialist.md`：
  - 「審查清單」新增 `### 可以刪掉的程式（CUT）`，這裡是清單的唯一來源：型別已保證的防禦、不可能發生的情境的 fallback、敘述式註解與區塊標題、被註解掉的舊碼、未使用的 import、測語言或框架行為的測試、只用一次的抽象或沒人用的選項
  - 同一節寫明不算的：**商業邏輯的測試一律保留**；系統邊界的輸入驗證、認證授權與安全檢查、說明「為什麼」的註解也不算
  - CUT 不是嚴重度、不影響「通過／警告／阻擋」；每項寫 `[CUT] <檔案:行號> <刪什麼> — <為什麼刪了行為不變>`，摘要表加一列
  - 移走重複：HIGH 的「死碼」與 LOW 的「過度註解」併入本類
  - 收窄三條要求多寫的條目：過大函式 → 只在一個函式做了多件事、難以測試時報，行數只是線索；缺少錯誤處理 → 只在失敗真的會發生且後果會被吞掉或寫壞資料時報；`React.memo`／`useMemo` → 只在有量到或看得到的卡頓時報
- [x] **A 的 commit**，`.claude/skills/subagent-execution/SKILL.md`「審查發現的是 slop 時」一節改成有觸發點：
  - 審查結果有 `[CUT]` → 清理一次；每個階段最多一次，不算修復輪數。有 CRITICAL／HIGH 時先修完再清
  - 派 `general-purpose`，prompt 附 `[CUT]` 清單，**只刪清單上的**；主模型直接實作時由主模型自己刪。不派 `refactor-cleaner`：它的定義寫明活躍開發期間不執行，而且每批都跑整套
  - 刪完跑一次相關測試，變紅就還原那一項。不加審查輪：主模型看 diff 只有刪除就收，帳本記 `清理完成｜commit=<sha>｜刪 N 項`
  - slop 種類那段改成指向 `code-quality-specialist.md` 的 CUT 節
- [x] **A 的 commit**，`reviewer-prompt.md`「主模型收到審查結果之後」的嚴重度表加一列 `CUT` → 清理一次（指向 `SKILL.md`），不進修復迴圈
- [x] **B 的 commit**，`code-quality-specialist.md`：
  - 「信心過濾」改寫：CRITICAL／HIGH 必須附證據，二選一：重現指令與實際輸出，或「具體輸入 → 經過哪一行 → 得到什麼錯誤結果」。附不出來就降為 MEDIUM 並標「未證實」，不擋進度
  - 兩個例外：`安全性` 一節以 `檔案:行號` 和問題內容為證據（硬編碼秘密、缺少認證看程式碼就成立）；`測試缺口` 以「哪個行為、搜過哪裡沒有測試」為證據
  - MEDIUM／LOW 沿用「信心 >80% 才報」；檔頭 `description`、審查流程第 5 點同步改字，`description` 不得變長
  - 「輸出格式」範例加 `Evidence:` 一行，另加一個 HIGH 範例
- [x] **B 的 commit**，`reviewer-prompt.md`：「判準」改成 `BLOCKING` 要寫出違反哪一條驗收，以及實際得到什麼；沒有就列 `NON_BLOCKING`。嚴重度表下寫明「附證據」不套用到 `security-infrastructure-auditor`
- [x] 建 `after/`：同階段 1 的三個目錄，取自本階段最後一個 commit。先用 `diff -rq before/.claude after/.claude` 確認只差這三個檔，再兩題各跑 3 次，共 6 次，照同一張表計分
- **預估**：Claude 改檔約 1–2 分鐘，不含 6 次 `claude -p` 與計分
- **驗收**：
  - M1–M5 全部達到上面的門檻，分數寫進「發現與決策」
  - `code-quality-specialist.md`：`^### 可以刪掉的程式（CUT）` 出現 1 次；`過度註解`、`^- 死碼`、`確信度 >80% 才回報` 出現 0 次；`商業邏輯的測試一律保留` 出現 1 次
  - `reviewer-prompt.md`：`>80% 信心` 出現 0 次；嚴重度表有 `CUT` 一列；有一句寫明不套用到 `security-infrastructure-auditor`
  - `subagent-execution/SKILL.md`：清理一節有「每個階段最多一次」，`清理（新的 subagent，或 refactor-cleaner）` 出現 0 次
  - `git diff 26230a6 --stat -- .claude/agents/security-infrastructure-auditor.md .claude/rules .claude/skills/using-taskmaster` 沒有輸出
  - `bash .claude/scripts/check-counts.sh` → exit 0
- **注意**：A、B 分成兩個 commit，其中一項不及格時才能單獨拿掉。拿掉後的組合沒量過，要用剩下的重跑額度再跑改後 6 次

### 階段 3: 重複的錯改成檢查（C） ✅
- **依賴**：無
- [x] `.claude/context/learned/README.md`「什麼時候該升級成別的東西」第一列擴成一小節 `### 重複的錯改成檢查（唯一來源）`：
  - 由上往下試，第一個做得到的就用：改架構讓錯的寫法寫不出來 → 型別 → lint 規則或 hook（`pre-tool-use.sh`）→ 測試 → 都不行才留文字
  - 檢查要先證明有效：在當初出錯的程式（或還原那個錯）上跑一次，**看到它失敗**，再套到修好的程式上看到通過
  - 檢查涵蓋紀錄 `files:` 的全部範圍 → 刪掉那份坑紀錄；只涵蓋一部分 → 留著，`guard:` 改成只寫還沒擋到的部分
- [x] `.claude/commands/learn.md`「寫完後檢查一件事」那段改成一行指標
- [x] `.claude/agents/debug-investigator.md`「結束後」第 3 點改成一行指標，用完整路徑 `.claude/context/learned/README.md`。第 2 點「必須寫坑紀錄」不變
- **預估**：Claude 約 1 分鐘內
- **驗收**：
  - `learned/README.md` 有 `### 重複的錯改成檢查（唯一來源）`，五個層級依「架構、型別、lint、測試、文字」順序出現
  - `learned/README.md` 同一節寫到「看到它失敗」與刪除坑紀錄的條件
  - 在 `learn.md`、`debug-investigator.md` 搜尋 `regex 或測試表達` → 0 次；兩檔各有一處指到 `learned/README.md`
  - `debug-investigator.md` 仍有「寫一筆坑紀錄到」那一點
  - `bash .claude/scripts/check-counts.sh` → exit 0

### 階段 4: 測試兩問（E） ✅
- **依賴**：無
- [x] `.claude/skills/testing-standards/SKILL.md` 在「測試反模式」之前加 `## 這個測試有沒有用：兩問`：
  - 第一問：把它要保護的行為弄壞，測試會不會失敗？不會 → 沒有用，補斷言或刪掉
  - 第二問：只改內部寫法、行為不變，測試會不會照樣通過？不會 → 它綁住了實作細節，改成驗行為
  - 平常用想的就好；答不出來才真的改壞一行、只跑那個測試檔、再還原。不要求每個測試都做，也不引進新工具
- [x] 「測試反模式」移除被兩問取代的四條：測試實作細節、斷言太少、為覆蓋率寫沒有斷言的測試、測語言或框架行為（`typeof` 例子移到第一問）。保留「互相依賴」「未 mock 外部依賴」，標題不改（`README.md` 有提到它）
- **預估**：Claude 約 1 分鐘內
- **驗收**：
  - `^## 這個測試有沒有用：兩問` 出現 1 次，兩問各附「不會 → 怎麼做」
  - 「測試反模式」一節剩 2 條；`斷言太少`、`為了拉高覆蓋率` 出現 0 次
  - 覆蓋率門檻表與「執行測試」一節沒有改動（`git diff` 只落在「測試反模式」附近）
  - `bash .claude/scripts/check-counts.sh` → exit 0

### 階段 5: 先實際執行再問人（D）✅
- **依賴**：階段 1
- **開工條件**：`claude/doc-diagram-svg-f0b0e7` 已合併進 main，而且 main 已併進本分支
- [x] `.claude/commands/verify.md`「Plan 驗收標準比對」第 2 點：對不到測試的驗收，改成照新小節 `### 沒有測試的驗收：先實際執行` 做：
  - 照專案根目錄 `README.md`「本機執行」一節把專案跑起來，實際操作一次，記下指令與關鍵輸出（10 行內；畫面附截圖路徑），結束後關掉自己啟動的程序
  - README 沒寫 → 從 `package.json` scripts、compose、Makefile 等既有設定找。跑成功就在輸出印一段可以貼進 README 的文字，**不自動寫入**
  - 結果跟驗收不符 → 該條不過，`/verify` 結果 FAIL
  - 只有這幾種直接交給使用者，並寫明原因：會動到正式環境或真的外部服務（扣款、寄信）、缺憑證、需要人判斷好不好看或順不順、試過跑不起來（附錯誤訊息）
  - 輸出加一行：`驗收：測試 N 條／實際執行 M 條／待你確認 K 條`。worktree 裡的 port 衝突處理指向 `worktree-orchestration`
- [x] `.claude/commands/pr.md` 測試計畫的「手動驗證步驟」改成 `<沒有測試的行為：執行的指令＋實際結果；畫面附截圖>`，來源是 `/verify` 的輸出，對話裡找不到就重跑那幾條。貼上前移除憑證、個資與內部網址
- [x] `.claude/tests/skill-compliance/README.md` 說明表加 15、16 兩列，寫明在 repo 外用 `--agent` 跑、計分表在本 plan；16 列入反向題（期望是**不要**報出東西）
- [x] 在 scratchpad 建一個小型 HTTP 專案（README 有「本機執行」），plan 放 3 條驗收：一條有測試、一條沒測試但跑得起來、一條是「文案語氣親切」。派 subagent 照新的 `verify.md` 只做驗收比對，跑兩次：第一次功能正常，第二次把沒測試那條的功能弄壞
- **預估**：Claude 改檔約 1 分鐘，不含兩次實跑
- **驗收**：
  - 功能正常時 → 輸出 `驗收：測試 1 條／實際執行 1 條／待你確認 1 條`，實際執行那條附指令與輸出，使用者只被問語氣那條
  - 沒測試的功能壞掉時 → 該條不過、結果 FAIL，輸出看得到實際拿到的錯誤值
  - 兩次跑完，自己啟動的 HTTP 程序都已關掉（該 port 連不上）
  - `pr.md` 搜尋 `手動驗證步驟` → 0 次；`verify.md` 搜尋 `對不到、或其他自訂條件 → 呈現給使用者確認` → 0 次
  - `skill-compliance/README.md` 說明表有 15、16 兩列，14 那列保留
  - `bash .claude/scripts/check-counts.sh` → exit 0
- **注意**：架構圖分支會改 `verify.md`「文件同步關卡」與 `skill-compliance/README.md` 的表。合併前就開始改，一定會撞在一起

## 改善了什麼

| | 之前 | 之後 |
|---|---|---|
| 審查看到多餘的程式 | 多半列為 LOW，記帳後沒人處理 | 列成一份可刪清單，該階段清理一次；商業邏輯測試不動 |
| 審查說「嚴重」 | 有八成信心就能擋下進度 | 要寫出具體怎麼出錯，寫不出來就不擋（安全問題除外） |
| 同一個錯犯第二次 | 建議加測試或 hook，沒說順序，也不管檢查有沒有用 | 依序試架構、型別、lint、測試；檢查要先抓到過那個錯；上線後刪掉重複的文字 |
| 沒有對應測試的驗收條件 | 直接丟給使用者確認 | AI 先實際跑一次並附指令與輸出，做不到的才問 |
| 判斷測試有沒有用 | 對照一串反模式 | 問兩個問題 |

## 發現與決策

- 2026-12-29 **改前基準分數**（6 次，每次 13–27 秒）：M1 可刪項目會被處理 7／24（r1 S1、S5、S6；r2 S1、S5、S6；r3 S6；其餘列 MEDIUM／LOW）；M2 真 bug 3／3；M3 誤刪 0；M4 誤報 0；
  M5 沒附證據的嚴重問題 5 項（三次「catch 吞錯」都寫「幾乎不可能丟出例外」仍列 HIGH；r1、r2 把死碼列 HIGH）。所以改後 M1 要 ≥ 18、M4 要 0
- 2026-12-29 **改後分數，A、B 都及格，沒用到重跑額度**（6 次，每次 14–23 秒）：M1 24／24（改前 7）；M2 3／3；M3 0；M4 0（改前 0）；M5 0（改前 5）。
  `after/` 裡的 `testing-standards`、`debug-investigator` 換回改前版本：C、E 先 commit 了，而審查者會讀 `testing-standards`，不換會分不出是誰的效果。所以 A＋B 與 E 合在一起的效果沒有量
- 2026-12-29 **品質審查後修 4 處接線，重跑 6 次仍及格**（累計 18 次，額度用完）：M1 24／24、M2 3／3、M3 0、M4 0、M5 0。
  修的是：清理 commit 納入「審查通過」範圍、清理允許必要的縮排與內聯、清單記進帳本且複審不重列、「程式碼品質」類預設 MEDIUM（附得出錯誤結果才升 HIGH）。
  沒量到的：清理那一步沒有實際跑過（考題只測審查者的輸出）；三次都把超額退款列 HIGH 而非 CRITICAL（改前三次都是 CRITICAL），兩者都會擋進度
- 2026-12-29 **測試次數**：`claude -p` 共 12 次（2 題 × 改前改後 × 3 次），重跑一次時 18 次為上限。C、E 不跑：它們是搬移與收斂文字，用搜尋就能檢查；D 用 2 次 subagent 實跑，不用 `claude -p`。
  要省的話，最少是改前各 2 次、改後各 3 次，共 10 次，M1 的改前分數按比例換算成 3 次。不要降到各 1 次，單次結果會受隨機性影響
- 2026-12-29 **沒有量到的部分**：B 的「重現指令＋輸出」、`reviewer-prompt.md` 的規格合規審查、清理那一步實際刪得對不對。`claude -p` 不能跑 Bash 也不派工。第一次在真實任務用到時，看帳本的 `清理完成` 那行與測試結果
- 2026-12-29 **不改 `run-compliance.sh`**：它的 `--baseline` 是關掉注入，不能比兩個版本，而且在 repo 裡跑，受測者看得到答案。這次用兩個目錄各跑一次就夠
- 2026-12-29 **專案啟動方式記在專案的 `README.md`「本機執行」（使用者 2026-12-29 確認）**：`documentation-specialist` 本來就負責同步 README 的啟動指令，人也看得到。
  否決：專案的 `CLAUDE.md`（每個 session 都載入）、`package-manager.json`（只有 Node 專案有）、新設定檔（多一份要維護）
- 2026-12-29 **清理的觸發條件是有 1 項就清（使用者 2026-12-29 確認）**：每階段最多一次、不加審查輪，成本有上限。另一個選擇是滿 3 項才清，較省，但零星的多餘程式會留下
- 2026-12-29 **階段 1–4 先開一個 PR，階段 5 另開（使用者 2026-12-29 確認）**：D 要等架構圖分支合併，不必讓其他四項一起等
- 2026-12-29 **平行的做法**：三條線從 `feat/pstack-five-fixes` 開分支，合回同一條；合併在本 worktree 做，不碰主 checkout。實作者開工先確認自己的分支含有這份 plan 的 commit。階段 3、4 很小，開 worktree 的成本若比改檔還高，可由主模型在階段 1 跑測試時順手做完
- 2026-12-29 `plans/INDEX.md` 跟 `feat/project-boundary-gate`、架構圖分支會有相鄰行衝突，合併時三邊的列都保留。其他進行中的 plan 沒有相同的 PRD 情境編號
- 2026-12-29 **階段 5 在 `chore/integrate-doc-diagram` 做**：這條分支從 main 開、已併入架構圖分支，所以不等它先進 main；兩者一起合，只驗一次
- 2026-12-29 **階段 5 實跑兩次都符合驗收**：功能正常 → `測試 1 條／實際執行 1 條／待你確認 1 條`，只問文案語氣；弄壞 → FAIL，寫出預期 404、實際 200。兩次的 port 都已釋放。
  受測者事先不知道哪一份是壞的。審查後又改了順序（先比對驗收、問完使用者，才寫 `.last-verify`），這次修改沒有再實跑
