# 1 — 用 Rex 派工：主管 tab 開單，每張單一個 tab 加一個 worktree

狀態：已實作，試用中（2026-11-15 定稿；2026-12-07 從 herdr 改成 Rex；2026-12-08 在 Rex 1.0.1 補測；2026-12-10 使用者不再用 herdr，在 thec-ops 試跑後實作，第一張真單也在 thec-ops）。

## 需求

- 一個專案一個 Rex session，一張單一個 tab（Rex CLI 叫 window）。
- 每個專案的 session 裡，使用者的常駐分頁兼任主管（2026-12-10 改，原本是一個開在 `~/Documents` 的中央主管）。使用者把需求丟給它，它寫任務書 `BRIEF.md`、開 worktree 和 tab，再起一個 agent。
- 單子做完後，關掉 worktree 和 tab。

## 為什麼用 Rex（不用 herdr）

- 「主管不輪詢」靠的是使用者沒在看的分頁狀態要準。Rex 的狀態是 Claude Code 自己回報的 Program Status（OSC 7501）；herdr 是從畫面偵測，2026-12-08 有 5 個 Claude 在跑只認得 4 個。
- Rex 的限制：session 只有 label，不帶 repo 路徑；沒有具名 agent；session 清單是平的。

## 使用者的日常環境

2026-12-10 起日常工作全在 Rex，不再用 herdr。一個 repo 一個 Rex session（label 等於 repo 資料夾名稱），裡面是使用者的常駐分頁（兼任主管）加上每張單一個分頁。

不用中央主管的理由：主管開在 repo 裡才會自動載入那個專案的 Memory、Learning、Wiki（第一張單差點寫出 thec-ops 的 `make -n deploy` 陷阱）；不必每次判斷歸屬；context 只有一個專案。代價是看不到跨 repo 全貌，那由 backlog「等誰」彙整補。合併會改主資料夾，常駐分頁正在主資料夾改東西時，合併前要先讓它停下或 commit。

## 已確認的事實

2026-12-07 在暫存 repo 上實測，Rex server `0.1.0-preview.25`、Claude Code 2.1.337，worktree 開在真實路徑 `~/Documents/.worktrees/<專案>/<slug>`。

- 從別的 session 開單分頁可以，分頁名可以用中文：`rex window new -s <session> "<slug> 中文短名" -c <worktree> --focus=false --json -- claude "<prompt>"`，prompt 會被收到。
- 狀態回報實測過的有 `idle` → `working` → `done`，還有 `blocked`（`kind=permission`）。讀法是 `rex block call -s <session> -b <block> program_status`。Rex 會用分頁指示燈、session 清單標記、macOS 通知（Settings › Notifications › Program Activity）顯示這些狀態。
- **跨 session 操作時，每個指令都要帶 `-s <session>`**：就算 `-b` 給的是完整 block ID，沒帶 `-s` 一樣報 `not found`。
- 收單順序不影響結果：先刪 worktree，留在那個目錄的 shell 照樣能跑 `pwd`、`ls`，之後分頁也照常關得掉。
- Claude Code 第一次進到 worktree 會問「信任這個資料夾嗎」，那時 Rex 顯示 `blocked`。主資料夾信任過的專案不會再問：2026-12-10 在 thec-ops 的 worktree（`~/Documents/.worktrees/thec-ops/spike`）實測，沒跳信任詢問。
- 實作者必須直接跑在 Rex 分頁裡，中間不能再疊一層多工器，否則 Rex 讀不到狀態（2026-12-08 疊 herdr 時實測，紀錄是空的）。
- **Server 1.0.0 起，重啟後 session、分頁、分割、名稱、ID 都保留**（捲動紀錄不保留），Claude Code 靠 `rex skill setup` 裝的 hook 自動恢復（官方 changelog；2026-12-10 `rex skill status` 顯示 Claude Code 的 hook 是 current）。2026-12-08 從 preview.25 升 1.0.1 時分頁全斷，是因為第一次重啟由舊版 server 執行。從 1.0.1 升下一版時要實測一次。升版要用 App 的「Restart Server」，`rex server stop` 之後起來的不保證是新版；`rex server stop --discard` 會刪掉保存的 session。
- **開單分頁要加 `--interactive`，為了讓工具版本跟著專案走**：2026-12-10 在 Rex 1.0.1 實測，不加也找得到 `node`、`pnpm`，但路徑是寫死的安裝版本（`mise/installs/node/24.21.0/bin/node`）；加了走 mise shims（`mise/shims/node`），會依專案的版本設定切換。（同日先用 `env -i … zsh -l -c` 模擬推論「不加會找不到」，實測推翻。）
- 2026-12-10 在 Rex 1.0.1、Claude Code 2.1.340 用 thec-ops 的 worktree 重跑起 Claude：`rex window new … --interactive -- claude "<prompt>"` 收得到 prompt；狀態 `working` → `done`；權限詢問時 `blocked`、`kind=permission`、`msg` 帶要核准的指令（例：`approve Bash: touch .spike-perm-test`）；使用者選「No」拒絕後變 `idle`，不是 `done`。同一次試跑使用者確認 macOS 通知有跳出來。
- **實作者分頁預設是 auto mode**（使用者的全域設定），大部分指令不會停下來問；只有 auto mode 判斷要問的才會出現 `blocked`。用 `claude --permission-mode default` 起的分頁才會照允許清單問。
- 可選、尚未用到：`rex send --submit` 可以把追加指示一次送進實作者分頁（Server 1.0.2-preview 才有）；Mac 版新增「最後一個分頁關掉時保留 session」的設定，開單邏輯本來就會在 session 不存在時新建，不受影響。
- Rex 沒有具名 agent，單子靠「session label + tab label」來找。slug 還是只用小寫英數，因為分支名和路徑都會用到它；tab 名稱可以用中文。
- `rex window new` 沒加 `--keep-open` 的話，agent 結束，分頁也跟著關掉。實作者的分頁不加這個參數（裡面的 agent 結束了也不用留著）。
- `window new NAME` 給的 label 不會被程式改掉：2026-12-10 在 Rex 1.0.1 讓分頁裡的程式送 OSC 0 改標題，`rex window ls` 的 label 不變。`ticket.sh close` 靠 label 找分頁，靠的就是這點。

