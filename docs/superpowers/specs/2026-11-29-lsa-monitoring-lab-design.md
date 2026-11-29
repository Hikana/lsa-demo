# LSA Monitoring Lab 組合包：設計文件

- 日期：2026-11-29
- 依據：使用者的 handoff v2（`2-o11y-lab-handoff.md`）、HackMD 講義（https://hackmd.io/c7iCnp0wQbOilp-mSIXZHA），以及 11/28–29 對話中做的決定
- 標記「〔Claude 的決定〕」的項目是我自己拍板的，使用者可以推翻

## 1. 目的

12/10 的 LSA 課程（3 小時）教 monitoring 和 o11y，學生是資管系大學部，沒學過 monitoring，也沒用過 Grafana。

這個組合包負責課程的動手部分。學生要做到兩件事：

1. **動手**：自己把 btop、Prometheus、node-exporter 裝起來並用過一輪，同時在選課服務的程式碼裡親手加出第一個 metric，看見「指標是從應用程式長出來的」。
2. **觀念**：先體會 monitoring 能抓到已知問題（服務掛了，告警會響），再看到抓不到的未知問題（熱門課加選偶爾要等 3 秒，告警卻不響），用這個缺口帶出 o11y。

整門課的主線都是講義前言的故事：「加退選開放時，一部分同學加選要等 3 秒，但 CPU、記憶體都正常」。

## 2. 目標、非目標、反目標

**目標**
- 學生在自己的 Ubuntu 24.04 筆電上，只照講義的字面一步一步做，就能完成全部步驟。
- 學生一定要親眼看到 loadgen 打進來之後，Counter 的曲線往上衝（使用者指定為必做）。
- 學生親自踩到「node-exporter 跑在容器裡」的坑，並且理解正確的成因。
- 講師能在 pve-730-a 的 demo 機上，用 trace 找出那 3 秒花在哪一步。

**非目標**
- 學生不學 Grafana 操作，只在最後看一眼現成的儀表板。
- 學生不裝 Zabbix（只講觀念），也不裝任何 tracing 元件。
- 選課服務不需要真實邏輯，資料全放在記憶體，不接資料庫。

**反目標**（就算功能都正常，出現這些仍算失敗）
- 學生把時間花在除錯 YAML 縮排或 Python 語法，觀念反而沒學到。
- 坑的成因講錯，例如說成「容器隔離了所有資源」。
- 學生光讀 `app.py` 就看出 3 秒的 bug，未知問題就不再「未知」。
- 學生拿到的 repo 裡直接附有解答。

## 3. 限制

- 學生環境：自己的筆電，Ubuntu 24.04，有 sudo，以終端機裝 **Docker Engine**（無 GUI、不用 Docker Desktop）。主檔用到 `include:`，Docker Compose 版本必須 ≥ 2.20。
  - 〔Claude 的決定〕講義指定 Docker 官方的 docker-ce apt repo 安裝步驟（rootful）。snap 版和 rootless 模式都會改變 `pid: host`、`/:/host` 掛載和 `host-gateway` 的行為，坑的實驗就不成立，所以講義要明確排除這兩種，並在第 0 步附一個檢查指令（`docker info` 確認不是 rootless、`snap list docker` 應找不到）。彩排範本也用相同的裝法。
- 上課網路：全班約 40 人，用學校網路，很可能共用同一個對外 IP。學生是否要課前準備還沒決定，所以設計必須在「沒有課前準備」的情況下也能跑。
- 映像來源：〔Claude 的決定〕Docker Hub 匿名下載的次數限制是每個 IP 每 6 小時約 100 次，所以盡量避開：Prometheus 和 node-exporter 用 `quay.io/prometheus/*`，`python` base image 用 `public.ecr.aws/docker/library/python`，只剩 Grafana 從 Docker Hub 拉（40 人共 40 次）。講義另附一段「課前準備（選做）」：`docker compose pull` 和 `docker compose build`。
- 執行環境：Claude 有 pve-730-a 的 root SSH（`ssh pve730a`），可以自己建範本和 VM：儲存用 `local-lvm`，網路接 `vmbr0`（DHCP），本機已有 Ubuntu 24.04 cloud image。彩排 agent 從 hikana-agent 用 SSH 進彩排 VM。
- 解答不放進 repo，寫在講義裡，講到哪裡就揭曉到哪裡。學生 clone 的 repo 只是填空的答題卷。
- 12/10 前要完成，而且要先開過 2 次助教會議和 1 次老師定案會。使用者的目標是 11/29 起 2～3 天內寫好並跑完彩排。
- handoff 對 node-exporter 坑的推論還沒實測，一切以 24.04 上的實測結果為準。

