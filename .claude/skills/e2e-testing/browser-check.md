# 瀏覽器操作與截圖（`e2e-testing` 附屬檔）

開瀏覽器看畫面、操作、留截圖的唯一來源。截哪些寬度、幾張、怎麼判定，由呼叫端決定。
工具名與參數查證於 2026-12-29（Playwright、Playwright MCP、Puppeteer 官方文件）；標「原始碼」的是讀 `@playwright/mcp` 0.0.88 得知，官方文件未載。

## 1. 截圖目錄

- 用**絕對路徑**：`<repo 根>/.claude/tmp/ui-screenshots/<YYYY-MM-DD-HHMM>/`
  （`git rev-parse --show-toplevel` 取 repo 根；在 worktree 裡就是那個 worktree）。`/verify` 的目錄名尾端加 `-verify`
- 建目錄時同時寫一份內容只有 `*` 的 `.gitignore` 進去——截圖不准進使用者的版控，
  不要指望使用者的根目錄 `.gitignore` 剛好有排除
- 不自動刪。`-verify` 目錄超過 10 個時印一行提醒

## 2. 啟動頁面

- 有 dev server → 照 README「本機執行」的指令背景啟動，從輸出取網址。README 沒寫、而專案有 `package.json` →
  讀 `.claude/taskmaster-data/package-manager.json`，用它的「啟動開發」指令
  （對照表在 `.claude/skills/node-package-manager/SKILL.md`）
- 純靜態 HTML → Playwright MCP 預設**擋 `file://`**，要先起一個靜態伺服器
  （同一張對照表的「執行 CLI（臨時）」那一欄）
- 要用到對照表、但 `package-manager.json` 不存在 → **不要自己挑套件管理器**。能問使用者的跑 `/pm-choose`；
  不能問的不要跑，記「未驗證：專案沒選套件管理器，需先跑 `/pm-choose`」
- 啟動前先看 port 有沒有人用（`curl -s -o /dev/null -w '%{http_code}' http://localhost:<port>`，`000` 才是沒人）。
  被占就換 port，**不關別人的程式**；多條線的分配方式見 `worktree-orchestration`「共用的執行資源」
- 啟動後確認開到的是自己的頁面：網址取自自己啟動的程序輸出、該程序還活著、頁面內容是本專案的

## 3. 工具順序

| 要做什麼 | 依序用第一個能用的 |
|---|---|
| 只開網址截圖 | Playwright MCP → CLI |
| 要點擊、填表 | Playwright MCP → 專案已裝的 Playwright／Puppeteer 寫一次性腳本 → 交給使用者確認並寫原因 |

不替使用者安裝套件或下載瀏覽器。工具報瀏覽器沒裝 → 換下一個；都不行就記「未驗證」並附它提示的安裝指令。

### Playwright MCP

工具名是 `mcp__<server 名稱>__browser_*`：

| 做什麼 | 工具（主要參數） |
|---|---|
| 開頁、視窗大小 | `browser_navigate`（`url`）、`browser_resize`（`width`、`height`） |
| 找元素、讀頁面 | `browser_snapshot`、`browser_evaluate`（`function`） |
| 點擊、輸入 | `browser_click`（`target`）、`browser_type`（`target`、`text`、`submit`）、`browser_fill_form`（`fields`）、`browser_press_key`（`key`） |
| 等結果 | `browser_wait_for`（`text`／`textGone`／`time` 秒） |
| 截圖 | `browser_take_screenshot`（`filename`、`fullPage`） |
| console | `browser_console_messages`（`level: "error"`、`all`） |
| 收尾 | `browser_close` |

- **每次截圖都給絕對路徑的 `filename`**：相對檔名是對「workspace root」（主 session 的專案目錄）解析，
  不是對你的工作目錄；沒給檔名時則存進它自己的輸出目錄（常見是 `.playwright-mcp/`）
