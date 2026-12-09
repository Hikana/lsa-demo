# 選課系統的 3 秒之謎（極簡版）

只有 2 個檔案：`app.py`（假的選課服務，自己對自己狂按加選）和 `compose.yaml`。

## 啟動

```bash
docker compose up -d
```

等 2 分鐘。用 `ssh -L 3000:localhost:3000 <帳號>@<VM_IP>` 連進 VM，再用瀏覽器打開 http://localhost:3000。

## 示範 4 步（Grafana 左邊選單 → Explore）

1. **Metrics：只知道「變慢了」**
   資料來源選 Prometheus，切到 Code 模式，貼上：
   `histogram_quantile(0.99, sum by (le, course) (rate(enroll_duration_seconds_bucket[2m])))`
   → 每門課都要 3 秒多，跟哪門課無關。

2. **Trace：找出慢在哪一步**
   資料來源選 Tempo，切到 TraceQL，輸入 `{ duration > 2s }`，隨便點開一筆
   → 3 秒全部花在「檢查衝堂」。

3. **Trace：找出誰會慢**
   點最上面的「加選」那一段 → `enrolled_count` 都是 20 以上。
   再查 `{ span.enrolled_count < 20 && duration > 2s }` → 查不到任何一筆。
   **結論：已選 20 門以上的人才會慢。**

4. **Log：同一筆請求的紀錄**
   在那筆 trace 的 span 上按 Logs for this span → 跳到 Loki，看到同一個 trace ID 的 log。

## 收掉

```bash
docker compose down
```