## 4. 考慮過的做法

| 項目 | 做法 | 取捨 | 結果 |
|---|---|---|---|
| 模組化方式 | A. 主 `compose.yaml` 用 `include:`，每一步多加一行 | 主檔本身就是「裝了什麼」的清單；需要 Compose ≥ 2.20 | **採用**（使用者要求「看得見裝了什麼」） |
| | B. Compose profiles | 一個大檔，看不出一步一步長出來 | 不採用 |
| | C. 每一步一個資料夾 | 重複很多，學生不知道該用哪個 | 不採用 |
| 解答版 | 寫在講義裡，講到哪揭曉到哪 | 學生 repo 保持乾淨；需要另外一份完成版供驗證 | **採用**（使用者決定） |
| Trace 示範 | 學生 repo 附 `demo/o11y/`，講師在 demo 機上用 | 學生課後也能自己試；一份程式碼，不會跟學生版分岔 | **採用**〔Claude 的決定：放進學生 repo，但標明「講師示範用，上課不用做」〕 |
| | 另開一個講師專用 repo | 兩邊的程式碼會慢慢各改各的 | 不採用 |
| 彩排環境 | 在 pve-730-a 上用 cloud-init 範本，每輪複製一台全新 VM | 有真的 systemd，建立只要幾十秒；不是桌面版 | **採用**〔Claude 的決定，取代 handoff 提到的 multipass〕 |

## 5. 組合包結構

```
lsa-monitoring-lab/                 學生 clone 的 repo
├── README.md                       怎麼開始，指向講義
├── compose.yaml                    主檔：include 清單，一開始只有 app
├── app/
│   ├── Dockerfile
│   ├── requirements.txt            flask、gunicorn、prometheus_client、opentelemetry-api
│   ├── app.py                      ← TODO：Counter 和 /metrics
│   └── enroll_rules.py             擋修檢查；藏有 3 秒 bug，學生不用打開
├── prometheus/
│   ├── compose.yaml
│   ├── prometheus.yml              ← TODO：scrape 設定
│   └── alerts.yml                  ← TODO：服務掛掉 30 秒就告警
├── node-exporter/
│   ├── compose.naive.yaml          天真版（直接給，會踩坑）
│   └── compose.yaml                ← TODO：修正版（附提示）
├── loadgen/
│   ├── compose.yaml                現成的
│   └── loadgen.py                  模擬「九點選課開放」的搶課高峰
├── grafana/
│   ├── compose.yaml                現成的，加一行 include 就能看
│   └── provisioning/               datasource 和一張預先做好的儀表板
└── demo/o11y/                      講師示範用（OTel Collector、Tempo、儀表板）
```

另外有一份「完成版」用來驗證和彩排：放在同一個公開 repo 的 `solution` 分支（使用者決定：放在自己的 GitHub 帳號、公開，學生找得到也沒關係）。`main` 是學生的答題卷；`solution` 從 `main` 分出來，只多了填好的 TODO。之後 `main` 有改動，就 merge 進 `solution`。

### 5.1 選課服務（`app/`）

- 使用 Python 3.12、Flask，以 gunicorn 跑（多個 worker thread，loadgen 打進來才不會整個卡死）。對外開 8000 port。
- 端點：
  - `GET /`：一個簡單的 HTML 頁面，列出課程，每門課有一個「加選」按鈕。
  - `POST /enroll`：參數為 `course_id`、`student_id`，回傳成功或額滿。
  - `GET /metrics`：學生的 TODO，一開始不存在。
- 課程有 5 門左右，其中一門是熱門課（例如「通識：人工智慧導論」）。名額設得夠大，讓高峰期間大部分加選都成功，也會有一些額滿。
- **學生的 TODO（約 4 行，附提示）**：
  1. `from prometheus_client import Counter, make_wsgi_app`（提示直接給）
  2. 定義 `ENROLL_TOTAL = Counter("course_enroll_total", "...", ["course", "result"])`（提示給名稱和 label，學生自己寫完整行）
  3. 在加選處理函式裡加 `ENROLL_TOTAL.labels(course=..., result=...).inc()`
  4. 把 `/metrics` 掛上去（一行 `DispatcherMiddleware`，提示直接給）
