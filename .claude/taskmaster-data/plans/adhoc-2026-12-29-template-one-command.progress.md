# 執行帳本 — plan: .claude/taskmaster-data/plans/adhoc-2026-12-29-template-one-command.md

- 2026-12-29 Ruling: 逐階段派 implementer，階段 2 與 5 用 worktree 平行 — 使用者要求能同步做的先做、可平行的一起開發 — 錯了只是多花合併時間
- 2026-12-29 Ruling: 階段 6 前停下等地圖合併 — 兩邊改同樣 5 個檔 — 提早做會產生大量衝突

## 階段 1: 取得最新版與路徑檢查
- 2026-12-29 16:37 派工 implementer（sonnet）｜BASE=bf9c142
- 2026-12-29 16:44 回報 DONE_WITH_CONCERNS｜commit=e114eaf,6d07e22｜產出 scripts/gd.sh, scripts/gd.test.sh, template-ci.yml
- 2026-12-29 16:44 規格核對（主模型）：驗收全有測試；修正安裝提醒在舊分支不能照抄｜commit=e541f97
- 2026-12-29 16:44 Ruling: engine 測試獨立成 scripts/gd-engine.test.sh — 避免階段 2 與階段 1 的審查修正撞同一檔 — 錯了只是多一個檔
- 2026-12-29 16:56 審查 R1（品質）：HIGH 2、MEDIUM 3、LOW 2、CUT 2｜報告 context/quality/code-quality-specialist-2026-12-29-1654.md
- 2026-12-29 16:56 修復 R1＋清理 CUT 2 項完成｜commit=dfa1bb3｜測試 76/76，主模型讀 diff 複核
- 2026-12-29 16:56 Ruling: HTTPS 連線階段只印提示、不做計時中斷 — macOS 沒有 timeout，硬限時會砍掉慢但正常的第一次抓取 — 連線卡住時要使用者自己按 Ctrl-C
- 2026-12-29 16:56 Ruling: `--offline` 改成完全不連線 — 提示叫人改用它，它就不能再卡在連線 — 想「先試抓、失敗才用本機」的自動化要自己重試一次
- 2026-12-29 16:56 記為技術債：只對 gd.sh 送 TERM 時會等 engine 跑完（LOW）
- 2026-12-29 16:56 審查通過（規格 ✅ 品質 ✅）｜範圍=bf9c142..dfa1bb3
- 2026-12-29 16:56 階段完成｜摘要=gd 入口：抓最新版、檢查目標路徑｜測試=76/76

## 階段 2: 逐檔判斷與預覽
- 2026-12-29 16:44 派工 implementer（opus，worktree 隔離）｜BASE=下一個 docs commit
- 2026-12-29 17:00 回報 DONE_WITH_CONCERNS｜commit=68a8389（BASE=a7ab800），合併=a5b6535｜測試 67 過、1 略過｜規格核對（主模型）✅
- 2026-12-29 17:00 Ruling: 規格沒寫的保守做法全部接受（不認得的紀錄格式就停下、blocked 保留舊紀錄、紀錄有兩種編號就不動） — 都只會多保留 — 錯了使用者要多手動處理幾個檔
- 2026-12-29 17:00 Ruling: 階段 2 審查與階段 3 實作同時進行，審查發現轉給階段 3 的實作者 — 主模型讀過沒看到結構問題 — 若審查要求大改，階段 3 要跟著改
- 2026-12-29 17:04 審查 R1（品質）：HIGH 0、MEDIUM 3、LOW 4、CUT 1｜報告 context/quality/code-quality-specialist-2026-12-29-1704-gd-phase2.md
- 2026-12-29 17:04 Ruling: 有紀錄時，不在紀錄也不在新版的檔不刪 — 使用者說專案自己放的要保留 — 第一次沒清掉的舊檔之後不會自動清
- 2026-12-29 17:04 M1～M3、L1～L3、CUT 轉給階段 3 的實作者一起改（同一支檔）；L4（只改檔名大小寫）記為技術債，模板歷史沒有這種改名
- 2026-12-29 17:22 修復 R1 完成｜commit=ba6b1b4（在階段 3 的分支上）
- 2026-12-29 17:22 審查通過（規格 ✅ 品質 ✅）｜範圍=a7ab800..ba6b1b4
- 2026-12-29 17:22 階段完成｜摘要=逐檔判斷要更新、保留還是清掉｜測試=67/67（略過 1）

