# 規劃：需要使用者時的通知＋diagram-design 整合

日期：2026-12-08

## Q1 你平常在哪裡跑 Claude Code？
- 選項：Windows 本機／SSH 連 Linux 主機／macOS／VS Code、JetBrains 外掛（可複選）
- 答案：Windows 本機、SSH 連 Linux 主機

## Q2 diagram-design 要用哪種方式接進模板？
- 選項：選配＋接線 (Recommended)／整包複製進模板／只參考設計規則改地圖／先不做
- 答案：選配＋接線

## Q3 需要你時預設要做到哪一級？
- 選項：閃爍＋通知，不搶焦點 (Recommended)／做完才拉上來／全部都拉上來
- 答案：依照建議。補充：設定若放 .env 會不會跟專案自己的 .env 搞混？平常是 VS Code Remote-SSH 進 VM，在 IDE 的 terminal 跑 Claude Code。

## 結論
- 通知：hook 輸出 `terminalSequence`（OSC 777＋BEL，Claude Code 2.1.339 允許 OSC 0/1/2/9/99/777 和 BEL），本機 VS Code 裝 OSC 通知擴充套件轉成 Windows 通知；不搶焦點。設定走使用者層 `~/.claude/settings.json` 的 `env`，不碰專案 `.env`。
- diagram-design：使用者自己裝 plugin；有裝時 architect／`/docs-init` 寫完架構文件後問要不要產簡報版；DESIGN.md 色票對應到它的 profile。mermaid 仍是正本，專案地圖不動。
