# 設計（短版）：Nginx 基礎版 Lab

**為什麼：** 選課服務的程式碼對學生太複雜，會分散注意力。學生只該專注在「怎麼裝、怎麼用」監控工具。

**目標：** 學生從 GitHub 拉下一個已經能跑的 Nginx，照講義把 nginx-exporter、Prometheus、node-exporter、告警、Grafana 一步一步接上，親眼看到流量曲線往上衝、踩到 node-exporter 的 namespace 坑、看到告警 Pending → Firing。

**非目標：** 學生不寫任何程式碼（取代原本「在 app.py 加 Counter」的要求）。不教 Grafana 操作。

**做法（使用者 2026-12-01 定案）：**
- 新增在 `main` 的 `nginx-lab/`，原本的選課版留在原位不動（講師 trace 示範仍用它）。
- Nginx 和所有元件都跑在 Docker 裡，每個人的環境一樣。
- 學生拉下來就有：能跑的 Nginx（`stub_status` 已開在 8081）、`compose.yaml` 裡標好位置的 TODO 註解、做好的 Grafana 儀表板。
- 學生要動手的：在 `compose.yaml` 的 TODO 下貼服務；照講義**新建** `prometheus/prometheus.yml`、`prometheus/alerts.yml`。
- 講義是主要教材（使用者貼進 HackMD）；每一步的完成檔放在 `solution` 分支的 `nginx-lab/steps/` 當紀錄。

**我做的決定：**
- 單一 `compose.yaml`，只有 Grafana 用 `include:`（取消兩行註解即可）。
- Nginx 映像用 NGINX 官方在 `public.ecr.aws` 的版本，避開 Docker Hub 匿名下載次數限制；exporter 用 NGINX 官方的 `ghcr.io/nginx/nginx-prometheus-exporter`。
- 改設定後用 `docker compose restart prometheus`，不用 `/-/reload`：設定錯時容器直接 `Exited`，`logs` 會指出檔名和行號，比 reload 的模糊錯誤好查。
- 告警用 `nginx_up == 0`，不用 `up{job="nginx"}`（Nginx 掛掉時 exporter 還活著，`up` 仍是 1）；講義把這點做成思考題。
- 流量用一行 `curl` 迴圈，不另寫 loadgen。
- `prometheus/` 資料夾預先放一個 README，避免學生還沒建檔就啟動時 Docker 以 root 身分自動建立資料夾。

**驗證：** `nginx-lab/scripts/verify-steps.sh` 在乾淨 Ubuntu 24.04 VM 上依序套用每一步，24/24 通過；另做彩排學生一輪。