## 階段 3: 寫入、備份、版本紀錄
- 2026-12-29 17:00 派工 implementer（opus，worktree 隔離）｜BASE=下一個 docs commit
- 2026-12-29 17:22 回報 DONE_WITH_CONCERNS｜commit=673d713，合併=9a6250c｜測試 152 過、1 略過｜規格核對（主模型）✅｜送審品質
- 2026-12-29 17:22 Ruling: 只有 commit 不同、檔案都一樣時不改 template.lock — 計畫要求第二次執行紀錄不變 — 紀錄的 commit 可能比實際舊，判斷不受影響
- 2026-12-29 17:22 Ruling: 查不到專案裝的版本時，--yes 也不能略過確認 — 可能裝回舊版 — 自動化要先更新那台電腦的模板
- 2026-12-29 17:22 Ruling: --take 不改紀錄的 commit 行 — 其他檔還是舊版 — 無
- 2026-12-29 17:22 記為技術債：kill -9 會留下 .claude-backups/<時間>/stage/；內容已是新版但缺執行權限的檔不補權限
- 2026-12-29 17:36 審查 R1：CRITICAL 0、HIGH 0、MEDIUM 3、LOW 5、CUT 0｜範圍=ba6b1b4..673d713｜context/quality/code-quality-specialist-2026-12-29-1735-gd-phase3.md
- 2026-12-29 17:36 Ruling: M1～M3、L1～L5 全部修，交給階段 4 的實作者用獨立 commit 做 — 它正在改同一支 gd-engine.sh，分兩邊改會衝突 — 階段 3 要等階段 4 合併才能標完成
- 2026-12-29 17:50 修復 R1 完成｜commit=33560a1，合併=cc61baa｜M1～M3、L1、L2、L4、L5 已改
- 2026-12-29 17:50 Ruling: L3（中斷時新增、下一版又移除的檔）不改 — 只靠內容相符會刪掉使用者從備份放回的檔 — 代價是多留一個檔
- 2026-12-29 17:50 記為技術債：檢查完到搬檔之間仍有極短空檔（同一批最多 100 檔）；用保留舊時間的方式換檔認不出來
- 2026-12-29 18:03 審查通過（規格 ✅ 品質 ✅）｜範圍=ba6b1b4..13038ef
- 2026-12-29 18:03 階段完成｜摘要=確認後備份、寫入、清舊檔並記錄版本｜測試=165/165（略過 1）

## 階段 4: 根目錄的補充
- 2026-12-29 17:22 派工 implementer（opus，worktree 隔離）｜BASE=下一個 docs commit
- 2026-12-29 17:22 Ruling: 測試獨立成 scripts/gd-extras.test.sh — 可以跟其他三份平行跑 — 多一個檔
- 2026-12-29 17:50 回報 DONE_WITH_CONCERNS｜commit=beaa022，合併=cc61baa｜測試 65 過｜規格核對（主模型）✅
- 2026-12-29 17:50 主模型補 gd.sh 照貼指令的引號（13038ef，先紅後綠，gd.test 76/76）
- 2026-12-29 17:50 記為技術債：刪掉 .vscode/settings.json 後下次會再建立；docs 子資料夾有同名舊檔時連結也會被換
- 2026-12-29 17:50 派工 code-quality-specialist（opus、隔離）審階段 4 與階段 3 修正｜範圍=673d713..13038ef
- 2026-12-29 17:54 審查 R1：CRITICAL 0、HIGH 0、MEDIUM 1、LOW 6、CUT 0；階段 3 修正複審通過｜範圍=673d713..13038ef｜context/quality/code-quality-specialist-2026-12-29-1755-gd-phase4.md
- 2026-12-29 17:54 Ruling: 7 項全修，L1 改成每批搬檔前直接比內容、拿掉時間記號 — 比看修改時間可靠也更簡單 — 若變慢太多就維持原樣並記為限制
- 2026-12-29 18:03 修復 R1 完成｜commit=b991448，合併=ccac13b｜7 項全改；L1 採用逐批比內容（更新約 1.58 → 1.92 秒）｜主模型讀 diff 複核
- 2026-12-29 18:03 真實模板實跑：新裝 412 檔、60 個合併前的舊專案更新、第二次「已是最新」、金鑰檔與自己的 agent 不變
- 2026-12-29 18:03 審查通過（規格 ✅ 品質 ✅）｜範圍=673d713..b991448
- 2026-12-29 18:03 階段完成｜摘要=補 .gitignore、.vscode 設定、docs 改名｜測試=73/73
- 2026-12-29 18:03 暫停：階段 6 起等 feat/overview-elk-layout 合併進 main、本分支併入最新 main 後才做（使用者會通知）