## 試用紀錄

**#1 thec-ops `deploy-behind-guard`（2026-12-10）**：`make deploy` 在本機 main 落後 origin/main 時停下。開單 → 實作者一個 commit（`43908b45`：`Makefile` 加 `guard-behind`、`scripts/test-deploy-behind-guard.sh`）回報 `ready` → 主管重跑測試（新版 4 項全綠；拿 main 的 Makefile 跑，新的 2 項變紅）、查 worktree 沒有 `checked-tree` → `--ff-only` 合併 → `ticket.sh close` → push、CI 綠。只改 Makefile，不用部署。

學到的，已改進 `r-dispatch`：
- 單子來自 backlog 時沒有真的「使用者原話」，改成貼使用者叫你派工的那句，backlog 條目另段標出處。
- 主管寫的驗證指令差點有副作用：原本寫 `make -n deploy`，GNU make 在 `-n` 下仍執行含 `$(MAKE)` 的行，會寫下假的「check 已通過」。驗證指令要逐條確認不碰正式環境。
- 收單時主管自己重跑驗證、拿 base 版本確認測試會紅，不只信回報；有痕跡可查的禁止動作就查。
- 實作者在分頁實際跑過哪些指令，主管看不到，只能靠間接痕跡；這是 auto mode 下仍存在的盲點。

**2026-12-29 減步驟**：12/10 到 12/28 合併 44 張（thec-ops 43、pinfa-transfer 1），使用者覺得繁瑣。紀錄顯示多餘的是「收單」後再問一次合併、剛談定的方案再確認一次 BRIEF、請使用者轉達 rebase，三項都拿掉。rebase 通知走 `SendMessage`（12/15 起主管已自行這樣做過）；開單改帶 `claude --name <slug>`，讓主管認得出是哪張單。

## 和 Matt Pocock 做法的差異

- 相同：先寫任務書；一張單一個隔離分支；做完就清掉。
- 不同：Pocock 的派工者是 TypeScript 程式（Sandcastle `run()`），不是 agent；實作 agent 預設 AFK。本設計由 agent 派工，而且有 ask-first，人一直在迴圈裡。
- 借用：Pocock 的票以「驗收條件」為核心，所以 BRIEF 加上這一段。
- 來源：github.com/mattpocock/sandcastle、github.com/mattpocock/skills

