---
name: r-deepen
description: |
  Find deepening opportunities in a codebase: shallow→deep modules,
  better seams, improved testability and locality.
  Use when reviewing architecture or looking for refactor opportunities at codebase scale.
disable-model-invocation: true
argument-hint: "[area or module to examine]"
---

Deepen: $ARGUMENTS

找架構深化機會。針對 codebase 級回顧，不是單檔審查（那是 /r-review）。

## 詞彙

- **Module** — 任何「介面 + 實作」的東西
- **Interface** — 呼叫方必須知道的：型別、不變式、錯誤模式、順序、設定
- **Depth** — 介面槓桿。Deep = 介面遠小於實作；Shallow = 介面幾乎等於實作
- **Seam** — 介面所在處，可在不修原處的前提下改變行為
- **Locality** — 維護方獲得：變更、bug、知識集中於一處

## 三個診斷工具

1. **Deletion test**：想像刪掉這個 module，複雜度會消失，還是散回各個呼叫方？消失 = 它只是轉手，shallow；散回 N 個呼叫方 = 它有在藏複雜度，值得留
2. **Two-adapter rule**：只有一個 adapter = 假 seam，過度抽象。兩個以上 adapter = 真 seam
3. **Locality vs purity 衝突**：為了測試把 pure function 抽出，但 bug 發生在「呼叫模式」中——抽象反而傷除錯。weighing 兩端

## 流程

### 1. Explore
（若有內容）讀 `.claude/Wiki.md`（術語/目錄結構段）與 `docs/adr/`。

**先找 hot spot 再掃**：`git log --oneline -50` 看最近改動集中在哪些區域，優先掃那裡。架構摩擦會表現為「同一區反覆被改」；均勻掃 codebase 會把預算花在穩定不動的代碼上。

用 Agent (subagent_type=Explore) 走選定區域。記摩擦點：
- 理解一個概念要在多個小 module 間跳轉
- Module 太淺（介面幾乎等於實作）
- 為測試抽 pure function，但真 bug 藏在呼叫鏈裡（locality 差）
- 緊耦合 module 跨 seam 滲漏
- 難測或未測區段

對嫌疑的 shallow module 套 **deletion test**。

### 2. Present Candidates
列編號的深化機會。每項：
- **強度** — `Strong`（我真的建議做）/ `Worth exploring`（值得談，但取捨不明顯）/ `Speculative`（只是列出來，證據薄）
- **Files** — 涉及檔案
- **Problem** — 架構摩擦
- **Solution** — 白話說改什麼
- **Benefits** — 用 locality / leverage / 可測性說明

強度要有分佈。全部標 `Strong` 等於沒標——那是你證據不足卻假裝有把握。

候選 ≥5 個、或問題涉及跨模組關係（依賴方向、seam 位置、資料流）時，做一個 HTML artifact 把候選圖示化——文字清單講不清「誰依賴誰」。

不要先提介面設計。問用戶：「哪幾個你想推進？」

### 3. Drill
進入對選定候選的細節討論：依賴分類、測試策略、介面比較、ADR 衝突照同資料夾的 `DEEPENING.md` 做。新概念加入 `.claude/Wiki.md` 術語段。被否決且有 load-bearing 理由的，提議寫 ADR 防止未來再被建議。
