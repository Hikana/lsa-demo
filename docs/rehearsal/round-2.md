# 演練第 2 輪（Task 9）

- 角色：沒聽過監控的資管系學生，不夠仔細、用 vim、每個寫檔步驟故意犯一個錯。
- 環境：Ubuntu 24.04.5、2 核 4 GB（VM 118）。講義取自 `solution:docs/handout-lab.md`。
- 唯一偏離：clone 指令換成 `git clone -b main ~/lab-main.bundle lsa-monitoring-lab`。
- 存檔模擬：vim 的存檔以「寫 temp + `mv` 蓋掉原檔」模擬（inode 會換），對 `./:/etc/prometheus` 資料夾掛載每次 reload 都有生效（第 3、4、5、7 步皆驗證）。
- 瀏覽器步驟全部以 HTTP API 取代，標記「UI 未驗證」。
- 全程（含建 VM、apt/docker 下載）約 17 分鐘牆鐘時間。下列各步時間是指令實際耗時加上我估計一個學生會多花的時間；學生閱讀時間未計入。
- 沒有打開任何 `:::spoiler 解答`；每個卡點都靠講義正文或疑難排解解開。

## 各步驟

### 課前準備（略過）
狀態：未做（照 persona，直接從第 0 步開始）。

### 第 0 步
- 狀態：通過
- 時間：btop 約 8 秒；Docker 安裝約 35 秒；整步約 2 到 3 分
- 故意犯的錯：`usermod` 後沒登出也沒 `newgrp`，直接 `docker info`。
- 排錯說明有沒有幫上忙：有。實際訊息是 `permission denied while trying to connect to the docker API at unix:///var/run/docker.sock`，講義疑難排解寫的是 `...to the Docker daemon socket`。字面不同，但「permission denied」加上「登出再登入或 newgrp」對得上，學生能認出來。重新登入後三項檢查全過：`v5.8.1`、`29.10.1 [name=apparmor,...]`、`error: no matching snaps installed`、`default`，和講義預期一致。
- 卡點：無。
- 建議改法：疑難排解的錯誤字串改成實際輸出（`connect to the docker API at unix:///var/run/docker.sock`），或改寫成只寫 `permission denied`。btop 的 TUI 無法在非互動 SSH 驗證，UI 未驗證（`btop --version` 為 1.3.0）。

### 第 1 步
- 狀態：通過
- 時間：clone 加 `up -d` 約 25 秒；整步約 2 分
- 故意犯的錯：在 `~` 直接打 `docker compose up -d`（沒 `cd`）。
- 排錯說明有沒有幫上忙：部分。輸出是 `no configuration file provided: not found`，講義沒有對應疑難排解。但前一行「之後所有指令都在 `~/lsa-monitoring-lab` 這個資料夾裡打」加上自己 `ls` 看不到 compose.yaml，學生可以猜到。
- 卡點：輕微，缺少「no configuration file provided」的說明。
- 建議改法：在第 1 步加一行疑難排解：「`no configuration file provided: not found` 代表你不在 `~/lsa-monitoring-lab`，先 `cd ~/lsa-monitoring-lab`」。
- 瀏覽器：首頁 HTML 和 `/enroll` 回傳 `{"result":"success"}`，用 curl 驗證；UI 未驗證。

### 第 2 步
- 狀態：通過
- 時間：約 5 分（含一次改錯重建）
- 故意犯的錯：TODO 3 的 `ENROLL_COUNTER...inc()` 只縮排 2 格（應為 4 格）。
- 排錯說明有沒有幫上忙：有。`docker compose up -d --build` 顯示 Started，但 `curl localhost:8000` 連不上（http=000），`docker compose ps -a` 顯示 `Exited (3)`。照疑難排解 `docker compose logs app`，看到 `File "/app/app.py", line 71 ... IndentationError: unindent does not match any outer indentation level`，對上講義提到的 `IndentationError`。改成 4 格後重建，`/metrics` 回 200，`course_enroll_total{course="IM201",result="success"} 1.0`，和預期一致。
- 卡點：學生要先意識到「連不上」才會去看 logs。`up -d --build` 的輸出看起來完全成功（Started），容易讓人誤以為沒事。
- 建議改法：2-3 在 `up -d --build` 後加一句「如果 `docker compose ps` 的狀態是 `Exited`，就是程式有錯，看疑難排解」。

