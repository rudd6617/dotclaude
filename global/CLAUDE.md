@~/Documents/dotclaude/global/AGENTS.md

<!--
全域載入：~/.claude/CLAUDE.md 是本檔的 symlink（sync.sh 建立），每個 session 都讀，不複製進專案。
家規在上面那行 import 的 global/AGENTS.md——工具無關，任何 agent 都讀。
本檔只放 Claude Code 專屬的東西：skill 路由、hook 機制。規則本體不寫這裡，寫 global/AGENTS.md。
-->

# Claude Code 專屬設定

## Skill 分工

| Skill | 時機 | 用法 |
|---|---|---|
| `/r-grill` | 需求模糊、動工前 | 一輪問完可答的 frontier，逐輪收斂；解析出術語 / 觸發三條件時順帶維護 Wiki/ADR |
| `/r-plan` | 需求已對齊 + 涉及架構選擇 | 收斂為五段方案（含測試 seam） |
| `/r-review` | 完工後 / 讀不熟代碼 | 4 段品質評估 |
| `/r-multi-review` | 定稿前、怕幻覺/漏需求 | 多模型接地＋對抗審，分歧交你裁決 |
| `/r-design` | 建構 / 審查前端 UI | 設計 anti-pattern 清單，避免 AI 味 |
| `/r-deepen` | codebase 級架構回顧 | 找深化機會 |
| `/r-handoff` | 長對話收尾 / context 壓縮前 | 壓成交接、更新 `.claude/Memory.md`；有 `open-todo-backlog.md` 就順便更新，長命待辦移過去 |
| `/r-backlog` | 問「還有哪些 backlog」、要更新剩餘工作 | 依 commit／票／對話更新 `open-todo-backlog.md`，列出全部剩餘項目與建議下一個 |
| `/r-eli5` | 要把某個東西解釋給外行 / 主管 / 同事 | 大圖極少字的 HTML artifact，一次性不留檔 |
| `/r-meeting` | 有會議逐字稿要整理 | 對照表＋主題卡片，建成 Claude Doc |
| `/r-make` | 要整理 dev / check / deploy 等常用指令 | 寫或更新根目錄 Makefile：薄包裝現有指令，照風險加防呆 |
| `/r-dispatch` | 需求清楚、想交給獨立 worktree 跑 | 主管寫 BRIEF、開 worktree＋Rex 分頁起實作者；收單時合併、清掉 |

典型流程（skill 路由；確認與規劃門檻見 `AGENTS.md` 的 Workflow）：
- 簡單（單檔、無架構選擇）：直接做
- 中等（2–3 檔、無架構取捨）：`/r-grill` → 動工 → `/r-review`
- 複雜（≥4 檔 或 有架構取捨 或 不可逆）：`/r-grill` → `/r-plan` → 動工 → `/r-review`
- 出 bug：先寫重現測試再修（`AGENTS.md` 原則 3）
- 中後期回顧：`/r-deepen`
- 對話收尾：`/r-handoff`

## 派工其他 agent

非 Claude 的 agent 讀不到本檔，但讀得到 `AGENTS.md`。派工時在指令裡點名模式即可，例如「以 `AGENTS.md` 的審查員模式審 X」——`codex exec` / `codex review` 每次都會自動載入專案根的 `AGENTS.md`。

## Self-Improvement
`.claude/Learning.md` 與 `.claude/Memory.md` 會透過 SessionStart hook 自動注入，不需手動讀取。
Stop hook（`check-reply.py`）會把主要是英文的回覆擋下來要求改寫；對話超過 20 萬 token 時提醒使用者跑 `/r-handoff`。
被糾正時，先照 `~/Documents/dotclaude/docs/MAINTENANCE.md` §3 由強到弱找去處（結構 → hook/lint/型別 → 測試）；都做不到才寫入 `.claude/Learning.md`（一條一個 `##` 標題，寫明為何沒升到更強的一層）。
條目累積過量時，hook 會提醒收斂（合併重複、升級成 `global/AGENTS.md` 原則、刪過期條目；判準見 `~/Documents/dotclaude/docs/MAINTENANCE.md` §4）。
