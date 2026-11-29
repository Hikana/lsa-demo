# 講師示範：用 trace 找出延遲花在哪

這個示範只給講師在課堂上展示，學生不用跑。示範用 trace 看一次請求的每一步各花了多少時間。

## 前置條件

- 在專案根目錄操作，主 `compose.yaml` 要已經 include 好 `app`、`prometheus`、`node-exporter`、`grafana`（用 `solution` 分支最省事）。Grafana 必須在，因為示範會替它加 Tempo datasource。
- `loadgen` 不用另外 include，覆寫檔已經帶了。

## 啟動

```bash
# 尖峰提早到 10 秒後開始，持續 120 秒（可用環境變數調整；覆寫檔裡 `PEAK_RPS` 預設為 30，不是 loadgen 原本的 50）
PEAK_START_S=10 PEAK_DURATION_S=120 PEAK_RPS=30 \
  docker compose -f compose.yaml -f demo/o11y/compose.override.yaml up -d --build
```

這會用 `demo/o11y/Dockerfile.app` 重建 `app`（加上 OpenTelemetry，以 `opentelemetry-instrument gunicorn ...` 啟動），並多開 `otel-collector` 與 `tempo`。

為什麼檔案裡的路徑是 `./demo/o11y/...` 而不是 `./...`：用多個 `-f` 疊檔時，Compose 以第一個檔案所在的目錄當專案目錄，後面檔案裡的相對路徑也從那裡解析（Compose 官方文件〈Merge Compose files〉也是這樣寫的），所以覆寫檔的路徑都以專案根目錄為基準。

## 在 Grafana 找出慢的 trace

1. 開 http://localhost:3000 → 左側 Explore（覆寫檔已設 `GF_USERS_VIEWERS_CAN_EDIT=true` 讓匿名 Viewer 能用 Explore；若仍看不到，在覆寫檔的 grafana 加 `GF_AUTH_ANONYMOUS_ORG_ROLE: Editor`）。
2. 資料來源選 Tempo，查詢類型選 TraceQL，輸入：

   ```
   { duration > 2s }
   ```

3. 等尖峰開始約 10 秒後執行，點進任何一筆 `POST /enroll` trace，展開各個 span 看時間。

講解內容與台詞在 `solution` 分支的 `docs/demo-script.md`。

## 注意事項

- gunicorn 搭 `opentelemetry-instrument` 是在主行程初始化 SDK，之後才 fork worker。為了避開 fork 前建立 gRPC 連線的風險，app 改用 OTLP over HTTP（`http/protobuf`，collector 4318 port）。這個組合已在 Ubuntu 24.04 + Docker 29 上實測：trace 送得到 Tempo，`{ duration > 2s }` 查得到 `POST /enroll`；匿名 Viewer 也看得到 Explore。不要加 `--preload` 或增加 worker 數，除非重新驗證。
- Grafana 改用 `demo/o11y/grafana-provisioning/`（包含 Prometheus 與 Tempo 兩個 datasource 以及相同的 dashboard provider），透過 `GF_PATHS_PROVISIONING` 指過去，不會動到學生的 `grafana/provisioning/`。
- 學生版的 `app`、`prometheus`、`grafana` 只綁 `127.0.0.1`。覆寫檔用 `ports: !override` 把這三個改成聽所有網卡（8000、9090、3000），講師才能從教室其他電腦或投影機連進來。`!override` 需要 Docker Compose 2.24.4 以上。
- Tempo 儲存是容器內暫存，重建容器後 trace 會消失。
- 這個目錄不影響學生的 `app/` 與主 `compose.yaml`。

## 收尾

```bash
docker compose -f compose.yaml -f demo/o11y/compose.override.yaml down
```

要回到學生版的 `app`，必須再跑一次正常的 `docker compose up -d --build`（`--build` 不能省，否則還是用示範版 image）。