### 第 3 步
- 狀態：通過
- 時間：約 6 分（含三次錯誤）
- 故意犯的錯（三個，因為三個寫檔動作）：
  1. compose.yaml 刪 `# ` 時只刪 `#`，留下 3 個空白。
  2. prometheus.yml 的 target 寫成 `app:8080`，而且第一次存檔後忘了 reload，先看到 Targets 是空的。
  3. 沒有第三個，見下。
- 排錯說明有沒有幫上忙：
  1. 有。錯誤是 `yaml: line 5: did not find expected '-' indicator`。靠 3-1 警告框「前面兩個空白要留著，改完用上面的清單對照」自己看出差一格。
  2. 忘 reload：Targets 仍是空的，講義寫了 reload 指令，學生補上就好。`app:8080` 的錯：reload 無輸出，過 7 秒 target 為 `down`，`lastError` 是 `dial tcp 172.18.0.2:8080: connect: connection refused`。講義的提示「打開 `app/compose.yaml` 就看得到 port」夠用，但 3-2 的疑難排解只涵蓋 `scrape_configs` 重複，沒涵蓋 DOWN。學生要自己從「connection refused」連到「port 錯了」。
- 卡點：中度。「target DOWN + connection refused」沒有說明。`app/compose.yaml` 寫的是 `"8000:8000"`，學生可能分不清哪個是 host 哪個是容器 port（此處兩者相同，沒造成問題）。
- 建議改法：3-2 疑難排解加一條：「Targets 顯示 DOWN 且 `connection refused`：target 的主機或 port 寫錯，對照 `app/compose.yaml`」。
- PromQL（3-3）以 API 驗證：`course_enroll_total` 兩列、`up` 為 1。UI 未驗證。

### 第 4 步
- 狀態：通過
- 時間：約 4 分
- 故意犯的錯：新增的 `node` job 貼在檔尾，縮排為 0（`- job_name: node`，沒有縮排 2 格）。
- 排錯說明有沒有幫上忙：有。reload 印出 `failed to reload config: couldn't load configuration (...): parsing YAML file /etc/prometheus/prometheus.yml: yaml: line 23: did not find expected key`，這個錯誤有行號，符合 3-2 說「看錯誤訊息裡的行號修正」的說法。行號指的是錯誤出現位置（`- job_name: node` 附近），學生對照檔案可以找到。3-2 疑難排解（重複 scrape_configs）在這裡不適用，但學生會正確略過。
- 卡點：輕微。4-1 只說「寫法和第 3 步一樣，接在它下面」，沒再強調縮排；`TODO 2` 的註解在 `scrape_configs:` 下方且空一行後，學生可能把新 job 貼到檔尾（正是我的錯誤）。
- 建議改法：4-1 加「縮排和 course-app 完全一樣（`-` 前面 2 個空白）」。
- 對照表實測（2 核 4 GB VM）：CPU 數 `2` / `2` 一樣；記憶體 `4106067968` / `4106067968` 一樣；根目錄 `df` 為 `40483942400`，Prometheus 查 `{mountpoint="/"}` 為 0 列（不一樣）；拿掉後只有 `/etc/hostname`、`/etc/hosts`、`/etc/resolv.conf`；網卡 ip 有 7 張（lo、eth0、docker0、br-…、3 張 veth），Prometheus 只有 `lo`、`eth0`，`eth0` MAC 為 `de:33:2f:80:36:df`，筆電是 `bc:24:11:d7:52:00`。結果和講義解答一致。

### 第 5 步
- 狀態：通過
- 時間：約 6 分
- 故意犯的錯：
  1. `network_mode`、`pid` 縮排 2 格（應為 4 格），`command:` 縮排 4 格。
  2. 改 compose.yaml 時只啟用 `node-exporter/compose.yaml`，忘了註解掉 naive。
  3. 5-3 把 target 改成 `localhost:9100`（講義最後一句剛好在說 localhost 是容器自己，但學生沒讀進去）。
