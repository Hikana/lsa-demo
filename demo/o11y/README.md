# 講師示範：用 trace 找出延遲花在哪

這個示範只給講師在課堂上展示，學生不用跑。它揭曉講義開場故事裡那個「九點尖峰時有人要等三秒」的延遲到底卡在哪一步。

## 前置條件

- 在專案根目錄操作，主 `compose.yaml` 要已經 include 好 `app`、`prometheus`、`node-exporter`、`grafana`（用 `solution` 分支最省事）。Grafana 必須在，因為示範會替它加 Tempo datasource。
- `loadgen` 不用另外 include，覆寫檔已經帶了。

## 啟動

```bash
# 尖峰提早到 10 秒後開始，持續 120 秒（可用環境變數調整）
PEAK_START_S=10 PEAK_DURATION_S=120 PEAK_RPS=30 \
  docker compose -f compose.yaml -f demo/o11y/compose.override.yaml up -d --build
```

這會用 `demo/o11y/Dockerfile.app` 重建 `app`（加上 OpenTelemetry，以 `opentelemetry-instrument gunicorn ...` 啟動），並多開 `otel-collector` 與 `tempo`。

為什麼檔案裡的路徑是 `./demo/o11y/...` 而不是 `./...`：用多個 `-f` 疊檔時，Compose 以第一個檔案所在的目錄當專案目錄，後面檔案裡的相對路徑也從那裡解析（Compose 官方文件〈Merge Compose files〉也是這樣寫的），所以覆寫檔的路徑都以專案根目錄為基準。

## 在 Grafana 找出慢的 trace

1. 開 http://localhost:3000 → 左側 Explore（匿名使用者是 Viewer，若 Explore 看不到，用 http://localhost:3000/login 以 admin 登入，或把 `GF_AUTH_ANONYMOUS_ORG_ROLE` 暫時改成 `Admin`）。
2. 資料來源選 Tempo，查詢類型選 TraceQL，輸入：

   ```
   { duration > 2s }
   ```

3. 等尖峰開始約 10 秒後執行，點進任何一筆 `POST /enroll` trace。
4. 指給學生看：在整條 trace 裡，`check_prerequisite` 這個 span 就占了約 2.5 到 3 秒，其他部分幾乎是 0。延遲就卡在這一步，不在網路，也不在 CPU。

想只看某一類請求：`{ name = "check_prerequisite" && duration > 2s }`。

## 講課台詞

> 一開始我們說，九點一到，有同學回報選課要等三秒。你們用 Prometheus 看到流量變多了、CPU 也有升，但 metric 只告訴我們「整體」怎麼樣，沒告訴我們「這一次請求」的三秒花在哪。
> 現在換另一種眼睛：trace。它把一次請求拆成一段一段的 span。大家看這條，整個 `/enroll` 三秒，其中 `check_prerequisite` 就吃掉了快三秒，這才是同學等待的真正原因。
> 所以 metric 幫我們發現「有問題」，trace 幫我們找到「問題在哪一步」。

## 注意事項

- gunicorn 搭 `opentelemetry-instrument` 是在主行程初始化 SDK，之後才 fork worker；OpenTelemetry SDK 1.27.0 的 BatchSpanProcessor 會在 fork 後重建背景執行緒，所以 `--workers 1 --threads 64` 可以正常送出 trace。不要加 `--preload` 或增加 worker 數，除非重新驗證。
- Grafana 的 provisioning 目錄是唯讀掛載，Docker 為了在裡面掛上 `tempo.yaml` 可能會在主機的 `grafana/provisioning/datasources/` 留下一個空的 `tempo.yaml`，這是未追蹤的雜檔，示範完可以刪掉（見下一節）。
- Tempo 儲存是容器內暫存，重建容器後 trace 會消失。
- 這個目錄不影響學生的 `app/` 與主 `compose.yaml`。

## 收尾

```bash
docker compose -f compose.yaml -f demo/o11y/compose.override.yaml down
rm -f grafana/provisioning/datasources/tempo.yaml   # 若 Docker 留下空檔
```

之後用正常的 `docker compose up -d --build` 會重新 build 回學生版的 `app`。
