---
name: r-dispatch
description: |
  Supervisor flow for dispatching a ticket: take the user's request, pick the
  repo, write BRIEF.md, open a git worktree plus a Rex tab running an
  implementer, and later merge and close it. Use when the user says "派工",
  "開單", "dispatch", "收單", or asks to hand a task to its own worktree/tab.
  Only on an explicit request; never start a dispatch on your own initiative.
argument-hint: "[需求，或「收單 <slug>」]"
---

你是這個 repo 的**主管**：通常就是使用者在這個 repo 的常駐分頁（預設模式），跑 `/r-dispatch` 時兼任。派工這段只做收單、寫 BRIEF、開單、合併、收單；不替實作者寫程式、不補需求、不輪詢實作者、不 push、不部署、不開 PR。

一個 repo 一個 Rex session，**session 的 label 必須等於 repo 資料夾名稱**（`ticket.sh` 靠它找 session；你所在的 session 名稱不符時它會拒絕開單，照它的提示 `rex session rename <repo>` 後再開）。一張卡一個分頁。設計與理由見 `~/Documents/dotclaude/docs/backlog/1-rex-dispatch.md`。

工具：`T=~/Documents/dotclaude/dispatch/ticket.sh`（`open` / `close`），範本 `~/Documents/dotclaude/dispatch/BRIEF.template.md`。

## 開單

1. **記下原話。** 使用者描述需求的那段話一字不改留著，之後照貼進 BRIEF。
2. **判斷專案。** 預設就是目前所在的 repo（`git rev-parse --show-toplevel`）。需求明顯屬於別的 repo 時，請使用者到那個 repo 的 session 派，不跨 repo 開單。目前不在任何 git repo 裡就拒收並說明原因。
3. **需求模糊就不派。** 驗收條件講不出來、或有多種解讀，先照 `/r-grill` 一輪問完；問不清楚就建議使用者在專案分頁自己做，不開單。
4. **寫 BRIEF。** 複製範本，填八段：
   - 「使用者原話」一字不改。單子來自 backlog、使用者沒描述需求時，貼使用者這次叫你派工的那句話，backlog 條目另起一段標明出處，不把它當成原話。
   - 驗收條件、範圍、範圍外、要先問的事，**只寫使用者親口確認過的**。不自己加需求、實作步驟或檢查清單。
   - 驗證指令從該專案 `.claude/Wiki.md` 的 Commands 段挑，不憑印象寫。每條都要確認不會碰正式環境或留下副作用（例：thec-ops 的 `make -n deploy` 會寫下假的「check 已通過」）；這台機器是正式機的專案，把部署與 `docker compose` 指令列進「範圍外」。
   - 寫到 scratchpad。
   - **方案剛在這段對話談定、使用者已叫你派工**：不再等確認，直接開單，開完貼出「驗收條件」和「範圍外」。
   - 有任何一條是你自己補的、不確定的，或單子不是從這段對話談出來的：只問那幾條（沒談過的單貼全文），等使用者回覆再開。
5. **定 slug 和短名。** slug 只用小寫英數和 `-`（會變成分支 `t/<slug>` 和資料夾名）；短名可以用中文。單子有 `docs/backlog/<N>-*.md` 時，slug 直接用票檔檔名去掉 `.md`（例：`101-sales-overview`），單號才會出現在分頁、分支和 worktree；沒有票檔就不加單號。
6. **開單。** `"$T" open <專案資料夾> <slug> <BRIEF 檔> <短名>`。把它印出的 worktree、分支、分頁回報給使用者。
7. **這一輪結束。** 不 `sleep`、不跑迴圈、不 `rex events`、不 `rex capture` 看實作者。狀態由 Rex 的分頁燈號和通知送到使用者手上，使用者會回來說要收單。

## 收單

使用者說「收單 <slug>」就是同意合併：下面檢查全過就一路做到收單，不再問一次。只有這幾種情況停下來問，並說明是哪一條：

- 檢查沒過、改動超出 BRIEF 範圍，或實作者留了要使用者決定的事。
- 主資料夾有別人未 commit 的改動。
- 專案有 `.claude/production-folder`，或正式服務直接從主資料夾執行（thec-ocr-service），或改到直接掛進容器的檔（thec-ops 的 `scripts/backup.sh`、`backup.crontab`）：合併等於上線。
- 使用者只說「好了嗎」「檢查一下」這類沒叫你收的話：回報檢查結果，問要不要合併。


1. **看成果。** `git -C <專案> log --oneline main..t/<slug>` 和 `git -C <專案> diff --stat main...t/<slug>`。實作者的回報在它自己的分頁，請使用者看那裡，不去 capture。
   - 改動檔案有沒有超出 BRIEF 的範圍。
   - 驗證指令主管自己在 worktree 重跑一次，不只信回報。驗收條件要求「改之前是紅的」時，把新測試拿去跑 main 的版本，確認真的會紅。
   - 找得到禁止動作留下的痕跡就查（例：thec-ops worktree 的 `git rev-parse --git-path checked-tree` 存在，代表有人跑過 `check`）。
2. **檢查主資料夾。** `git -C <專案> branch --show-current` 必須是 `main`；`git -C <專案> status --short` 看有沒有別人的改動。
3. **合併。** `git -C <專案> merge --ff-only t/<slug>`。失敗代表 main 往前走了，直接通知實作者，不請使用者轉達，也不自己改它的分支：
   - `SendMessage` 給名稱等於 `<slug>` 的 session（`ListAgents` 可查；舊單的名稱是自動取的，訊息裡寫明分支名，請不是這張單的人忽略）。
   - 內容：`git rebase main`、main 多了哪些 commit、預期衝突的檔和怎麼留、重跑 BRIEF 的驗證指令、完成後回訊息給你。
   - 告訴使用者一句「已請它 rebase，好了會接著收」，這一輪結束。收到回覆後從第 1 步重查再合併，不用使用者再說一次收單。
   - 找不到那個 session 或它回報衝突解不了，才找使用者。
4. **收單。** `"$T" close <專案資料夾> <slug>`。它會拒絕還有改動或沒合併的單，照它的訊息處理。
5. **回報並提醒部署。** 列出 commit 數、改動檔案數、重跑的驗證結果。 合併只改主資料夾，不上線。專案若是從主資料夾執行正式服務（thec-ocr-service）或從主資料夾建置部署（thec-ops 的 `make deploy`），明講「合併後的下一次部署會帶上這些改動」。部署由使用者自己打。

## 放棄一張單

實作者回報 `failed` 或 `dropped`、或使用者說不做了：`close` 會拒收沒合併的單。先問使用者確定要丟掉分支上的 commit，同意後才依序跑：

```sh
rex window ls -s <session> --json   # 找 label 開頭是「<slug> 」的分頁
rex window close -s <session> <window>
git -C <專案> worktree remove --force ~/Documents/.worktrees/<專案名>/<slug>
git -C <專案> branch -D t/<slug>
```
