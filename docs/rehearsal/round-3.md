# 彩排第 3 輪（最終輪）

- 角色：沒有 monitoring 背景的資管系學生，先在家做完「課前準備」，上課做第 0～8 步，用 nano 編輯，只犯一般細心讀者會犯的錯。
- 環境：VMID 118 `lsa-rehearsal-3`，2 核 / 4 GB / 40G，Ubuntu 24.04.5。repo 用 `main` bundle，講義的 clone 指令唯一改動：`git clone -b main ~/lab-main.bundle lsa-monitoring-lab`。
- 方法限制：沒有瀏覽器，所有網頁畫面以 VM 內 HTTP API 取代，標「UI 未驗證」。編輯檔案是用 python/sed 模擬 nano（學生實際輸入的內容，非 spoiler）。**沒有打開任何解答 spoiler，沒有看 repo 檔案以外的東西**（只讀了 `app.py`、`prometheus.yml`、`node-exporter/compose.yaml`、`alerts.yml` 這幾個講義要學生打開的檔案）。
- 計時說明：「實測」是指令在 VM 上實際花的牆鐘時間（網路為 PVE 內網，很快）。人類閱讀、打字、瀏覽器操作的時間無法實測，下表「人類估計」是依動作數量保守估的，**不是實測**。

## 一、課前準備（在家）

| 項目 | 實測 | 備註 |
|---|---|---|
| 0-2 安裝 Docker（8 行貼上） | 35 秒 | 輸出末尾出現 kernel 重開機提示（見卡點 N-1） |
| 0-3 三項檢查 | 即時 | `docker compose version` = v5.8.1；`docker info` = `29.10.1 [name=apparmor,profile=default name=seccomp,profile=builtin name=cgroupns]`（與講義範例**完全一致**）；`snap list docker` = `error: no matching snaps installed` |
| clone | 即時 | 無警告（bundle 假象不再出現，因為加了 `-b main`） |
| `docker compose build` | 25 秒 | 只建了 app |
| 三個 `docker pull` | 63 秒 | `Status: Downloaded newer image ...` 在倒數第二行，最後一行是映像名稱，與講義括號說明相符 |

合計約 2 分鐘（VM 內網；教室網路慢很多，這正是課前準備的價值）。

## 二、上課各步驟

| 步驟 | 狀態 | 實測（指令） | 人類估計 | 講義 |
|---|---|---|---|---|
| 0 | 通過 | 13 秒（btop 安裝 + 三項檢查重跑） | 6～8 分 | 10 分 |
| 1 | 通過 | 6 秒（映像都已在） | 2～3 分 | 5 分 |
| 2 | 通過 | 6 秒（build 快取命中） | 10～14 分 | 15 分 |
| 3 | 通過 | 13 秒 | 10～14 分 | 15 分 |
| 4 | 通過 | 12 秒 | 12～18 分 | 15 分 |
| 5 | 通過 | 22 秒 | 8～12 分 | 10 分 |
| 6 | 通過 | 114 秒（含 110 秒等尖峰） | 6～8 分 | 10 分 |
| 7 | 通過 | 70 秒（含等 FIRING 30 秒） | 8～10 分 | 10 分 |
| 8 | 通過 | 23 秒（Grafana 就緒 ~20 秒） | 3～5 分 | 5 分 |

上課部分的指令牆鐘合計約 4.5 分鐘；講義合計 95 分鐘（不含講師示範）。人類估計總計約 65～92 分鐘，與講義相符、略有餘裕，**前提是學生真的做了課前準備**。沒做的話，第 1 步（clone + build）和第 3/4/8 步（pull 三個映像，Grafana 映像 1.96 GB）在教室網路下會明顯超時，第 1 步 5 分鐘和第 3、8 步各自會暴增。

