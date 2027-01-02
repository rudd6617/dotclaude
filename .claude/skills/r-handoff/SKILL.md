---
name: r-handoff
description: |
  Compact the current conversation into .claude/Memory.md so the next session
  (or future-you) can pick up the work without re-deriving context.
  Use at the end of a long session or before context compression.
disable-model-invocation: true
argument-hint: "[what the next session will focus on]"
---

把當前對話壓成交接，**更新 `.claude/Memory.md`**（揮發狀態；是否進版控依專案定，查 `git ls-files .claude/Memory.md`）。覆蓋既有的「當前進展 / 待辦 / 下次入口 / 建議 skill」段，補充「已確認結論」。

## 寫入對應

| 對話內容 | 寫進 Memory.md 的段 |
|---|---|
| 目標 + 已完成 / 進行中 / 未開始 | 當前進展 |
| 本次拍板、還沒沉澱進 AGENTS.md/Wiki/ADR 的決定 | 已確認結論 |
| 卡住的點、未解問題、下一步要做的事 | 待辦 |
| 下個 session 第一件該做的事 | 下次入口 |
| 下個 agent 該呼叫哪些 skill（`/r-grill` / `/r-plan` / `/r-review` …），以及為什麼 | 建議 skill |

## 規則

1. **不複製其他 artifact 已有的內容** — PRD、plan、ADR、commit、diff 用路徑/URL 引用，不重貼
2. **redact 敏感資訊** — API key、密碼、PII
3. **若有 $ARGUMENTS** — 視為「下個 session 的聚焦點」，依此裁剪內容並寫入「下次入口」
4. **長度上限** — Memory.md ≤ 4,000 字元。寫完跑 `wc -m .claude/Memory.md` 量一次，超過就刪到低於上限再回報。舊進展直接覆蓋，不要堆積。（hook 注入上限是 9,000 字元，要留一半以上給 Learning.md）
5. **穩定的偏好/規則不進 Memory** — 那屬於 `AGENTS.md`；穩定的領域知識屬於 `.claude/Wiki.md`
6. **開頭寫時間** — 標題寫成 `# Memory — 交接（YYYY-MM-DD HH:MM）`，下一行寫「以下是當時的狀態，動手前先查現況（branch、commit、票）」

## 順便更新 backlog

`.claude/open-todo-backlog.md` **存在才做**；不存在就跳過，不建檔。

1. 照 `~/.claude/skills/r-backlog/SKILL.md` 的〈2. 找變動〉與〈3. 改檔規則〉更新它。改完照〈4. 顯示〉開頭跑 `--check` 和 `--number`。
2. 「待辦」裡比下一個 session 長命的項目，直接移進 backlog 對應的 `###` 分類，`Memory.md` 只留下個 session 要接的事。這裡不照 `r-backlog` 的「只建議、不自動搬」——交接時不多問，搬了什麼列在輸出裡。
3. 搬完再量 `Memory.md` 的長度（規則 4）。
4. 不列出全部剩餘項目，那是 `/r-backlog` 的事。

## 輸出

更新 `.claude/Memory.md` 後，把更新後的「下次入口」與「建議 skill」兩段印出來給用戶確認。

有更新 backlog 時，再加一段「backlog 本次變動」：刪除、新增、改寫、從 `Memory.md` 移入的各一行，每行附依據。沒有變動就寫「backlog 沒有變動」；檔案不存在就寫「沒有 backlog 檔，已跳過」。
