# 講師示範腳本：用 trace 揭曉延遲卡在哪（只在 solution 分支）

啟動、收尾和前置條件見 `demo/o11y/README.md`。這份是課堂上要講的內容，學生版的 README 刻意不寫。

## 揭曉什麼

講義開場故事裡「九點尖峰時有人要等三秒」的延遲，到底卡在哪一步。

## 在 Grafana 找出慢的 trace

1. 開 Grafana → 左側 Explore，資料來源選 Tempo，查詢類型選 TraceQL，輸入 `{ duration > 2s }`。
2. 等尖峰開始約 10 秒後執行，點進任何一筆 `POST /enroll` trace。
3. 指給學生看：在整條 trace 裡，`check_prerequisite` 這個 span 就占了約 2.5 到 3 秒，其他部分幾乎是 0。延遲就卡在這一步，不在網路，也不在 CPU。

想只看某一類請求：`{ name = "check_prerequisite" && duration > 2s }`。

慢的是熱門課 `GE101` 搭配 `s108`／`s109` 開頭的學號（loadgen 約 30% 的學號）：`app/enroll_rules.py` 的 `check_prerequisite()` 對這組會多查歷年修課紀錄，睡 2.5～3.0 秒。

實測（Ubuntu 24.04 + Docker 29，VM 117）：`check_prerequisite` span 約 2.6～2.9 秒。

## 講課台詞

> 一開始我們說，九點一到，有同學回報選課要等三秒。你們用 Prometheus 看到流量變多了、CPU 也有升，但 metric 只告訴我們「整體」怎麼樣，沒告訴我們「這一次請求」的三秒花在哪。
> 現在換另一種眼睛：trace。它把一次請求拆成一段一段的 span。大家看這條，整個 `/enroll` 三秒，其中 `check_prerequisite` 就吃掉了快三秒，這才是同學等待的真正原因。
> 所以 metric 幫我們發現「有問題」，trace 幫我們找到「問題在哪一步」。