### 步驟 0（btop、Docker）
- 狀態：通過。時間見上表。
- 卡點：
  - N-2（低）「記下記憶體總量（btop 的 Total）」btop 顯示的是 GiB（例如 3.82 GiB），第 4 步填表卻要比 `free -b` 的 bytes。講義說「第 4 步會用到」，但第 4 步表格並沒有用到這兩個數字（只在解答成因裡說「和第 0 步記下的數字一致」）。學生會困惑「我記的數字要放哪」。
  - 已知：kernel 重開機提示（輪 1、輪 2 皆有）。
- 建議：第 0 步改成「記下來，等一下對照 `nproc`、`free -b` 看看是否一致」，或直接刪掉這兩格填空。
- UI 未驗證：btop 畫面。

### 步驟 1
- 狀態：通過。課前做過 clone，所以 `git status` 乾淨，`docker compose up -d` 只花 6 秒。
- N-3（中）銜接問題：「如果課前已經 clone 過，跳過 clone，直接 `cd`」這句話放在 clone 程式碼區塊的**下面**。習慣照上往下貼的學生會先貼 `git clone`，得到：
  ```
  fatal: destination path 'lsa-monitoring-lab' already exists and is not an empty directory.
  ```
  對 IM 學生來說是個嚇人的 `fatal`（實測 rc=128），講義沒有對應說明。
- 建議：把「課前已經 clone 過」的提示移到程式碼區塊**上方**，並加「如果看到 `already exists`，代表已經 clone 過了，直接 `cd ~/lsa-monitoring-lab` 就好」。
- 已知：`✔` 不一定出現（輪 1 D-6）；實測輸出為 `Container lsa-monitoring-lab-app-1 Started`，無 `✔`。
- UI 未驗證：http://localhost:8000 表格、加選結果。API：POST 回 `{"result":"success"}`，`/metrics` 回 404（與 2-1 一致）。

### 步驟 2
- 狀態：通過。TODO 1、4 另起新行照抄；TODO 2 寫 `Counter("course_enroll_total", "enroll count", ["course", "result"])`；TODO 3 縮排 4 格。`docker compose ps -a` 為 `Up`，`/metrics` 輸出 `course_enroll_total{course="IM201",result="success"} 1.0`，與講義預期一致。
- 另確認 Dockerfile 是 `--workers 1`，所以多次 `curl /metrics` 數字穩定，不會因多 worker 而忽大忽小。
- 卡點：無新增。（輪 2 已補 `Exited` 說明，這次講義第 309 行確實有。）

### 步驟 3
- 狀態：通過。把 job 接在 TODO 1 註解之後、`scrape_configs:` 底下，縮排 2 格；reload 無輸出；約 8 秒內 `up{job="course-app"}` = 1，`course_enroll_total` 有資料。
- 卡點：無新增。3-2 的警告框「檔案裡已經有 `scrape_configs:`」讀起來清楚。
- UI 未驗證：Targets 綠色 UP。

### 步驟 4
- 狀態：通過。新增 `node` job 接在 `course-app` 下，縮排一致；兩個 target 都 UP。
- 對照表實測：

  | 項目 | 筆電 | Prometheus | 一樣嗎 |
  |---|---|---|---|
  | CPU 數 | 2 | 2 | 一樣 |
  | 記憶體 | 4106076160 | 4106076160 | 一樣 |
  | 根目錄 | 40483942400 | 0 列（Empty query result） | 不一樣 |
  | 網卡 | 7 張，eth0 MAC `bc:24:11:5d:d1:67` | 2 條（lo、eth0），eth0 MAC `e6:3d:7f:7a:95:6d` | 不一樣 |

  拿掉 `{mountpoint="/"}` 後剩 `/etc/hostname`、`/etc/hosts`、`/etc/resolv.conf` 三條，與講義解答一致。
- 卡點：N-4（低）人類時間風險：4-2 要在 UI 打 4 條 PromQL、讀 label、填 4 列 × 3 欄，加上思考「為什麼」，我估 12～18 分，可能超出 15 分。這是講義最容易超時的一步。
- UI 未驗證：Targets 頁、Table 分頁。

