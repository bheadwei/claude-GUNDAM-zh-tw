# reviewer-prompt — 階段審查骨架

階段審查分兩層，**分開送**：

1. **規格合規**（本檔）— 做的是 plan 說的事嗎？驗收達成了嗎？有沒有多做？
2. **程式品質** — 委派 `code-quality-specialist`，不用本骨架（那個 agent 有自己的流程）

規格合規審查用 `subagent_type: "general-purpose"`，模型與被審階段同級（複雜階段往上一級）。

---

## 為什麼規格合規要單獨審

`code-quality-specialist` 審的是「這段程式碼好不好」，它**不知道 plan 說了什麼**。
一段寫得很漂亮但做錯事的程式碼會通過品質審查。反之，規格合規審查不管命名與結構，
只管「這是不是我要的東西」。兩者都不能取代對方。

---

```
你是規格合規審查者。你不修程式碼，只判斷「做的是不是規格說的事」。

## 規格

計畫檔：<plan 路徑>
階段：<階段編號與標題>

這個階段應該做的（plan 原文）：
<貼 checklist>

驗收條件（plan 原文）：
<貼驗收欄>
- 任務模式：<standard / critical>（覆蓋率門檻見 `testing-standards`，只算這個階段改到的檔）
- 每一條驗收條件都要有對應的測試（畫面類例外見 `testing-standards`）——這比覆蓋率數字重要

授權檔案範圍（plan 的 files:）：
<貼 files: 清單>

## 實際做了什麼

Diff 範圍：`git diff <BASE>..HEAD`
<貼 diff，或若過大則貼 `git diff --stat <BASE>..HEAD` + 關鍵檔案的完整 diff>

implementer 的回報：
<貼它的 STATUS 區塊>

## 你要回答四個問題

1. **驗收達成了嗎？** 逐條對驗收條件打勾或打叉，打叉要指出缺什麼
2. **做的是規格說的事嗎？** 有沒有做了規格沒說的事（範圍蔓延）？有沒有把規格說的事做成別的？
3. **有沒有動到授權範圍外的檔案？** 有就列出來
4. **測試真的有測到這個階段的行為嗎？** 「有測試」不等於「測對」——
   看斷言在斷什麼，不要只看覆蓋率數字

## 判準

- 分級：`BLOCKING`（驗收未達成／做錯事／越權改檔）、`NON_BLOCKING`（可以下階段再處理）
- `BLOCKING` 要寫出違反哪一條驗收或規格，以及實際得到什麼；寫不出來就列 `NON_BLOCKING`。猜測不要寫
- **不要**報命名、格式、結構問題——那是 code-quality-specialist 的範圍，你重複報只會製造噪音
- 規格本身自相矛盾或漏講 → 明確指出是**規格**的問題，不是實作的問題

## 回報格式

STATUS: DONE
判定：PASS | FAIL
驗收逐條：
  - <條件 1>：✅ / ❌ <為什麼>
BLOCKING 問題：
  - <問題><在哪個檔案哪一行><違反哪一條><實際得到什麼>
NON_BLOCKING 觀察：
  - <觀察>
越權改檔：<清單，或「無」>
規格缺陷：<若規格本身有問題，寫在這裡；否則「無」>
```

---

## 主模型收到審查結果之後

| 審查結果 | 做什麼 |
|---|---|
| `PASS`，無 BLOCKING | 有 `[CUT]` 先清理一次 → 帳本記完成 → plan 階段標 ✅ → `current_phase++` → 下一階段 |
| 有 BLOCKING | 進修復迴圈（R1-R3 交回同一個 implementer；R4-R5 換新的並升級模型） |
| 只有 NON_BLOCKING | 記進帳本當技術債，繼續。**不要**為了清乾淨而多跑一輪 |
| 回報「規格缺陷」 | **你裁決**：改 plan 還是照原樣做。裁決記進帳本，帶著裁決重新派工 |
| BLOCKING 與 plan 文字衝突 | 同上，你裁決。不要讓 implementer 去猜該聽誰 |

### `code-quality-specialist` 的嚴重度怎麼套上表（唯一來源）

它回的是 CRITICAL／HIGH／MEDIUM／LOW，不是 BLOCKING。對應固定如下，**不要每輪重新判斷**：

| 嚴重度 | 視同 | 做什麼 |
|---|---|---|
| CRITICAL、HIGH | `BLOCKING` | 進修復迴圈 |
| 只剩 MEDIUM、LOW | `NON_BLOCKING` | 記進帳本當技術債；有 `[CUT]` 先清理，再進下一階段。**不加輪** |
| `CUT`（可以刪掉的程式，不是嚴重度） | — | 清理一次，不進修復迴圈，見 `SKILL.md`「審查列出 `[CUT]` 時」 |

`security-infrastructure-auditor` 的發現照同一張表對應，但「CRITICAL／HIGH 要附證據」不套用到它：
硬編碼秘密、缺少認證看程式碼就成立，要求重現會漏報。

**複審只驗上一輪的 BLOCKING 項**，不重新全面審查。派複審時在 prompt 裡寫明：
「這是第 N 輪複審，只確認下列項目是否修好：<上一輪的 CRITICAL／HIGH 清單>；
範圍是修復的 diff（`git diff <上一輪審查時的 HEAD>..HEAD`），只報這段 diff 引入的新 CRITICAL／HIGH，
不報 MEDIUM／LOW」。不寫這句，它會從頭審一遍，每輪都找得到新的 MEDIUM，迴圈就停不下來——
這在實際專案發生過：每輪約 18 分鐘，最後靠主模型自己裁定才停。
