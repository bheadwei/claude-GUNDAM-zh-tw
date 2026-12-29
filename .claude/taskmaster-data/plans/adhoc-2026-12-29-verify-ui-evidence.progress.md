# 執行帳本 — plan: .claude/taskmaster-data/plans/adhoc-2026-12-29-verify-ui-evidence.md

- 2026-12-29 15:05 使用者同意與專案地圖計畫同時開工；逐階段派 implementer，與地圖線平行（檔案不重疊）
- 2026-12-29 15:05 環境：本 session 有 Playwright MCP，但開頁失敗（找不到 /opt/google/chrome/chrome）；機器上有 Puppeteer 的 Chrome 158，headless 截圖可用

## 階段 1: 截圖程序收成一份
- 2026-12-29 15:05 派工 implementer（sonnet）｜BASE=3567f9f
- 2026-12-29 15:08 回報 DONE_WITH_CONCERNS｜commit=c0fa944｜產出 browser-check.md、ui-builder.md、effects.md、e2e-testing/SKILL.md
- 2026-12-29 15:08 Ruling: 「只開網址截圖」保留臨時 CLI 退路，點擊填表只用專案已裝的套件 — 這是 ui-builder 原有規則，刪掉會讓它在沒有 MCP 的專案截不了圖 — 若錯，代價是 npx 會暫時下載套件
- 2026-12-29 15:12 審查 R1：非 Node 專案會被要求選套件管理器、畫面開不了（HIGH ✗）；2 個 MEDIUM、數個 LOW、2 個 CUT
- 2026-12-29 15:12 修復 R1 完成（主模型）｜commit=259d1b6｜MEDIUM、LOW、CUT 一併處理｜腳本改後以 Chrome 實跑：結果在首屏外也截得到
- 2026-12-29 15:12 階段完成｜摘要=操作與截圖程序收成一份｜測試=729/729（R1 複審併入階段 2 審查）

## 階段 2: 接到 /verify 與 /pr
- 2026-12-29 15:12 派工 implementer（sonnet）｜BASE=259d1b6
- 2026-12-29 15:17 回報 DONE_WITH_CONCERNS｜commit=f2837c7｜產出 verify.md、pr.md
- 2026-12-29 15:17 審查通過（規格 ✅ 品質 ✅，階段 1 HIGH 複審 ✅）｜範圍=3567f9f..18b97ac｜MEDIUM 1、LOW 2 已由主模型修掉（18b97ac）
- 2026-12-29 15:17 Ruling: 拿掉實作者加的 PENDING 狀態，待確認的收尾規則移到共用步驟 — 新狀態只涵蓋畫面類，且輸出範本不認得 — 若錯，subagent 的未完成結果要靠文字辨認
- 2026-12-29 15:17 階段完成｜摘要=/verify 與 /pr 接上畫面驗收｜測試=729/729

## 階段 3: 實測
- 2026-12-29 15:17 測試專案建好（主模型）｜弄壞版兩處以瀏覽器確認壞了，單元測試 3/3 全過｜Puppeteer 25.19.0 對上已裝的 Chrome，沒有下載瀏覽器
- 2026-12-29 15:17 派工 4 次實跑（sonnet）：改前對照 app-2、無工具 app-1、走腳本 app-1、走腳本 app-2｜無關程式在 port 4399
- 2026-12-29 15:20 第一輪：無工具 app-1 → 測試 1／實際 0／待確認 2，符合；腳本 app-2 → FAIL 且 U1、U2 都抓到，符合；腳本 app-1 → 1／2／0 三條都過，但整體因覆蓋率 FAIL
- 2026-12-29 15:20 Ruling: 改 testing-standards 一處文字（畫面類驗收不要求另有自動測試）並補測試專案的伺服器測試 — 規則互相矛盾，加上測試專案本身缺測試 — 若錯，畫面檔裡的邏輯可能少測（已註明計算與判斷照算）
- 2026-12-29 15:20 重跑（順序 4 改走腳本）：app-1 → PASS，1／2／0；app-2 → FAIL，U1、U2 都抓到｜每次約 45–65 秒｜8 張圖主模型看過、與報告相符；無殘留程序、git status 乾淨、port 4399 的無關程式仍在
- 2026-12-29 15:20 MCP 路徑沒有實測：這台的 Playwright MCP 找不到 Chrome，要改 .mcp.json
- 2026-12-29 15:21 對照組（verify.md 與 620a949 相同，app-2）→ 也是 FAIL、U1 與 U2 都抓到，1／2／0｜差別：每條只有操作後 1 張圖、沒有操作前；截圖與腳本留在 taskmaster-data/verify-shots，git status 不乾淨｜只跑 1 次，不能據此說改後「更抓得到」
- 2026-12-29 15:21 測試用伺服器（port 4399）已關
- 2026-12-29 15:21 派工 code-quality-specialist（sonnet、隔離）審階段 3｜BASE=32704fb
- 2026-12-29 15:35 審查 R1：HIGH 3（例外範圍過寬、與關鍵流程 E2E 衝突、其他檔未同步）、MEDIUM 1、LOW 1 → 全部修正（6f867c8）
- 2026-12-29 15:35 收窄後重跑 app-1 → PASS，1／2／0，4 張圖主模型看過，無殘留
- 2026-12-29 15:35 審查 R2 通過（規格 ✅ 品質 ✅）｜範圍=32704fb..2677b4a｜plan-format 漏網一處已補（2677b4a）
- 2026-12-29 15:35 階段完成｜摘要=實測流程走得通，修掉測試規則矛盾｜測試=check-counts 729 項一致；--changed 不需跑 hook 測試