- 路徑在 workspace root 與輸出目錄之外會被拒（`outside allowed roots`，原始碼）→ 改走下一個工具
- console：`console.error` 與資源載入失敗的行以 `[ERROR]` 開頭；沒有 `[類型]` 開頭、內容是錯誤訊息或 stack 的是未捕捉例外（原始碼）
- 瀏覽器路徑由 MCP 設定的 `--executable-path`（或 `PLAYWRIGHT_MCP_EXECUTABLE_PATH`）指定。
  找不到瀏覽器時可以告訴使用者這個參數，不要自己改電腦層級的 MCP 設定或 `.mcp.json`
- 預設的持久設定檔同時只能給一個瀏覽器用，同一專案的兩個 session 會衝突（要分開用 `--isolated` 或不同的 `--user-data-dir`）。
  報設定檔被占用 → 換下一個工具，不要關別人的瀏覽器

### CLI（只能開網址截圖，不能點擊、讀不到 console）

指令用 `package-manager.json` 的「執行 CLI（臨時）」那一欄（npm 是 `npx`，pnpm 是 `pnpm dlx`，bun 是 `bunx`；**不可自選**）。
專案已裝 `playwright`／`@playwright/test` 時改用專案裡那一份。

```bash
<臨時 CLI> playwright screenshot --viewport-size="<寬>, <高>" <網址> <絕對路徑>/<檔名>.png   # 整頁加 --full-page
```

### 一次性腳本

腳本放截圖目錄（`<截圖目錄>/check.cjs`），不留在專案裡。套件裝在子目錄時用 `NODE_PATH=<該處>/node_modules node <腳本>`。

```js
const { chromium } = require('playwright') // 只裝了 @playwright/test 就改 require 它
const dir = __dirname

;(async () => {
  const browser = await chromium.launch()
  try {
    const page = await browser.newPage()
    const uncaught = [], errors = []
    page.on('pageerror', e => uncaught.push(String(e)))
    page.on('console', m => m.type() === 'error' && errors.push(m.text()))
    await page.goto('<網址>')
    await page.screenshot({ path: `${dir}/<名稱>-before.png` })
    const seen = [uncaught.length, errors.length]
    await page.locator('<輸入框>').fill('<值>')
    await page.locator('<按鈕>').click()
    const result = page.locator('<結果>')
    await result.waitFor()
      .then(() => result.scrollIntoViewIfNeeded())
      .catch(e => console.log('沒等到結果：', e.message))
    console.log(await page.locator('body').innerText(), page.url())
    await page.screenshot({ path: `${dir}/<名稱>-after.png` })
    console.log({ uncaught: uncaught.slice(seen[0]), errors: errors.slice(seen[1]) })
  } finally {
    await browser.close()
  }
})()
```

只有 Puppeteer 時改這幾處：`require('puppeteer')` 的 `puppeteer.launch()`；
等結果用 `page.waitForSelector('<結果>', { visible: true })`，捲動用拿到的元素呼叫 `scrollIntoView()`；
讀內容用 `page.evaluate(() => document.body.innerText)`。

## 4. 操作

1. **截前**：開到起點頁，截一張；記下目前已有的 console 錯誤
2. **操作**：照要驗的情況點擊、輸入
3. **等結果出現**：等特定文字或元素，不用固定秒數。等不到也往下做，那就是結果
4. **讀內容**：讀出文字、網址、狀態，不從圖上猜字。等的東西操作前就在頁面上 → 改比對操作前後的內容差異
5. **截後**：先把結果捲進視窗，再截一張，比對 console 多了哪些錯誤（MCP 用 `all: true` 前後各讀一次，換頁才不會漏）

前後兩張只截可視範圍。截完用 `Read` 打開看（呼叫端有訂上限就照上限）。

找不到要點擊或輸入的元素 → 先看頁面內容，選擇器寫錯就改了重跑；頁面上真的沒有那個元素，才算結果不符。
頁面開不了 → 記「未驗證」並寫原因，不算通過。

## 5. 收尾

關掉**自己啟動的** dev server／靜態伺服器與瀏覽器（`browser_close`），確認 port 已釋放。跑一次 `git status --short`，
出現 `.playwright-mcp/` 或其他你沒預期的檔案 → 不要刪、不要改 `.gitignore`，寫進回報。
