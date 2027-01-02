---
name: r-backlog
description: |
  Update .claude/open-todo-backlog.md from what changed since it was last touched,
  then show every remaining item. Use when the user asks what is left or what to do
  next: "還有哪些 backlog", "剩下哪些 backlog", "顯示所有 backlog", "remain backlog",
  "update backlog", "next backlog", "check all backlog".
argument-hint: "[要特別注意的範圍，例如：採購]"
---

先更新 `.claude/open-todo-backlog.md`，再把剩下的項目**全部**列給使用者看。格式固定：第一個 `## 🎯` 段放剩餘項目，每項一個 `### 標題（剩 N 條）`。顯示用的 mod 只讀這一段，所以格式不能改。

## 1. 讀現況

- 讀 `.claude/open-todo-backlog.md`。不存在就照下面的骨架建一份，再繼續：
  ```markdown
  # 剩餘工作總表

  > 整體還剩什麼。有編號的票規格在 `docs/backlog/<N>-*.md`；下個 session 要接的那一步在 `.claude/Memory.md`。

  ## 🎯 剩餘項目
  ```
- 有 `$ARGUMENTS` 就先看那個範圍，其他分類照樣更新。

## 2. 找變動

照順序查，每一筆變動都要有依據：

| 來源 | 怎麼查 |
|---|---|
| backlog 上次修改後的 commit | `git log --oneline $(git log -1 --format=%h -- .claude/open-todo-backlog.md)..HEAD`；檔案沒進過版控就看最近 30 個 commit |
| 還沒提交的改動 | `git status --short` |
| 票檔 | `docs/backlog/` 新增或刪除的票（`git log --diff-filter=AD --name-status` 同一段範圍） |
| 這次對話 | 本 session 做完、新提出、被使用者否決的事 |
| `.claude/Memory.md` 的待辦 | 只找「比下一個 session 長命」的項目，列為**建議移入**，不自動搬 |

## 3. 改檔規則

1. **完成就刪除。** 不留 ✓，git 有歷史。部分完成的項目改寫成「剩下什麼」。
2. **沒有依據不動。** 找不到 commit、票或對話證明完成，就不標完成，也不改寫。
3. **新增項目放進對應的 `###` 分類。** 沒有合適分類就放「其他」。
4. **每一條寫「是什麼＋卡在哪」。** 有票號就帶 `#N`。細節留在票檔，不貼進 backlog。只改這次動到的條目，其他條目的寫法不動。
5. **每一條開頭標「下一步誰動」**，四選一：`[等:我]`（使用者要決定或去看）、`[等:<人或部門>]`（例 `[等:採購]`，部門或角色優先，只有一個人時寫人名）、`[可做]`（沒在等任何人，Claude 現在就能動手）、`[觸發]`（等條件成立，沒人要催）。有子項的條目標在子項上。**一條只等一方**：同時等兩方以上就拆成多條。等別人交檔案或資料時，把檔名或頁面留在句中。
6. **重數每一類的「剩 N 條」。** 沒有子項的第一層 `- ` 算 1 條；有子項的，算子項的數量。分類變成 0 條就刪掉整個 `###`。
7. `## 🎯` 以外的段落照原樣保留。
8. **每一條都有編號 `B-N`，寫在標記後面**（`- [可做] B-45 …`）。改寫、換分類都留著原號；新項目不自己編，第 4 步的工具會補。編號是別的系統（例如 Planner）認得同一條的依據，掉了就變成另一條。檔案開頭有寫同步規則的，照它的。

## 4. 顯示

改完檔先跑 `python3 ~/Documents/dotclaude/tools/backlog-view.py --check .`：列出沒標記的條目就補標，直到印出 `all tagged`。接著跑 `python3 ~/Documents/dotclaude/tools/backlog-view.py --number .` 補編號；它說 `used twice` 就先查哪一條是後來複製的，拿掉那條的編號再跑。

再輸出以下三段，不省略任何一條：

```
## 剩餘 backlog（共 N 條，M 類）

### 分類名稱（剩 n 條）
- [可做] B-12 #102 船貨預訂：剩三個權限鍵、顯示單位、超賣風險
- …（每條一行，超過 60 個字就截斷，結尾加「…」）

## 本次變動
- 刪除：#99 品類工作區（依據：`c6a9473`）
- 新增：…（依據：本次對話）
- 改寫：…
（沒有變動就寫「本次沒有變動」）

## 建議下一個
#N 標題：一句理由（優先挑 `[可做]`：沒被別的事卡住、只差收尾、或使用者標過優先）
```

使用者要看跨 repo 全貌時，跑 `python3 ~/Documents/dotclaude/tools/backlog-view.py`（不帶參數會掃 `~/Documents` 底下兩層內的所有 repo，依「等我／等別人（依人分組）／可做／觸發」列出）。

`Memory.md` 有建議移入的項目時，最後只問一句：「這幾條要移進 backlog 嗎？」

## 不做的事

- 不 commit、不 push。使用者另外說才做。
- 不開新票檔、不改票檔內容。
- 不重新排列分類的順序。