## 階段 5: 每台電腦安裝一次
- 2026-12-29 16:44 派工 implementer（sonnet，worktree 隔離）｜BASE=下一個 docs commit
- 2026-12-29 16:54 階段 5 回報 DONE_WITH_CONCERNS｜commit=774bab0（分支 worktree-agent-a9965e93c099253d3，BASE=a7ab800）｜測試 67/67｜送審：品質＋安全
- 2026-12-29 16:54 Ruling: 更換金鑰時讀電腦層級設定裡那一項 — 使用者選「更換」才發生，只留在記憶體，用來保留其他欄位與失敗還原 — 不接受的話要改成只能移除重設
- 2026-12-29 16:54 Ruling: firecrawl 略過金鑰仍新增 — 官方說明可免金鑰啟動、功能較少 — 錯了只是多一個功能受限的項目
- 2026-12-29 17:00 審查 R1：安全 HIGH 1、MEDIUM 4、LOW 10；品質 HIGH 0、MEDIUM 6、LOW 6、CUT 3｜報告 context/security/…-1657-gd-phase5.md、context/quality/…-1657-gd-phase5.md
- 2026-12-29 17:00 Ruling: 除了 HIGH，也修金鑰、來源不明指令與幾行就能改的項目 — 這支會動整台電腦的設定，不留到之後 — 多花一輪時間
- 2026-12-29 17:13 修復 R1＋清理 CUT 3 項完成｜commit=2a9dc84，合併=c486ff6｜主模型讀 diff 複核（安全 HIGH 1、MEDIUM 4 與品質 MEDIUM 6 都已處理）
- 2026-12-29 17:13 記為技術債：gd.cmd 收到含已定義變數名稱（如 %OS%）的路徑可能被 cmd 展開；斷電時更換金鑰可能遺失該項；共用電腦的 /tmp/.mcp.json 會誤判已設定
- 2026-12-29 17:13 待 CI：PowerShell 執行 gd.cmd、macOS bash 3.2
- 2026-12-29 17:13 審查通過（規格 ✅ 品質 ✅ 安全 ✅）｜範圍=a7ab800..2a9dc84
- 2026-12-29 17:13 階段完成｜摘要=gd --setup：安裝 gd、設定三個 MCP｜測試=101/101（略過 1）

## 階段 6: 換掉舊腳本
- 2026-12-30 10:31 使用者通知地圖已合併；併入 origin/main（37003fb）＝5a8d282，沒有衝突｜快檢：gd 四份 415 過（略過 2）、check-counts 732 項一致
- 2026-12-30 10:31 Ruling: 拆兩份同時做 — 程式／測試／CI 派 implementer（opus、worktree 隔離），說明文字由主模型改，檔案不重疊 — 兩邊說法不一致時合併後要對一次
- 2026-12-30 10:31 Ruling: 測試不用 `GD_REF=HEAD`，改傳目前 checkout 的 commit 編號 — gd 以主 checkout 為準，在 worktree 裡 HEAD 會指到別的分支 — 沒有代價
- 2026-12-30 10:31 Ruling: 保留 CI 的 PowerShell 語法 job — `tools/…/raise-window.ps1` 還在 — 沒有代價
- 2026-12-30 10:31 Ruling: 模板 `.gitignore` 列了三個短命狀態檔的檢查移到 gd-extras.test.sh — 刪舊案例會少掉這項驗證 — 多一個案例
- 2026-12-30 10:31 派工 implementer（opus，worktree 隔離）｜BASE=下一個 docs commit
- 2026-12-30 10:45 回報 DONE_WITH_CONCERNS｜commit=d388257，合併=b9cc48d｜說明文字（主模型）=61d374e｜舊案例逐條對照，仍適用的都有 gd 案例
- 2026-12-30 10:45 合併後快檢：gd 83、gd-engine 165（略過 1）、gd-extras 74、gd-setup 101（略過 1）、sync-ui-sources 62、hook 三節 90，失敗 0；check-counts 732 項一致
- 2026-12-30 10:45 觀察：gd.test 的 Ctrl-C 案例在背景跑曾紅過兩次（實作者回報），前景都過；CI 是前景跑，不改