- 解答完成後，`/metrics` 會出現 `course_enroll_total{course="...",result="success"} N`，對應講義裡 `http_requests_total{page,status}` 的「名稱、標籤、數值」三個部分。
- **3 秒的 bug**：放在 `enroll_rules.py` 的 `check_prerequisite()`，只有加選熱門課、而且學號屬於某一群人（例如延畢生）時，才會 sleep 2.5～3 秒，約影響 3 成的熱門課請求。學生的 Counter 只計次數、不計時間，所以看不到；服務沒掛、CPU 也沒動，告警不會響。
- `enroll_rules.py` 用 `opentelemetry-api` 包出一個 `check_prerequisite` span。沒有裝 SDK 時這是 no-op，學生的環境完全不受影響。

### 5.2 Prometheus（`prometheus/`）

- 用官方 image，對外開 9090 port，掛載 `prometheus.yml` 和 `alerts.yml`，並設 `extra_hosts: host.docker.internal:host-gateway`（事先寫好，留給第 5 步用）。
- `prometheus.yml` 的 TODO：一個 `job_name: course-app`，`targets: ["app:8000"]`，`scrape_interval: 5s`。
- node-exporter 的 job 是第二個 TODO〔Claude 的決定〕：第 4 步學生自己照著 course-app 的寫法，加上 `job_name: node`、`targets: ["node-exporter:9100"]`；第 5 步再把 target 改掉。repo 裡只放註解提示，不放答案。
- `alerts.yml` 的 TODO：`up{job="course-app"} == 0`，`for: 30s`。
- 所有練習都在 Prometheus 網頁裡做：Graph、Targets、Alerts 三個頁面。

### 5.3 node-exporter 的坑（`node-exporter/`）

- **天真版**（`compose.naive.yaml`，直接給學生）：一般容器，接在預設的 bridge 網路，Prometheus 用 `node-exporter:9100` 抓。
- **對照實驗**：學生把 Prometheus 查到的值，和筆電上 `nproc`、`free -h`、`df -h /`、`ip -br a` 的結果，並排填進講義的對照表：

  | 項目 | 筆電指令 | PromQL | 預期（待實測） |
  |---|---|---|---|
  | CPU 數 | `nproc` | `count(node_cpu_seconds_total{mode="idle"})` | 相同 |
  | 記憶體總量 | `free -h` | `node_memory_MemTotal_bytes` | 相同 |
  | 根目錄大小 | `df -h /` | `node_filesystem_size_bytes{mountpoint="/"}` | 不同（看到的是容器的 overlay） |
  | 網卡 | `ip -br a` | `node_network_info` | 不同（只看得到容器自己的 eth0） |

- **成因**（講義要寫對）：容器不是 VM，namespace 只隔離了一部分 kernel 視角。`/proc/stat`、`/proc/meminfo` 沒有 namespace，所以值和整台筆電一樣；檔案系統受 mount namespace 影響，網卡受 network namespace 影響，所以跑掉了。
- **修正版**（`compose.yaml`，TODO 附提示）：`network_mode: host`、`pid: host`、掛載 `/:/host:ro,rslave`，並加 `--path.rootfs=/host`。
- **第二個坑**（使用者決定：當 TODO，附一句提示）：改成 host network 之後，Prometheus 用 `node-exporter:9100` 就連不到了，要改成 `host.docker.internal:9100`。學生會在 Targets 頁看到 DOWN，順著提示改好。這一步本身也在教「容器的網路和主機的網路不一樣」。
- 表中「預期」一欄、以及 ufw 會不會擋住 bridge 連到 host 的 9100 port，都要在 24.04 上實測，再把講義改成實測結果。

### 5.4 loadgen（`loadgen/`，必做）

- 一個 Python 容器，跑兩個階段：
  1. 平常：每秒幾個請求，大部分是查詢，偶爾有加選。
  2. 「九點開放」：持續約 3～5 分鐘，每秒約 50 個加選請求，集中在熱門課，學號混入會觸發 bug 的那群人。
- 學生只要加一行 include，再 `docker compose up -d`。之後在 Prometheus 查 `rate(course_enroll_total[1m])`，就能看到曲線往上衝。
- 階段時間和速率用環境變數控制，講師可以在 demo 機上縮短。

### 5.5 Grafana（`grafana/`）

- 加一行 include 就會啟動，以匿名唯讀模式開放，datasource 和儀表板都事先 provision 好。
- 儀表板放：每秒加選數（分課程）、加選成功與額滿比例、服務是否在線（`up`），以及筆電的 CPU、記憶體。
- 〔Claude 的決定〕儀表板**不放延遲**，否則學生會在 monitoring 階段就看到 3 秒，o11y 的鋪陳就破了。

