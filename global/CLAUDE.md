@~/Documents/dotclaude/global/AGENTS.md

<!--
全域載入：~/.claude/CLAUDE.md 是本檔的 symlink（sync.sh 建立），每個 session 都讀，不複製進專案。
家規在上面那行 import 的 global/AGENTS.md——工具無關，任何 agent 都讀。
本檔只放 Claude Code 專屬的東西：skill 路由、hook 機制。規則本體不寫這裡，寫 global/AGENTS.md。
-->

# Claude Code 專屬設定

## Skill 分工

只列不會自動觸發的四個；其餘 skill 的觸發時機由各自的 description 提供。

| Skill | 時機 | 用法 |
|---|---|---|
| `/r-grill` | 需求模糊、動工前 | 一輪問完可答的 frontier，逐輪收斂；解析出術語 / 觸發三條件時順帶維護 Wiki/ADR |
| `/r-plan` | 需求已對齊 + 涉及架構選擇 | 收斂為五段方案（含測試 seam） |
| `/r-deepen` | codebase 級架構回顧 | 找深化機會 |
| `/r-handoff` | 長對話收尾 / context 壓縮前 | 壓成交接、更新 `.claude/Memory.md`；有 `open-todo-backlog.md` 就順便更新，長命待辦移過去 |

典型流程（skill 路由；確認與規劃門檻見 `AGENTS.md` 的 Workflow）：
- 簡單（單檔、無架構選擇）：直接做
- 中等（2–3 檔、無架構取捨）：`/r-grill` → 動工 → `/r-review`
- 複雜（≥4 檔 或 有架構取捨 或 不可逆）：`/r-grill` → `/r-plan` → 動工 → `/r-review`

## 派工其他 agent

非 Claude 的 agent 讀不到本檔，但讀得到 `AGENTS.md`。派工時在指令裡點名模式即可，例如「以 `AGENTS.md` 的審查員模式審 X」——`codex exec` / `codex review` 每次都會自動載入專案根的 `AGENTS.md`。