- 排錯說明有沒有幫上忙：
  1. 部分。`docker compose up -d` 印出 `failed to parse .../node-exporter/compose.yaml: yaml: line 21: mapping values are not allowed in this context`。檔案路徑很清楚，行號在，但講義沒有這個錯誤的說明。靠 5-1「欄位要和 `image:` 對齊，前面 4 個空白」解決。
  2. 沒有效果。講義說「兩個版本不能同時 include（服務同名）」，但實測 compose v5.8.1 同時 include 兩個**不會報錯**：兩份定義被合併，容器啟動成功，`docker compose config` 顯示 `network_mode: host` 加上 `ports: 9100`，`docker inspect` 的 PortBindings 為空。也就是說學生忘了註解 naive 版時，什麼錯誤都不會出現，而且剛好能運作。這讓講義的說法與實際不符，也讓學生以為步驟 5-2 第 1 點可有可無。
  3. 有。5-3 的 DOWN 訊息和講義逐字相同（`lookup node-exporter on 127.0.0.11:53: server misbehaving`）。`localhost:9100` 的 lastError 是 `dial tcp [::1]:9100: connect: connection refused`。學生看到 connection refused 後，回頭讀提示「看 `prometheus/compose.yaml` 的 `extra_hosts`」，改成 `host.docker.internal:9100` 就變 UP（reload 後約 7 秒）。
- 卡點：中度。(a) 講義聲稱衝突但實測不衝突；(b) 縮排錯誤沒有疑難排解。
- 建議改法：把「同時 include 會衝突」改成「會被合併成一份，結果不是你要的」，或刪除這句並保留「請把 naive 那行註解掉」；5-1 加一句「`network_mode`、`pid`、`command`、`volumes` 的前面都是 4 個空白」。
- 5-4 實測：根目錄查得到 `40483942400`，與 `df -B1 /` 相同；網卡 `lo`、`eth0`、`docker0`、`br-…`、兩張 veth，MAC 與 `ip -br link` 逐項一致。未出現舊 instance 殘留。

### 第 6 步
- 狀態：通過
- 時間：約 3 分指令加 2 分等待
- 故意犯的錯：先打 `docker compose logs -f loadgen`，之後才 `up -d`（順序顛倒）。
- 排錯說明有沒有幫上忙：沒有，也沒有需要。`logs -f` 沒有任何輸出就直接結束（exit 0，連錯誤都沒有），學生可能以為 loadgen 沒在跑。照講義順序補 `up -d` 後正常。
- 卡點：輕微。
- 建議改法：不必處理；或在 6 的區塊加一句「如果 `logs` 什麼都沒印，代表還沒 `up -d`」。
- 實測：`[平常] 目前每秒 2 筆（過去 10 秒：有回應 20、失敗 0）` 約 25 秒；約 60 秒後轉成 `[九點開放] 目前每秒 50 筆（過去 10 秒：有回應 489～501、失敗 0）`。`sum(rate(course_enroll_total[1m]))` 為 50.1（講義寫 40～50，約略吻合）。`result="full"` 約 4.5/秒，看得到額滿。每條 `rate` 共 6 列（講義寫「每門課一條線」，5 門課；多的一列是我先前手動加的 IM201 及 GE101 `s1` 等標籤組合，這是我自己造成的，不算講義的錯）。Graph 為 UI 未驗證。

### 第 7 步
- 狀態：通過
- 時間：約 4 分（含等待）
- 故意犯的錯：`- alert:` 縮排 6 格，但 `expr:`、`for:` 只縮排 6 格（應為 8 格，和 `alert` 對齊）。
- 排錯說明有沒有幫上忙：有，而且幫很大。reload 印出的正是講義預告的 `failed to reload config: one or more errors occurred while applying the new configuration (...)`，沒有行號。照疑難排解打 `docker compose logs prometheus | tail`，看到 `/etc/prometheus/alerts.yml: yaml: line 3: did not find expected '-' indicator`。和講義範例不完全相同（範例是 `line 1: did not find expected key`），但同樣指向 alerts.yml。實際錯在第 5 行附近，錯誤行號是 3，會把人帶去看 `rules:` 那行；不過疑難排解寫「回頭檢查縮排和 `rules:` 那一行」，剛好有涵蓋。log 的最後一行是通用訊息，真正的錯誤在倒數第 3、4 行，`tail` 預設 10 行足夠。
- 卡點：輕微。學生看到「line 3」可能把注意力放在 `rules:`，而不是下面的 `expr:` 縮排。
- 建議改法：疑難排解補一句「行號只是大概位置，請檢查整條規則每個欄位的縮排（`alert`、`expr`、`for` 要對齊）」。7-1 的格式提示已經很清楚。
- 告警時序實測：停止 app 後第 4 秒 `pending`，第 32 秒仍 `pending`，第 36 秒 `firing`（講義寫「約 3～10 秒 PENDING、約 30～35 秒 FIRING」，吻合）。`start app` 後 15 秒內 alerts 清空。UI 未驗證。