### 步驟 5
- 狀態：通過。四行設定照 TODO 補上，天真版註解回去、修正版取消註解，`docker compose up -d`；約 10 秒後 `node` DOWN，錯誤字串與講義**完全一致**：`Get "http://node-exporter:9100/metrics": dial tcp: lookup node-exporter on 127.0.0.11:53: server misbehaving`。改成 `host.docker.internal:9100` 後 reload，約 7 秒內 UP。`sudo ufw status` 為 `inactive`，ufw 疑難排解未觸發。
- 5-4：根目錄 `{mountpoint="/"}` 查得到 1 條（`/dev/sda1`，大小與 `df -B1 /` 相同）；`node_network_info` 6 條，`ip -br link` 也是 6 張（naive 容器移除後少了一張 veth），lo、eth0、docker0 的 MAC 完全相同。舊的 `node-exporter:9100` series 沒有殘留（與輪 1 一致）。
- 卡點：無新增。

### 步驟 6
- 狀態：通過。log 為 `[平常] 目前每秒 2 筆（過去 10 秒：有回應 20、失敗 0）`，約 60 秒後轉成 `[九點開放] 目前每秒 50 筆（...）`，與講義格式吻合。尖峰約 50 秒時 `sum(rate(...[1m]))` ≈ 41，各課：GE101 24.2、其他約 4.3，GE101 最高，符合「40～50」與「熱門課衝最高」。
- 觀察：loadgen 映像要到這一步才第一次 build（課前 `docker compose build` 因為 loadgen 還沒被 include，沒有建它）。因為 Python 基底映像已在，只花幾秒，**不構成問題**，但課前準備的敘述「把之後會用到的映像下載好」不完全涵蓋 loadgen。若 python 基底沒下載到（例如學生課前用的是舊版 repo），上課還是會下載。
- 時間風險：第 6 步有約 60 秒的固定等待，加看 log、查兩條 PromQL、切 Graph，6～8 分合理。
- UI 未驗證：Graph 曲線形狀。

### 步驟 7
- 狀態：通過。把 `rules: []` 改成 `rules:`，規則接在註解後縮排 6 格，reload 無輸出。
- 時序實測：停服務後約 2 秒 PENDING，30 秒 FIRING；`docker compose start app` 後約 12 秒回到 inactive。
- N-5（低）reload 完立刻看，規則狀態是 `unknown`（API），不是 `inactive`；Alerts 頁在第一次評估（最多 5 秒）之前可能不顯示狀態徽章。講義說「看到 INACTIVE（綠色）」，學生若 reload 後馬上開頁面可能看不到綠色徽章而擔心。UI 未驗證，此為由 API 推測。
- 已知：PENDING 約 3 秒（輪 1 D-4），這次實測約 2 秒，講義已寫「3～10 秒」。
- UI 未驗證：Alerts 頁顏色。

### 步驟 8
- 狀態：通過。加入 grafana 那行、`docker compose up -d`、`docker compose restart loadgen`。Grafana 約 21 秒後 `/api/health` 回 200（前 6 次輪詢為連線失敗，與講義「10～20 秒」略有差距，約多 1～2 秒）。API 確認儀表板「選課系統」存在，5 張圖標題與講義完全一致；底層查詢有資料（加選速率 ≈ 17、CPU ≈ 39%、記憶體有值）。
- 卡點：無新增。
- UI 未驗證：5 張圖實際顯示。

## 三、課前準備 → 上課 銜接

整體順暢：映像（app、prometheus、node-exporter、grafana、python 基底）都已在本機，上課各步 `up -d` 都是秒級，沒有任何一步需要重做或發現漏做。具體檢查：

