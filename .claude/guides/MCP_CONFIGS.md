# MCP Server 設定

> 建議同時啟用 < 10 個，避免佔用過多 context window。

## `gd --setup` 會設好的三個

每台電腦設定一次，寫在電腦層級（`--scope user`），所有專案共用。安裝步驟見根目錄 `README.md` 的「每台電腦裝一次」。

| Server | 用途 | 金鑰 |
| :--- | :--- | :--- |
| **context7** | 查套件的最新文檔（多個 agent 會用） | 選填 |
| **playwright** | 操作瀏覽器、截圖驗收（`ui-builder` 會用） | 不用 |
| **firecrawl** | 抓網頁內容（`deep-research`、`/ui-style` 會用） | 選填，沒填功能較少 |

名稱不要改：agent 是用這三個名字找工具的。查目前設定了哪些：`claude mcp list`。

## 需要時才裝

| Server | 用途 | 網址或套件 |
| :--- | :--- | :--- |
| **pencil** | 編輯設計稿 `.pen` | 隨 Pencil 的編輯器擴充元件安裝，不用自己設定 |
| **vercel** | Vercel 部署 | `https://mcp.vercel.com` |
| **railway** | Railway 部署 | `@railway/mcp-server` |
| **supabase** | Supabase 資料庫 | `@supabase/mcp-server-supabase@latest` |
| **cloudflare-docs** | Cloudflare 文檔 | `https://docs.mcp.cloudflare.com/mcp` |
| **exa-web-search** | 進階網路搜尋 | `exa-mcp-server`（需金鑰） |
| **magic** | Magic UI 元件 | `@magicuidesign/mcp@latest` |
| **fal-ai** | AI 圖片／影片生成 | `fal-ai-mcp-server`（需金鑰） |

GitHub 操作用 `gh` 指令，一般網路搜尋用內建的 WebSearch，不需要另外裝 MCP。

## 如何新增

在一般終端機執行：

```bash
# 網址類型
claude mcp add --scope user --transport http <名稱> <網址>

# 套件類型
claude mcp add --scope user <名稱> -- npx -y <套件>

# Windows 的套件類型（在 PowerShell 或 cmd 執行；Git Bash 會把 /c 改掉）
claude mcp add --scope user <名稱> -- cmd /c npx -y <套件>
```

需要金鑰時加 `-e <變數名>=<金鑰>`，放在 `<名稱>` 後面、`--` 前面（放在名稱前面會報錯）。這樣金鑰會留在 shell 的歷史紀錄；
不想留就改用 `claude mcp add-json --scope user <名稱> -`，設定從標準輸入傳。

只想給某個專案用：把 `--scope user` 換成 `--scope local`。

## 專案裡已經有 `.mcp.json`

照常能用，`gd` 不會改它。同一個名稱兩邊都有時，**專案的 `.mcp.json` 優先**於電腦層級。
`.mcp.json` 可能有金鑰，模板的 `.gitignore` 已經忽略它，不要 commit。