## 和 DeepSeek Super-Agent 的差異

- 來源：github.com/deepseek-ai/dsh-superagent-prototype（2026-11-16 讀 `docs/000`–`004` 與 `prompts/`）
- 相同：一個主管負責分派；每張單有自己的 session 和目錄（他們也用 `git worktree`）；預設由人合併。
- 不同：它服務一個團隊，入口是 GitHub 和飛書，目標是盡量不需要人看著；實作者不能直接問人。本設計只服務一個人，使用者在場，每一步都確認。
- 借用（2026-11-16 使用者同意）：
  1. 主管不寫需求：BRIEF 原文照貼使用者的話，驗收條件只寫使用者確認過的（出自 `prompts/dispatch.md`）
  2. 固定的回報狀態：`ready` / `blocked` / `failed` / `dropped`，草稿沒做完算 `blocked`（出自 `prompts/work.md`）
  3. 中斷後重開：先查 git 再動手，不重做（出自 `docs/003-execution.md` Restart 段）
  4. 主管不輪詢（出自 `prompts/orchestrator.md`）
- 不借：允許名單與自動接單、自建資料庫與面板、實作者不能問人、結束後重新開啟同一張單。理由是只有一個人在用，而且人在場。

## 檔案樹

```
dotclaude/
├── global/AGENTS.md                   改：「模式」段加「實作者模式」，〈Workflow〉註明唯一例外
├── .claude/skills/r-dispatch/SKILL.md 新：主管的流程手冊（收單 → 歸屬 → BRIEF → 開單 → 收單）
├── dispatch/
│   ├── ticket.sh                      新：open / close 兩個子指令，負責 git 與 rex 的動作
│   └── BRIEF.template.md              新：任務書範本
└── tests/ticket.test.sh               新：用暫存 repo 加假的 rex 測 open / close
```

主管就是各 repo session 裡使用者的常駐分頁，不另開。

## 數據結構

不另外建專案清單和單據清單。狀態已經在 git 和 Rex 裡：

| 問題 | 答案從哪裡來 |
|---|---|
| 單子屬於哪個專案 | 主管所在的 repo（`git rev-parse --show-toplevel`）；別的 repo 的需求到那個 repo 的 session 派 |
| 某張單在哪 | label 等於專案名的 session 底下，label 開頭是 `<slug> ` 的 tab（`rex window ls -s <session> --json`） |
| 某張單的程式碼在哪 | `git worktree list`，路徑 `~/Documents/.worktrees/<專案>/<slug>`，分支 `t/<slug>` |

**開單**（`ticket.sh open <專案> <slug> <BRIEF 檔>`）：
1. `git worktree add`
2. 把 BRIEF.md 放進 worktree，並寫進 `.git/info/exclude`，所以永遠不會被 commit
3. 用 `rex ls --json` 找 label 等於專案名的 session：沒有就 `rex new <專案> -c <主資料夾> --json` 建一個；找到不只一個就停下來問使用者
4. `rex window new -s <session> "<slug> 中文短名" -c <worktree> --interactive --focus=false --json -- claude --name <slug> "以實作者模式讀 BRIEF.md 開工"`，起 agent 的同時就把 prompt 交給它；`--interactive` 讓 node／pnpm 版本跟著專案的 mise 設定走（見〈已確認的事實〉）

**收單**（`ticket.sh close <專案> <slug>`）：
1. 檢查 worktree 沒有未提交的改動，而且分支已經合進 main。任何一項不成立就停下來，不刪
2. `rex window close -s <session> <window>` → `git worktree remove` → `git branch -d`。順序不影響結果（已實測），先關 tab 只是讓畫面先收乾淨

**合併**（已定：方案 A）：主管在本機跑 `git merge --ff-only`，使用者說「收單」就算同意，檢查有異常或合併等於上線的專案才再問（2026-12-29 改）。不開 PR。

**BRIEF 分八段**：使用者原話／目標／驗收條件／scope／out-of-scope／ask-first／驗證指令／回報格式
- 「使用者原話」一字不改照貼。實作者以原話為準，其他段落和原話衝突時照原話做。
- 驗收條件、scope、out-of-scope 只能寫使用者親口確認過的內容。主管不得自行補充需求、實作計畫或檢查清單。

