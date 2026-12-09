# 變更紀錄

之前的歷史見上游 repo：https://github.com/tangentyh/vscode-terminal-osc-notifier-enhanced/blob/main/CHANGELOG.md

## 0.1.0

改自上游 v0.1.6（commit `fadd632475c43fa65cd94357d8170a07426ebfd8`）。

### 改了什麼

- 改名為 Claude Attention（`claude-gundam.vscode-claude-attention`），設定與指令命名空間改為 `claudeAttention.*`，舊設定不會自動帶過來（新舊鍵名對照見 README）。
- 通知分類：依 Claude Code hook 送來的本文分成 `permission`（需要你確認）、`question`（有問題要你回答）、`done`（做完了）。
- 新增拉視窗（Windows）：`claudeAttention.raiseWindow.enabled`、`claudeAttention.raiseWindow.events`。依視窗標題用 PowerShell 與 user32 把發出通知的 VS Code 視窗拉到最上層；對不到唯一視窗或腳本出錯時改用 `vscode://` deep link。
- 新增指令 `claudeAttention.testRaise`（3 秒後測試拉視窗）。
- 新增 Output 頻道「Claude Attention」，記錄拉視窗的過程與錯誤。
- 移除上游的發佈流程（`.github/`）、給 AI 的開發說明（`AGENTS.md`）與 README 截圖。