## 階段 7: 移除 .mcp.json 範本
- 2026-12-30 10:45 主模型實作｜commit=5fcbca7、4c99c7a｜範本只有占位文字，沒有真的金鑰
- 2026-12-30 10:45 派工 code-quality-specialist（opus、隔離）審階段 6、7｜範圍=a537772..4c99c7a
- 2026-12-30 10:46 審查 R1：CRITICAL 0、HIGH 0、MEDIUM 5、LOW 3、CUT 3｜context/quality/code-quality-specialist-2026-12-30-1050-gd-phase6-7.md
- 2026-12-30 10:50 修復 R1＋清理 CUT 3 項完成｜commit=b00241c（主模型）｜gd 裝的檔改用安裝當下時間（先紅後綠），否則更新後地圖可能停在舊畫面；README 補舊 clone 的安裝指令與 Windows 路徑引號
- 2026-12-30 10:50 相關測試：gd 83、gd-engine 166（略過 1）、gd-extras 74、gd-setup 101（略過 1）、sync-ui-sources 62、hook 兩節 39，失敗 0
- 2026-12-30 10:50 審查通過（規格 ✅ 品質 ✅）｜範圍=a537772..b00241c
- 2026-12-30 10:50 階段完成（階段 6、7）｜摘要=移除四支舊腳本與 MCP 範本，改用 gd｜測試=486/486（略過 2）

## 階段 8: 實測與整套驗證
- 2026-12-30 10:50 hook 整套開跑（切 6 份平行，機器空閒、沒有別的 session 在跑）
- 2026-12-30 10:51 hook 整套完成：62 節、2056 過、0 失敗，約 1.5 分鐘｜這台沒有 Chrome 與 PowerShell，畫面測試略過、不計入
- 2026-12-30 11:00 Ruling: 文件案例數寫 2177 — main 的 CI 計數檢查通過，證明 Ubuntu 實跑 2215；移除 41（含 5 個 ps1）、新增 3 — 推算值，若 CI 實跑不同，計數檢查會紅，再照實際改
- 2026-12-30 11:00 CI 的沙箱實跑四段在本機跑過，全過
- 2026-12-30 10:59 使用者同意後推上 GitHub、開 PR #3（合併前要再問一次）
- 2026-12-30 11:10 CI 第一輪：計數檢查通過（2177 正確）；macOS 的 gd 測試紅｜原因：bash 3.2 把 `$NAME（` 的中文首位元組當成變數名稱，`gd --setup` 會中止；另有測試的 tr／grep 沒設 LC_ALL=C
- 2026-12-30 11:10 修正：25 處改 `${NAME}`，gd.test 第 12 組加靜態檢查（先紅後綠），Linux 也抓得到｜gd 84、gd-engine 166、gd-extras 74、gd-setup 101，失敗 0
- 2026-12-30 11:25 CI 第一輪 Windows 的 gd 測試紅，三個原因：(1) Git Bash 不轉換含單引號或方括號的路徑參數，`git -C` 找不到模板 → 改成先 cd；(2) `MSYS_NO_PATHCONV` 連環境變數也不轉，claude 會讀錯設定位置 → 只留 `MSYS2_ARG_CONV_EXCL`；(3) gawk 讀檔吃掉 CR，改 docs/ 連結時整份 CRLF 變 LF → `BINMODE=3`
- 2026-12-30 11:25 新增 3 個 Linux 也跑得到的檢查（先紅後綠）｜gd 85、gd-engine 166、gd-extras 74、gd-setup 103，失敗 0
- 2026-12-30 CI 第二輪（be99e6b）全部通過，含 macOS 與 Windows 的 gd 測試；階段 8 剩真實專案試更新（等使用者給路徑），之後再問是否合併
- 2026-12-30 真實專案試更新（複本，6243 個檔，不含機密與客戶資料，試完已刪）：預覽 1.6 秒、更新 3.1 秒、重跑 2.4 秒且「已是最新」｜新增 12、更新 34、刪除 53、兩邊都改 1（保留專案的）
- 2026-12-30 另寫腳本獨立核對（不用 gd 的判斷）：刪與更新的 87 個檔都是模板的舊版內容、都有備份、`.claude/` 以外沒動；照結尾指令還原後與更新前相同，只多出這次新增的檔；settings.json 接的 hook 都在且語法正確；原專案的 git 狀態不變
- 2026-12-30 階段 8 完成｜摘要=三個平台 CI 與真實專案試更新都通過｜測試=428/428（略過 2）；合併要再問使用者