**主管不輪詢**：開單後，這一輪就結束。主管不用 `sleep`、迴圈、`rex events`、`rex capture` 去看實作者的 tab。實作者的狀態靠 Claude Code 原生的 Program Status 回報給 Rex，再由 Rex 的分頁指示燈和 macOS 通知送到使用者手上，使用者再回主管 tab 說要收單。

**實作者模式**：
- scope 以內：直接改、跑驗證，然後在自己的分支 commit，不用每一步都先提案
- 碰到 ask-first 或 out-of-scope：停下來，在自己的 tab 問使用者（Rex 會顯示 `blocked` 或 `done`，並送出通知）
- 不准做的事：merge、push、刪 worktree
- BRIEF 寫的驗收條件就是全部門檻：不自己加檢查、審查輪或簽核（借自 pstack `worker.md`）
- 開工前先看 `git log` 和 `git status`。如果分支上已經有 commit 或改動，代表前一個 agent 中途斷了；先弄清楚做到哪，再接著做，不重做已完成的部分
- 結束時回報一個狀態，只能從下表選：

| 狀態 | 意思 |
|---|---|
| `ready` | 做完了，自我審查過，驗證指令都跑過而且通過。等使用者看 |
| `blocked` | 需要使用者決定或提供東西才能繼續。草稿沒做完也算這個，就算部分測試已經通過 |
| `failed` | 做不到，附原因和試過的方法 |
| `dropped` | 查過之後發現不用做，例如問題重現不了、已經有人修過了。附依據 |

回報內容：狀態、改了什麼、實際跑過的驗證和結果、風險。

## 風險點

| 風險 | 處理 |
|---|---|
| `AGENTS.md` 會同步到所有專案 | 只是新增一個模式。沒指定模式的 session 行為不變 |
| 合併進 main 會改到主資料夾的檔案；thec-ocr-service 的正式服務就從主資料夾跑，合併等於直接上線；thec-ops 的 `make deploy` 也從主資料夾建置（這台 Mac mini 就是正式機），合併後下一次部署就帶上去 | 合併等於上線的專案一律再問；其他專案說「收單」就算同意，收單後提醒部署 |
| worktree 裡沒有 `Memory.md`（它不進版控） | 實作 agent 靠 BRIEF 就夠 |
| 實作 agent 寫進 `Learning.md` 的內容，會跟著分支合回 main | 合併時會一起看到 |
| 不是 git repo 的專案（例如 thec-devflow） | 主管拒收，並告訴使用者原因 |
| 測試碰到真的 Rex | 測試用假的 `rex` 放在 PATH 最前面 |
| Rex 1.0 已正式發布，但 CLI 仍可能改 | 改了會讓 `ticket.sh` 直接報錯，不會悄悄弄壞資料；壞了再跟著改 |
| 跨 session 忘了帶 `-s`，報 `not found` | `ticket.sh` 的每個 rex 呼叫統一帶 `-s`；fake rex 遇到沒帶 `-s` 就失敗，讓測試擋住 |
| Rex server 重啟 | Server 1.0.0 起分頁保留、Claude Code 自動恢復（未實測）。沒恢復時分支和 worktree 還在，重開分頁後照實作者模式的「先看 `git log` 和 `git status` 再接著做」 |
| 開單分頁的 node／pnpm 版本沒跟著專案設定走 | 開單一律帶 `--interactive`；`ticket.sh` 測試檢查 fake rex 收到這個旗標 |
| 實作者在 auto mode 下，範圍外的動作不一定會停下來 | 「碰到 ask-first 或 out-of-scope 就停」靠實作者模式的規則與 BRIEF，不靠權限詢問；驗收時看 diff 是最後一道關卡 |

## 動工前要再確認

- 「已確認的事實」大部分是在 server `0.1.0-preview.25` 上測的。2026-12-08 升到 `1.0.1` 後只重測了三項：跨 session 用 `-b` 給完整 ID 仍然要帶 `-s`；`--env NAME=VALUE` 可以把單號帶進分頁；中文分頁名可用。2026-12-10 補測了收到 prompt、狀態流轉、權限詢問的 `blocked`、worktree 信任詢問、`--interactive`（見〈已確認的事實〉）；`--keep-open` 沒重跑。
- 下次升 Rex 時確認：分頁保留，Claude Code 自動恢復。
