# 研究筆記：pstack 的開發方法 × 這個模板

- 日期：2026-12-28
- 範圍：只研究，沒有改任何 agent／skill／rule／指令／hook
- 對照基準：本 repo commit `968c0b1`；pstack commit `3f7f415a493a0d5d42c8a178469f0146e8e7f6a1`（版本 0.15.51）
- 對應計畫：`.claude/taskmaster-data/plans/` 下同日的 pstack 整合計畫

## 結論

pstack 的做法這個模板多數已經有。真正的差距集中在一件事：**模板有寫規則，但有幾條沒有接到會執行的步驟上。**

1. 「多餘程式碼另派一次清理」寫在 `subagent-execution`，但審查清單沒有這一類，所以很少會觸發。
2. 審查發現只要求「信心 >80%」，不要求附證據。
3. 「同一個坑能用機器檢查就升級」寫了三處，但沒要求證明檢查有效，也沒要求事後刪掉文字。
4. `/verify` 只跑建置與測試，驗收條件對不到測試時直接丟給使用者，沒有先實際執行。
5. 測試品質的判準是一串反模式，沒有一個可操作的判斷方法。

## 來源與取得狀況

| # | 來源 | 取得方式 | 狀態 |
|---|---|---|---|
| 1 | [cursor/plugins 的 pstack](https://github.com/cursor/plugins/tree/main/pstack) | git clone | 完整取得，核心檔已讀；未逐份讀的列在文末 |
| 2 | [liutommy/pstack-guide](https://github.com/liutommy/pstack-guide) | git clone，commit `347e7b6a` | 讀了 README 與 `content/` 的總覽、架構；它收錄的上游 skill 與來源 1 逐檔比對無差異 |
| 3 | [影片 O_zcc6Xl12g](https://www.youtube.com/watch?v=O_zcc6Xl12g)：Lauren Tan〈All Code Is Slop (Except Mine)〉，17:31 | YouTube 字幕下載失敗（`HTTP Error 429: Too Many Requests`），改用主辦單位 ai.engineer 演講頁提供的逐字稿 | 完整逐字稿 |
| 4 | [影片 OPAdcgNb4ts](https://www.youtube.com/watch?v=OPAdcgNb4ts)：Agent 煉金術士〈SpaceX 主任工程師教你：讓 AI 少寫垃圾〉，9:33 | YouTube 繁中自動字幕 | 完整字幕；內容是來源 3 的中文整理，屬二手 |

四個來源都拿到內容，沒有用標題猜測的部分。沒有安裝 pstack，也沒有執行它的腳本。

### 授權

| 來源 | 授權 | 能做什麼 |
|---|---|---|
| pstack | MIT，© 2026 Lauren Tan（`pstack/LICENSE`） | 可改寫、可收錄；收錄大段原文要附著作權與授權聲明 |
| cursor-team-kit（`/deslop` 所在） | MIT，© 2026 Cursor | 同上 |
| pstack-guide | 上游 prompt 與譯文依 README 沿用 MIT；它自己寫的註解沒有明確授權 | 只參考，不收錄 |
| 兩支影片 | 無開放授權 | 只摘要並註明出處 |

本次建議全部用自己的話寫進模板，不收錄原文，因此不需要在模板內附授權檔；計畫與本筆記保留出處即可。

## 第 1 題：pstack 由哪些部分組成、怎麼串

路徑相對於來源 1 的 `pstack/`。

| 部分 | 解決什麼 | 出處 |
|---|---|---|
| 入口 `poteto-mode` | 一次載入不可妥協的規則、原則索引、派工規則 | `skills/poteto-mode/SKILL.md` |
| 22 份 playbook | 每種工作（修 bug、重構、開 PR…）一份固定步驟，抄進待辦照做 | `skills/poteto-mode/playbooks/` |
| 24 個 `principle-*` skill | 單一原則一檔，用到才讀全文 | `skills/principle-*/SKILL.md` |
| 工作用 skill | 審查 `interrogate`、消滅重複錯誤 `correct`、建立驗證方式 `create-verification-skill`、清註解 `no-comments`、刪規則文字 `no-prose` 等 | `skills/` |
| 2 個 agent | 照 poteto-mode 做事的 `poteto-agent`、只審註解的 `comment-sicko` | `agents/` |
| Claude Code 對照表 | Cursor 工具名對應到 Claude Code | `docs/harness/claude-code.md` |
| 自動化範例 | Slack 問題分流，預設不啟用 | `automations/benny/` |

流程：重述目標與最小改動 → 選 playbook → 先定資料形狀 → 委派實作 → 在真實介面上驗證 → 整理成小 commit → 清多餘程式碼與註解 → 開 PR → 由沒寫這段程式的 agent 逐個 PR 驗證。

### 只在影片或導讀出現、pstack 原始碼沒有的

- 分層圖：程式架構 → 靜態分析 → 驗證 → 文字規則 → 人工審查，越往後成本越高。原始碼有相同順序的文字版（`skills/correct/SKILL.md:17-22`），沒有圖。
- 數字：註解 65,824 → 1,227、lint 規則 7 → 167、一個月約 11,000 個 PR、撤回率約 0.5%、約七成 token 用在驗證。都是講者自述，未經查證。ai.engineer 頁面也提醒撤回率不含「用後續 PR 修掉」的 bug，而且同一張表有變差的指標（閒置記憶體 488 → 545 MiB）。
- 某個前端框架禁用 `useEffect`、限制目錄 import 的案例。
- 建議導入順序：先用 lint 擋新增 → 清舊寫法 → 做強驗證 → 最後才自動化。

## 第 2 題：靠什麼減少沒用的產出、提高品質

| 做法 | 具體規則 | 出處 |
|---|---|---|
| 重複的錯誤改成寫不出來 | 依序試：改架構 → 型別 → lint → 測試 → 最後才寫文件；每個檢查要證明會在過去真實的錯誤上失敗；規則配一欄「由什麼強制」 | `skills/correct/SKILL.md:15-30` |
| 能用結構解就不留文字 | 第二次寫同一句指示時就該改成檢查 | `skills/principle-encode-lessons-in-structure/SKILL.md:3-11` |
| 審查發現要有證據 | 跑得出錯誤的才算；沒有證據的丟掉並說明 | `skills/interrogate/SKILL.md:9-23` |
| 清掉多餘程式碼 | 多餘註解、信任路徑上不該有的防禦、用 `any` 繞型別、過深巢狀；行為不變 | `cursor-team-kit/skills/deslop/SKILL.md`（同 repo 的另一個 plugin，**不在 pstack 裡**），由 `playbooks/opening-a-pr.md:5` 呼叫 |
| 只留必要註解 | 例外只有授權聲明、外部逼出來的怪行為、格式化工具指示、公開 API 合約、解釋限制的連結 | `agents/comment-sicko.md:14-20` |
| 驗證真的東西 | 直接執行功能、讀實際值；自我回報與快取不算 | `skills/principle-prove-it-works/SKILL.md:9-11` |
| 只有測試不算驗證 | PR 要同時有單元、實跑、效能的證據 | `playbooks/multi-phase-plan.md:8` |
| 記錄怎麼把專案跑起來 | 啟動指令、怎麼知道好了、怎麼操作、留什麼證據、怎麼清理 | `skills/create-verification-skill/SKILL.md:27-38` |
| 測試只驗行為 | 弄壞行為測試要失敗；只改內部測試要通過 | `skills/principle-test-behavior-not-implementation/SKILL.md:13-16` |
| 先刪再加、改動最小 | 不寫規格外的驗證與防護；重構沒讓程式更好讀就還原 | `skills/principle-subtract-before-you-add/SKILL.md:16`、`skills/principle-laziness-protocol/SKILL.md:10`、`playbooks/refactoring.md:13` |
| 規則文字也要證明有用 | 事先寫好淘汰門檻，各版本獨立跑 3 次，看受測者實際開了哪些檔 | `skills/no-prose/SKILL.md:32-46`、`playbooks/eval.md:17-23` |

## 第 3 題：逐項對照

| pstack 做法 | 模板現況 | 判定 |
|---|---|---|
| 最小改動、不做假想需求 | `.claude/rules/coding-style.md`「克制原則」 | 已經有 |
| 註解預設不寫 | 同檔「註解」，四種例外 | 已經有 |
| 先找既有做法 | 同檔「先研究再實作」 | 已經有 |
| 先重現、修根因 | `.claude/agents/debug-investigator.md:57-132` | 已經有 |
| 先寫失敗測試，依程式性質決定 | `.claude/skills/tdd-workflow/SKILL.md:16-71` | 已經有 |
| 驗收條件變成測試 | `.claude/skills/plan-format/SKILL.md:177-192` | 已經有 |
| 小階段、審查、有上限的修復 | `.claude/skills/subagent-execution/SKILL.md:164-186` | 已經有 |
| 執行中不逐步停下來問 | `.claude/skills/subagent-execution/SKILL.md:218-236` | 已經有 |
| 規則文字用對照測試驗證 | `.claude/skills/writing-extensions/SKILL.md:130-149`、`.claude/tests/skill-compliance/` | 有但較弱：`--baseline` 是關掉所有注入，不能比「改前／改後」兩個版本 |
| 清掉多餘程式碼 | `.claude/skills/subagent-execution/SKILL.md:190-214` 說要另派清理；但 `.claude/agents/code-quality-specialist.md:48-91` 沒有這一類，註解只列 LOW（`:88`），而 `.claude/skills/subagent-execution/reviewer-prompt.md:95` 規定只剩 MEDIUM／LOW 不加輪 | 有但較弱：沒有觸發點 |
| 審查發現附證據 | `code-quality-specialist.md:42`、`reviewer-prompt.md:57` 只有「>80% 信心」 | 有但較弱 |
| 重複錯誤改成檢查 | `.claude/commands/learn.md:93-94`、`.claude/agents/debug-investigator.md:51-52`、`.claude/context/learned/README.md:61` 三處同義 | 有但較弱：沒提型別與 lint、沒要求證明檢查有效、沒要求刪掉文字 |
| 測試只驗行為 | `.claude/skills/testing-standards/SKILL.md:102-109` 列反模式 | 有但較弱：沒有判斷方法 |
| 在真實介面上驗證 | `.claude/commands/verify.md:11-100` 是建置、型別、lint、測試、稽核；`:201` 對不到測試就交給使用者；`.claude/commands/pr.md` 測試計畫只有「手動驗證步驟，如果有 UI 變更」 | 沒有 |
| 記錄怎麼把專案跑起來 | 只有 Node 的 dev 指令（`.claude/skills/node-package-manager/SKILL.md:60`） | 沒有 |
| `poteto-mode` 入口 | 與 `using-taskmaster` 的路由重疊 | 衝突，不該收 |
| 能不問人就不問人 | 與 `.claude/rules/interactive-qa.md`、`pr.md` 的兩次確認相反 | 衝突，不該收 |

另外，`code-quality-specialist.md` 的「過大函式 >50 行」「缺少錯誤處理」列 HIGH、「缺少 React.memo」列 MEDIUM（`:61-83`），都是要求多寫程式的方向。這是從清單推論的風險，沒有實測。

本模板的 `.claude/skills/unslop` 處理 UI 外觀，pstack 的 `unslop` 處理文字，同名不同用途。

## 第 4 題：建議

「常駐 context」指每個 session 一開始就載入的文字，越多越會稀釋其他規則。以下五項都不增加。

### 收

| 代號 | 內容 | 放哪一層、改哪些檔 | 可刪或合併 |
|---|---|---|---|
| A | 審查多一類「可以刪掉的程式」，並接上既有的一次清理 | agent：`agents/code-quality-specialist.md`；skill：`subagent-execution/SKILL.md`、`reviewer-prompt.md` | LOW 的「過度註解」併入這一類；三條要求多寫的條目收窄 |
| B | CRITICAL／HIGH 要附證據：重現指令與輸出，或輸入到錯誤結果的具體路徑；附不出來就不擋 | 同 A 的檔案。不套用到 `agents/security-infrastructure-auditor.md`：硬編碼秘密、缺少認證這類問題看程式碼就能成立，要求重現會漏報 | 取代「>80% 信心」對高嚴重度的用途 |
| C | 重複錯誤改成檢查：架構 → 型別 → lint → 測試 → 文件；檢查要在真實錯誤上失敗過；上線後刪掉對應文字 | `context/learned/README.md` 當唯一來源 | `learn.md:93-94`、`debug-investigator.md:51-52` 改成一行指標 |
| D | 驗收條件對不到測試時，先實際執行並附指令與輸出，做不到才問使用者 | command：`verify.md`、`pr.md` | PR 範本的「手動驗證步驟」改成附證據 |
| E | 測試兩問：弄壞行為會不會失敗、只改內部會不會通過 | skill：`testing-standards/SKILL.md` | 取代反模式清單中重疊的條目 |

建議先做 A 與 B：最直接對應「減少垃圾產出」，改的檔案目前沒有別的工作在動。D 影響最大，但 `verify.md` 正由架構文件 SVG 那條線修改，要排在它合併之後。

### 不收

| 內容 | 理由 |
|---|---|
| 24 條原則整套 | 多數已有，整套搬入會多一份重複來源 |
| `poteto-mode` 入口 | 和 `using-taskmaster` 搶同一個位置 |
| 多模型互評（`arena`、`swarm`） | 成本高，而且需要多家廠商的模型 |
| 能不問就不問 | 與模板的確認設計相反 |
| 獨立的註解審查 agent | A 已涵蓋，不必多一個 agent |
| 形式驗證、自動合併、Slack 自動化 | 對一般專案太重；演講本身也把自動化排在最後 |
| 為每個專案產生完整驗證 skill | 先看 D 夠不夠用，不夠再做 |

## 第 5 題：怎麼證明有效

沿用 `.claude/tests/skill-compliance/` 的做法，但比較的是「改前」與「改後」兩個版本。

- 在 repo 外建兩份相同的小專案，只有 `.claude/` 不同；移除測試目錄，避免受測者看到題目說明。
- 同一題各跑 3 次。因為模型輸出有隨機性，只跑一次不能下結論。
- 題目一：一份事先埋好多餘程式碼與一個真 bug 的 diff。計分：多餘項目被點名幾項、真 bug 有沒有抓到、CRITICAL／HIGH 附證據的比例。
- 題目二（對照）：一份乾淨的 diff。計分：誤報幾項、有沒有把必要的邊界測試當成多餘。
- **門檻在跑之前寫進計畫**，跑完不改。改後沒有比較好，就不合併那一項。
- 已知限制：`claude -p` 模式不能寫 `.claude/**`、不能跑 Bash，所以 D 需要另外設計驗證方式。
- 新題目編號從 15 開始；14 已被架構文件 SVG 的計畫預定。

## 和三條並行工作的重疊（2026-12-28 查）

| 工作 | 會改的檔案 | 與本次重疊 |
|---|---|---|
| 權限調整（主 checkout，`feat/project-boundary-gate`） | `hooks/**`、`settings.json`、`guides/WORKFLOW.md`、`KNOWN-GAPS.md`、`README.md`、`plans/INDEX.md` | `plans/INDEX.md` |
| CI 修復（`claude/fix-ci-windows-failures-0f878c`） | `hooks/tests/run-tests.sh`、`overview*`、`copy-template.sh` | 無 |
| 架構文件 SVG（`claude/doc-diagram-svg-f0b0e7`） | `commands/verify.md`、`agents/architect.md`、`tests/skill-compliance/README.md`、`skills/INDEX.md` 等 | `commands/verify.md`、`tests/skill-compliance/README.md` |

## 沒有逐份讀的 pstack 內容

`automations/benny/**`、`setup-pstack`、`poteto-help`、`statechart`、兩個 formal-verification skill、`automate-me`、`teach`、`recall`、`ketchup*`、`make-bot-ui`、`technical-writing`、`typescript-best-practices`、部分 playbook（autopilot、babysit、hillclimb、效能與 trace 調查、session 接手與暫停、worktree 清理、視覺比對、authoring-a-skill）、`docs/` 導覽的 01–04 與 06–09；`architect` 與 `how` 只讀到一部分。上面的判斷不依賴這些檔案。