### 第 8 步
- 狀態：通過
- 時間：`up -d` 約 55 秒（含下載 Grafana 映像）；啟動後約 20 秒 health OK；整步約 2 分
- 故意犯的錯：`up -d` 剛結束就立刻打開 Grafana。
- 排錯說明有沒有幫上忙：有。立刻查詢 `/api/health` 回 000（連不上），20 秒後回 `database: ok, version 13.2.7`，講義「第一次啟動要 10～20 秒」吻合。
- 卡點：無。
- 實測：`/api/search` 找到「選課系統」，`dashboards/uid/course` 有 5 張圖，標題和講義列表一致。透過 Grafana `/api/ds/query` 查 `sum(rate(course_enroll_total[1m]))` 回 200 有資料。畫面為 UI 未驗證。

## 卡點清單（嚴重度由高到低）

1. 中：5-2 說「兩個版本同時 include 會衝突」，實測（compose v5.8.1）不會衝突，兩份設定會被合併，容器照常啟動。講義的說法與實際不符，學生忘記註解 naive 時完全沒有錯誤提示。
2. 中：3-2 缺少「target DOWN 加 connection refused」的疑難排解（port 或主機名稱寫錯）。
3. 中：5-1 縮排錯誤（`mapping values are not allowed in this context`）沒有疑難排解，只能靠「4 個空白」的提示自己對。
4. 輕：第 2 步 `up -d --build` 輸出全是 Started，看不出程式其實起不來（`Exited (3)`）；學生要靠 `curl` 連不上才知道。
5. 輕：第 1 步沒有 `no configuration file provided` 的說明。
6. 輕：7-1 疑難排解中的行號會誤導（錯誤行號指向 `rules:`，實際問題在 `expr:` 的縮排）。
7. 輕：4-1 新增 job 時沒強調縮排，容易貼到檔尾變成縮排 0。
8. 輕：0-3 疑難排解的 permission denied 字串與實際輸出略有不同。

## 講義敘述與實際輸出不同之處

- 0-3 疑難排解：`permission denied while trying to connect to the Docker daemon socket`，實際為 `... connect to the docker API at unix:///var/run/docker.sock`。
- 5-2：「兩個服務同名，同時 include 會衝突」，實際不報錯，會合併。
- 7-1 疑難排解：範例 `line 1: did not find expected key`，實際依錯誤而異（本次為 `line 3: did not find expected '-' indicator`）。
- 6：「每門課一條線」；若學生先前手動加選過不同課程或學號，rate 會多出幾列，與「5 條線」不一致（屬正常，非錯誤）。
- 其餘輸出與講義一致：Compose 版本、`docker info`、`snap list`、第 2 步 `/metrics` 輸出、第 3 步 YAML 錯誤、第 4 步對照表四列、5-3 的 DOWN 訊息、loadgen log 格式、告警 Pending/Firing 時序、Grafana 啟動時間與 5 張圖。

## 未驗證項目（UI 未驗證）

btop 畫面、所有瀏覽器頁面（`/targets`、`/query` Graph、`/alerts` 顏色、Grafana 畫面）皆以 API 取代；`newgrp docker` 在非互動 SSH 中以重新登入取代。

## 操作備註

- 第 5-3 修改 target 時，有一次連續的 `ed.sh` 呼叫沒有生效（檔案仍是 `node-exporter:9100`，事後重打同一個指令就正常），推測是我的模擬工具的問題，不認定為講義問題，也沒再現。
