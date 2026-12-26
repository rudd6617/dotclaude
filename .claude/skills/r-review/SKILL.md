---
name: r-review
description: |
  Code review following project standards. Use when reviewing code, reading unfamiliar code,
  or when the user asks for a review or code quality assessment.
argument-hint: "[file or directory]"
---

Review the code at $ARGUMENTS following this structure.

無 `$ARGUMENTS` 時，預設審查當前 git diff（`git diff HEAD`；無未提交變更則退回 `git diff main...HEAD`）。

## 先找規格來源

審查分**兩軸**：內在品質（標準軸）與是否照票交付（規格軸）。規格軸需要一份規格，依序找：

1. `$ARGUMENTS` 直接給的 issue 編號 / URL / spec 路徑
2. diff 範圍內的 commit 訊息裡的 `#N`
3. 當前 branch 名稱裡的 issue 編號
4. 都沒有 → **明說「無規格來源，只跑標準軸」**，不要自己編一份規格出來審

找到就讀完 body 與驗收條件：專案有 `docs/backlog/` 就讀 `docs/backlog/<N>-*.md`（已在 diff 裡刪掉的用 `git show <base>:<路徑>` 讀），否則 `gh issue view <N> --comments`。

**兩軸並列呈現，不合併、不互相重排。** 一個嚴重的規格偏移與一個嚴重的品質問題不該互相稀釋。

## 執行方式

- **有規格來源**：標準軸、規格軸各派一個 subagent，同一則訊息發出兩個 Agent 呼叫平行跑，兩者都以 `AGENTS.md` 審查員模式執行。標準軸給 diff 指令；規格軸給 diff 指令與規格全文。主線程只彙整，不重排。
- **無規格來源**：只派標準軸一個 subagent（審查員模式）。標準軸不在主線程跑：寫 diff 的人會護著自己的註解與繞路寫法。
- **派工前預檢**：確認 diff 非空；要跑測試時，先確認 `git status` 只有被審的改動、HEAD 是被審的 ref（平行 session 可能弄髒工作樹）。不成立就停下來回報，不審。

---

# 標準軸

## 1. 品味評分

Give exactly one rating with a one-line justification:
- 🟢 好品味 — clean, minimal, well-structured
- 🟡 湊合 — works but has unnecessary complexity
- 🔴 需重寫 — fundamental issues

## 2. 致命問題

List any of these found (or explicitly state "none"):
- 邏輯錯誤
- 資源洩漏
- 安全漏洞
- 破壞性變更

先讀 diff 以外的代碼：被改函數的所有呼叫端（grep）、它呼叫的函數、相關測試。簽名、回傳值或行為改了，沒被改到的呼叫端也在審查範圍內。

每條致命問題附具體情境：「輸入或狀況 X → 錯誤結果 Y」。寫不出情境的不列。列之前先拿呼叫端、guard、測試排除誤報；diff 之前就存在的缺陷標「既有」，和本次引入的分開列。零發現是合法結果，不湊數。

**測試夠不夠力**：挑 diff 新增的一個關鍵條件，在副本裡翻轉後跑相關測試（`git worktree add --detach "$TMP" HEAD && git diff HEAD | git -C "$TMP" apply`，未追蹤的新檔另外用 `git ls-files -o --exclude-standard -z | rsync -a --from0 --files-from=- ./ "$TMP"/` 帶過去；跑完 `git worktree remove --force "$TMP"`；審查員模式不碰使用者的工作樹）。翻轉後仍全綠 → 列為缺測試，點名缺哪個 case。

**邊界**：diff 改到的比較條件，測試要涵蓋端點與緊鄰兩側的值；缺的值會造成具體錯誤才列。

**偷降標準**：diff 有下列任一項就列為致命問題，除非票上明寫要這樣做——門檻或預算被調低、檢查被移出；測試變簡單（加 `.skip`／`only`、刪測試檔、抽掉斷言、期望值改成用和實作同一套算法算出來）；新增關掉正確性檢查的 lint／型別抑制（`eslint-disable`、`@ts-ignore`、coverage ignore 等；純風格規則的抑制屬註解保留類型，不算）；留 stub、空 `catch` 把失敗變成靜默、`TODO` 佔住實作的位置；新增例外或白名單條目。

## 3. 可消除的複雜性

Identify:
- 不必要的抽象
- 重複代碼
- 超過 3 層的嵌套
- 註解：diff 新增的註解不屬於 `AGENTS.md`「專案級預設」五種保留類型的，列出要刪。解釋自家繞路寫法的，指名該改的符號（改名／抽出／改型別）讓它不需解釋；寫著「不要刪／不要改」的，提議改用測試或 lint 保護，註解照樣列為要刪，沒被強制的限制另列未結（關掉正確性檢查的抑制已在 §2「偷降標準」列為致命）。不確定是否屬保留類型的，列為要刪。

## 4. 數據結構合理性

Evaluate:
- 所有權是否清晰
- 生命週期是否合理
- 是否有不必要的複製或轉換

---

# 規格軸

無規格來源時整段跳過並說明。有的話逐項回答，每項**引用票上的原句**再對照 diff：

## 5. 驗收條件逐條核對

票上每一條驗收條件 → ✅ 已達成 / ⚠️ 部分 / ❌ 未達成。部分或未達成要指出缺哪一段。

## 6. 漏做

票上要求、diff 裡找不到對應改動的部分。包含票上明寫要測試而 diff 無測試的情況。

## 7. 做超出（scope creep）

diff 裡存在、但**追溯不回票上任何一條要求**的改動——順手的重構、formatting、多加的抽象、預先支援尚未要求的情境。每一行改動都要能追溯到需求。

發現時給出：改了什麼 / 追溯不到哪條要求 / 建議（拆成另一張票，或就地移除）。
