# 執行帳本 — plan: .claude/taskmaster-data/plans/adhoc-2026-12-08-attention-raise-window.md

- 2026-12-09 執行方式：使用者選「每階段派實作 agent」（階段 3–5）
- 2026-12-09 階段 1、2 由主模型在本帳本建立前完成；階段 2 commit=4cba90a，原版複製 commit=e0d77b6

## 階段 3: 擴充套件改名、通知分類與設定
- 2026-12-09 10:46 派工 implementer（sonnet）｜BASE=e0d77b6
- 2026-12-09 回報 DONE_WITH_CONCERNS｜commit=2466c58｜產出 src/classify.ts、test/*.test.mjs、package.json、extension.ts、notifier.ts、settings.ts、README.md、run-tests.sh
- 2026-12-09 Ruling: 接受 `node --experimental-transform-types --test` — Node 24 type stripping 不支援原版 osc-parser.ts 的建構子參數屬性，改寫原版只為了測試不划算 — 若之後 Node 移除這個旗標，測試指令要改（只影響開發者，不影響使用者安裝的 vsix）
- 2026-12-09 Ruling: `--dry-run` 選到 attention-notify＋「全體 hooks — 語法與健壯性」兩節算符合驗收「不是整套」 — 選節機制本來就這樣比對，改 hook 檔也同結果 — 無代價
- 2026-12-09 規格合規（主模型）：package.json 身分、11 個 claudeAttention.* 鍵、2 個指令、raiseWindow 兩設定、classify 三函式皆符合驗收
- 2026-12-09 10:50 審查通過（規格 ✅ 品質 ✅，code-quality-specialist PASS，MEDIUM 1／LOW 3 帶進階段 4、5）｜範圍=e0d77b6..2466c58｜報告=.claude/context/quality/code-quality-specialist-2026-12-09-1050.md
- 2026-12-09 10:50 階段完成 → plan 標 ✅，current_phase=4｜摘要=擴充套件改名、加分類與拉視窗設定｜測試=15/15
- 2026-12-09 10:51 Ruling: 階段 4 改寫成只用 B＋對不到唯一視窗時退回 A，標題比對放在 PowerShell 一次做完（不拆成 TS 的 pickWindow）— 拆成兩次 PowerShell 會多一次約 2 秒的啟動，用 stdin 往返又多一層複雜度 — 代價是比對邏輯在 VM 上無法單元測試，只能靠靜態斷言與階段 6 實機

## 階段 4: 拉視窗（Windows）
- 2026-12-09 10:52 派工 implementer（sonnet）｜BASE=2466c58
- 2026-12-09 回報 DONE_WITH_CONCERNS｜commit=5ad3708｜產出 media/raise-window.ps1、src/raise-windows.ts、test/raise-windows.test.mjs、src/extension.ts、src/terminal-focus.ts、package.json、run-tests.sh｜npm test 29/0、attention-notify 88/0
- 2026-12-09 Ruling: `/raise` URI handler 用 console.info 記錄、不寫 Output 頻道 — deep link 只是退路，記錄位置不影響行為，為此把 log 傳進 terminal-focus.ts 不划算 — 代價是使用者排錯時要看「擴充套件主機」log 才看得到
- 2026-12-09 規格合規（主模型）：ps1 用 pid 過濾、整段相等比對、plain→Alt、最後一行 JSON；raise-windows.ts 四個函式與驗收一致；extension.ts 接線與 testRaise 符合
- 2026-12-09 10:57 審查 R1：code-quality-specialist PASS（無 CRITICAL/HIGH）｜報告=.claude/context/quality/code-quality-specialist-2026-12-09-1057.md
- 2026-12-09 10:57 Ruling: 三個 MEDIUM＋powershell.exe 完整路徑一起修，修完不重審（主模型自己讀 diff）— 都是幾行的改動，而 error 不退回 deep link 會讓公司電腦上的功能完全失效、並行兩次會合成兩次 Alt — 代價是多一輪派工
- 2026-12-09 11:00 修復 R1 完成｜commit=72881ff｜npm test 36/0；主模型讀 diff 確認四項都對（error 欄位、失敗退回 deep link、in-flight 去重、powershell.exe 完整路徑）
- 2026-12-09 11:00 審查通過（規格 ✅ 品質 ✅）｜範圍=2466c58..72881ff
- 2026-12-09 11:00 階段完成 → plan 標 ✅，current_phase=5｜摘要=Windows 拉視窗：ps1、raise 模組、接線、testRaise｜測試=36/36
- 2026-12-09 11:00 Ruling: 原版的 .github/、AGENTS.md 刪除，CHANGELOG 只留本版 — 上游發佈流程與給 AI 的說明在本 repo 不適用、留著會誤導 — 代價是要看上游歷史得去上游 repo（README 有連結）

## 階段 5: 打包、不複製到新專案、文件
- 2026-12-09 11:00 派工 implementer（sonnet）｜BASE=72881ff
- 2026-12-09 11:03 回報 DONE_WITH_CONCERNS｜commit=710306f｜npm test 36/0、copy-template 相關 3 節 95/0、attention-notify 0 失敗、check-counts exit 0｜主模型補 commit=2505615 改 README 的 macOS／Linux 理由（照計畫「發現與決策」）
- 2026-12-09 11:04 規格合規（主模型）：vsix 內有 package.json／LICENSE.txt／media/raise-window.ps1、無 test/；id=claude-gundam.vscode-claude-attention、extensionKind ["ui"]；binary set；copy-template sh＋ps1 都排 tools；WORKFLOW 關鍵字齊、舊句已刪
- 2026-12-09 11:05 審查 R1：code-quality-specialist PASS｜MEDIUM vsix 內文件過時、LOW hooks/README 一句｜報告=.claude/context/quality/code-quality-specialist-2026-12-09-1105.md
- 2026-12-09 11:05 修復（主模型）：重打包 vsix（readme／changelog 與原始碼一致）、README 重打包規則補 README／CHANGELOG、hooks/README 改一句；npm test 36/0
- 2026-12-09 11:05 審查通過（規格 ✅ 品質 ✅）｜範圍=72881ff..1f8a19b
- 2026-12-09 11:05 階段完成 → plan 標 ✅，current_phase=6｜摘要=vsix 進版控、新專案不帶 tools/、文件補齊｜測試=36/36

## 階段 6: 實機驗收（使用者本人）
- 2026-12-09 11:34 使用者實機兩輪全部通過 → plan 標 ✅｜摘要=Windows 實機：三種事件拉視窗與開關都正常｜測試=使用者確認