### 5.6 講師 trace 示範（`demo/o11y/`）

- `demo/o11y/compose.yaml` 用 `include` 疊在主檔上，內容包括：
  - 覆寫 app 的啟動指令，改用 `opentelemetry-instrument` 跑（demo 才裝 SDK，用另一個 image tag 或 override 的 build）。
  - OTel Collector 和 Tempo。
  - Grafana 加一個 Tempo datasource。
- 示範流程：loadgen 跑起來 → 在 Grafana 的 Explore 搜尋 Tempo，找出一筆約 3 秒的 `/enroll` trace → 看到 `check_prerequisite` span 佔了約 2.8 秒 → 回到前言的故事。
- 只在 pve-730-a 的 demo 機上跑。學生 repo 雖然附有這個資料夾，但上課不用執行。

## 6. 教學順序和時間（3 小時課程中的動手部分）

| 步驟 | 內容 | 學生做什麼 | 估計時間 |
|---|---|---|---|
| 0 | `apt install btop`，看筆電當下的狀態；檢查 Docker 和 Compose 版本 | 操作、觀察 | 10 分 |
| 1 | `git clone`，`docker compose up -d`，打開選課網頁點一點 | 照做 | 5 分 |
| 2 | 在 `app.py` 加 Counter 和 `/metrics`，rebuild 後看 `/metrics` | **改程式** | 15 分 |
| 3 | include Prometheus，填 scrape 設定，在 Targets 頁看到 UP，下第一條 PromQL | **填 TODO** | 15 分 |
| 4 | include 天真版 node-exporter，加 scrape job，填對照表 | **填 TODO**、填表 | 15 分 |
| 5 | 換成修正版，處理第二個坑 | **填 TODO** | 10 分 |
| 6 | include loadgen，看 `rate(course_enroll_total[1m])` 往上衝（**必做**） | 加一行、觀察 | 10 分 |
| 7 | 填 alert rule，`docker compose stop app`，看 Pending 變 Firing；故事上當作「搶課高峰把服務打掛」 | **填 TODO** | 10 分 |
| 8 | include Grafana，看一眼正式環境長什麼樣 | 加一行 | 5 分 |
| — | 講師用 trace 示範 3 秒的 bug（學生只看） | — | 10 分 |

動手部分合計約 95 分鐘，其餘時間是講課（Golden Signals、Zabbix 對比、o11y 觀念）。時間不夠時依序砍：第 8 步改由講師展示 → 第 5 步直接看解答 → 第 7 步改由講師示範。第 6 步一定保留。

## 7. 要交付的東西

1. 學生 repo：`lsa-monitoring-lab/`，結構如第 5 節。
2. 完成版：講師私有，用來驗證。
3. **講義的 Lab 段落草稿**：Markdown 格式，每一步寫清楚要打的指令、預期看到什麼、解答（寫成 HackMD 可折疊的 spoiler），交給使用者貼進 HackMD〔Claude 的決定：由我起草〕。彩排時就照這份草稿的字面做。
4. pve-730-a 上的兩樣東西：
   - Ubuntu 24.04 cloud-init 範本：每輪彩排從它複製一台新的 VM。
   - 講師 demo VM：跑完成版加上 `demo/o11y/`。

   VMID 避開 700～722 和 3000 以上（學生 VM），新的 VM 用 1xx〔Claude 的決定〕。
5. 彩排報告：2～3 輪，列出「學生會卡在哪」，每一項附步驟、錯誤訊息，以及學生對那句話的理解。

## 8. 驗收

- 在乾淨的 24.04 VM 上，用完成版從第 0 步跑到第 8 步，全部能動。坑的對照表要填上實測值。
- 彩排：subagent 扮演完全不懂 monitoring 的資管系學生，只照講義草稿的字面做，卡住就停並回報。每輪做完刪掉 VM 重開，在第一次助教會議前跑完 2～3 輪。
- 講師 demo 機上的 trace 示範能找到那個約 3 秒的 span。

## 9. 留給實作者決定的

- 課程名稱、學號格式、HTML 長相。
- loadgen 的具體速率，以「Prometheus 圖上看得出明顯尖峰」為準。
- image 版本：釘在當下的穩定版，不用 `latest`。
- demo 用的 Grafana 和學生版是否共用同一個 compose 模組（建議共用，demo 只加 Tempo datasource）。
