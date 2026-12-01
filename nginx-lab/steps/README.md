# 每一步完成後的檔案

講義（HackMD）才是主要教材；這裡只是紀錄，學生卡住時助教可以拿來對照，或直接複製過去接著做：

```bash
cd ~/lsa-demo/nginx-lab
# 學生 clone 的是 main，沒有 steps/；先從 solution 分支把它拿過來
git fetch origin solution
git checkout origin/solution -- nginx-lab/steps
cp steps/step-3-prometheus/compose.yaml .
cp steps/step-3-prometheus/prometheus/* prometheus/
docker compose up -d
docker compose restart prometheus
```

| 資料夾 | 對應講義 |
|---|---|
| `step-1-nginx` | 第 1 步：只有 Nginx（和 main 一樣） |
| `step-2-exporter` | 第 2 步：加 nginx-exporter |
| `step-3-prometheus` | 第 3 步：加 Prometheus、`prometheus.yml` |
| `step-4-node-naive` | 第 4 步：天真版 node-exporter |
| `step-5-node-fixed` | 第 5 步：修正版 node-exporter，target 改 `host.docker.internal:9100` |
| `step-6-alert` | 第 6 步：`alerts.yml` 與 `rule_files` |
| `step-7-grafana` | 第 7 步：取消註解 Grafana |

`../scripts/verify-steps.sh` 會在測試 VM 上依序套用每一步並自動檢查（2026-12-01 在乾淨的 Ubuntu 24.04 上 24/24 通過）。