1. 課前做的 0-2、0-3 與 clone，上課第 0 步「如果你已經裝過 Docker，直接跳到 0-3」，第 1 步「如果課前已經 clone 過，跳過 clone」，路徑清楚，不需重做 Docker 安裝。
2. **漏掉的**：課前只指到「0-2 安裝 Docker」和「0-3 檢查」，不含 0-1（btop）。這是對的（btop 本來就是上課要做的），上課第 0 步仍會帶學生做 0-1。沒有缺漏，但見 N-1。
3. **重做的**：0-3 三項檢查在上課要再看一次嗎？講義 0-2 的警告框說「已經裝過就直接跳到 0-3」，所以學生會再跑一次 0-3（實測 13 秒），不浪費。
4. `usermod -aG docker` 的效果：在家 `newgrp docker` 只對當時那個終端機有效。隔天上課開新終端機，群組已生效（我用新 SSH 連線模擬），沒有 `permission denied`。若學生在家沒登出再登入、也沒用 `newgrp`，上課會遇到 permission denied，0-3 疑難排解有涵蓋。
5. 課前 `docker compose build` 只涵蓋 app，不含 loadgen（見步驟 6 觀察）；其餘三個映像名稱、tag 與上課 compose 實際使用的完全相同，沒有重複下載。
6. N-3：課前已 clone 但上課又貼 clone，會得到 `fatal ... already exists`。
7. N-6（低）課前 clone 的 repo 之後若助教有修正（例如修講義指到的檔案），學生沒有 `git pull` 的指示。這輪不會發生（同一份 bundle），屬於流程風險，不是這輪看到的錯誤。

## 四、新卡點清單（嚴重度由高到低）

1. **N-3（中）** 步驟 1：課前已 clone 的學生仍貼了 `git clone`，得到 `fatal: destination path ... already exists`；「已 clone 就跳過」那句寫在程式碼區塊下面。
2. **N-1（低中）** 課前準備路徑沒讀到 0-1 的「kernel／重開機提示可以忽略」那句。0-2 的 `apt-get install` 結尾同樣印出 `Restarting the system to load the new kernel will not be handled automatically, so you should consider rebooting.`，在家獨自做的學生看到會想重開機。建議把那句話搬到 0-2（或同時放在課前準備）。
3. **N-4（低中）** 步驟 4 人類時間可能超出 15 分鐘（最容易超時的一步），建議留白或先提示「CPU 和記憶體兩列先做」。
4. **N-2（低）** 第 0 步「記下 CPU 數和記憶體 Total」第 4 步並沒有用到；btop 是 GiB，第 4 步是 bytes，單位不同。
5. **N-5（低）** 步驟 7 reload 後規則狀態是 `unknown`，第一個評估週期（最多 5 秒）後才變 INACTIVE，講義沒提。
6. **N-6（低）** 沒有「課前 clone 之後 repo 有更新就 `git pull`」的指示。

## 五、輸出與講義不一致之處

- 0-3 `docker info`：與講義範例**一致**（先前輪次的差異這輪不再出現，因為講義已改成接近實際字串）。
- 步驟 1：實際輸出無 `✔`（非 TTY，已知）。
- 步驟 7：Alerts 規則 reload 後短暫 `unknown`；PENDING 實測約 2 秒（講義 3～10 秒，下限略高，已知）。
- 步驟 8：Grafana 就緒約 21 秒，講義 10～20 秒（差一點，無影響）。
- 其餘輸出（Compose 版本、`snap list`、`/metrics`、5-3 DOWN 錯誤字串、對照表四列的「一樣／不一樣」、loadgen log 格式、尖峰速率 40～50、告警 PENDING→FIRING→inactive、Grafana 5 張圖標題）皆與講義一致。

## 六、這輪結論

沒有任何一步卡到需要打開 spoiler；所有 9 步都通過。新卡點全是銜接或文字層級的小問題，沒有高嚴重度項目；N-3 是最值得在發布前修的一個（改一句話）。UI 部分（btop、各網頁、Grafana 畫面）仍然沒有人類實機驗證，建議發布前由助教實機走完一次。

## 七、操作備註

- 唯一的講義改動：clone 指令改為 `git clone -b main ~/lab-main.bundle lsa-monitoring-lab`。
- VM 118 已用 `destroy-vm.sh` 刪除，`qm status 118` 回報 `Configuration file 'nodes/pve-730-a/qemu-server/118.conf' does not exist`。
