# Nginx Lab 彩排 Round 1（學生視角，只照講義字面）

環境：Ubuntu 24.04 VM（4 核、8326918144 bytes RAM），student 免密碼 sudo，repo 已預放 ~/lsa-demo。
限制聲明：所有「瀏覽器開網頁」都改用 curl 打 API，**網頁畫面未實際驗證**（Targets / Alerts / Graph / Grafana 儀表板外觀、Pending 黃色 Firing 紅色等顏色、btop 畫面都未看）。nano 以 python/heredoc 代替，位置與縮排照講義字面。

## 結論
全部 0～7 步走完，**沒有任何一步被卡死**，沒有出現需要疑難排解的錯誤。所有關鍵預期（DOWN 錯誤訊息、對照表一樣/不一樣、Pending→Firing 時間）都與講義吻合。卡點共 0 個「阻擋」級，另有 6 個低/中度的文字/體驗疑慮（見下）。

## 逐步紀錄

### 第 0 步
- 0-1 `sudo apt install -y btop`：成功，結尾印 "Restarting the system to load the new kernel will not be handled automatically, so you should consider rebooting."（講義有預告可忽略，一致）。沒有先跑 apt update 也裝得起來（此 VM 本來有 package list）。btop 本身互動畫面未驗證。`nproc`=4；`free -b` Mem total=8326918144。
- 0-2 安裝 Docker：整串貼上，約 34 秒。結尾同樣有 kernel 提示（講義有預告）。`usermod` rc=0。
- 0-3 檢查：`docker compose version` → v5.8.1；`docker info --format` → `29.10.1 [name=apparmor,profile=default name=seccomp,profile=builtin name=cgroupns]`；`snap list docker` → `error: no matching snaps installed`。全部與講義預期一字不差。
  - 注意：我是用新的 ssh 連線，所以 docker 群組已生效，**沒有實際測到 `newgrp docker` 與 permission denied 的情境**。
- 時間（學生）：btop 看畫面 + 裝 3～5 分，Docker 安裝 3～5 分（貼 10 行、網路慢更久），檢查 1～2 分。共約 10～12 分（講義寫 10 分，偏緊）。

### 第 1 步
- 跳過 git clone，`cd ~/lsa-demo/nginx-lab` OK。`cat compose.yaml` 有 TODO 第 2/3/4 步與最下面 TODO volumes，和講義描述一致。
- `docker compose up -d`：首次要拉 nginx 映像（本次約 9 秒）。輸出 `Container nginx-lab-nginx-1  Started`（實際只有一個空白，差異無關緊要）。
- `curl localhost:8080` 有 `Welcome to nginx!`。stub_status 輸出格式與講義一致（`Active connections: 1` / ` 2 2 2` / `Reading: 0 Writing: 1 Waiting: 0`），多 curl 後 requests 變大。
- 時間：3～5 分（含拉映像）。

### 第 2 步
- 貼 nginx-exporter 到 TODO 下面，`docker compose up -d` OK（拉映像 + 啟動約 4 秒）。
- `curl -s localhost:9113/metrics | grep ^nginx_` 輸出 8 個預期的指標，**多出第 9 行 `nginx_exporter_build_info{branch="main",goarch="amd64",...} 1`**（因為 grep `^nginx_` 也會匹配 `nginx_exporter_...`）。講義範例沒這行，且排序在 `nginx_connections_writing` 與 `nginx_http_requests_total` 之間。新手可能困惑「這行是什麼」。嚴重度：低。
- 時間：5～8 分（編輯 YAML 是新手最容易花時間的地方）。

### 第 3 步
- 建 prometheus/prometheus.yml、貼兩段進 compose.yaml（volumes 靠最左），`docker compose up -d`：Prometheus 映像拉取＋啟動約 10 秒。12 秒後 `/api/v1/targets`：nginx health=up；`nginx_http_requests_total` 有值。與預期一致。
- 灌流量 60 秒（在 VM 上以 ssh 內 `timeout 60 bash -c 'while true; do curl ...'`）：`rate(...[1m])` 取樣 15 秒一點為 `[1.9, 14.0, 26.0, 37.8, 45.1]` req/s，明顯往上衝。講義說「幾十到幾百」→ 本機約 45，符合「幾十」。
- 結束後的「等一兩分鐘曲線降回去」我沒有等待驗證（Graph 也是網頁，未驗證）。
- 時間：8～12 分（貼兩個地方 + 縮排 + 看網頁 + 開第二個分頁）。

### 第 4 步
- 貼天真版 node-exporter，prometheus.yml 末尾加 job node（用 heredoc 附加到檔尾；結果 `nginx` 與 `node` 兩個 job 之間沒有空行，不影響）。`docker compose up -d` + `restart prometheus`。targets：nginx up、node up。
- 對照表實測（與講義解答吻合）：
  | 項目 | 筆電 | Prometheus | 一樣嗎 |
  | CPU 數 | 4 | 4 | 一樣 |
  | 記憶體 | 8326918144（free -b 此時 Mem total=8326918144） | 8326918144 | 一樣 |
  | 根目錄 | /dev/sda1 40483942400 | `{mountpoint="/"}` → Empty；拿掉過濾後有 3 筆（device /dev/sda1，大小 40483942400，即 /etc/hostname 等） | 不一樣 |
  | 網卡 | lo、eth0(bc:24:11:21:f4:64)、docker0、br-…、數個 veth（8 張） | 2 條：lo、eth0(56:88:f3:94:fb:8c) | 不一樣（名稱同、MAC 與張數不同） |
- 小疑慮：講義「根目錄」那列的 Prometheus 結果在解答說「/etc/... 三個掛載點」，我只看 device 標籤沒看 mountpoint 標籤，但筆數 3 一致。
- 時間：12～18 分（填表 4 列、看 4 個 PromQL、思考「為什麼」）。講義 15 分，大致 OK 但偏緊。

### 第 5 步
- 把 4 行的 node-exporter 整段換成修正版，`docker compose up -d` → `Container nginx-lab-node-exporter-1 Recreate/Recreated/Started`。12 秒後 node target：
  `Get "http://node-exporter:9100/metrics": dial tcp: lookup node-exporter on 127.0.0.11:53: server misbehaving`。**與講義字面完全相同**。
- 改 target 為 `host.docker.internal:9100`（這是看了講義「提示：extra_hosts」後的猜測；新手要自己想到 `host.docker.internal` 需要看懂提示；講義的解答 spoiler 有寫），`docker compose restart prometheus`，12 秒後 node up。ufw `inactive`，沒遇到 deadline exceeded。
- 5-3 再查：CPU 4、記憶體 8326918144、`/` 查得到 40483942400（與 `df -B1 /` 一致）、網卡 lo/eth0(bc:24:11:21:f4:64)/docker0(e6:9f:e8:da:a3:cb)/br-…/veth… MAC 與 `ip -br link` 一致。舊 instance 資料因 instant query 只回最新，沒看到「多出幾條」。
- 時間：8～12 分（卡在「要寫什麼 target」可能 3～5 分，才會去看解答）。

### 第 6 步
- 建 alerts.yml、在 global 與 scrape_configs 之間加 rule_files（靠最左），restart。`/api/v1/rules`：重開後 3 秒時 state=`unknown`（講義說「最多 5 秒暫時空白」，API 這邊是 unknown；網頁可能是空白或 inactive，未驗證）。
- `docker compose stop nginx` 後每 5 秒取樣：t=5 秒 → pending（講義說約 5～10 秒 pending，一致）；pending 持續到 t=30；**t=35 → firing**（講義說 30～40 秒，一致）。
- `docker compose start nginx` 後 12 秒 → inactive。`up{job="nginx"}` = 1（與解答一致）。
- 時間：8～12 分（含等 40 秒 + 兩個思考題）。

### 第 7 步
- 取消 include 兩行註解，`docker compose up -d`：**約 50 秒**（拉 Grafana 映像，未預先 pull 的情況）。Grafana health 在啟動後約 15～20 秒才回 200（前 15 秒連線被拒 000，然後 200，與講義「10～25 秒」一致）。
- `/api/search` 有 uid=nginx-lab 的「Nginx 監控」；5 張圖（共 8 個 query）：每秒請求數 ≈ 44.8、連線數、nginx_up=1、CPU 使用率 ≈ 0.35、記憶體使用率 ≈ 0.12，全部有資料。資料源 Prometheus 預設且已設定。「不用登入」API 無需帳密即可存取，一致。
- 畫面外觀、圖表是否好看、時間範圍預設值，**網頁畫面未實際驗證**。
- 時間：5～8 分（若沒預先 pull，下載時間再加 1 分鐘左右）。

## 卡點清單
沒有阻擋性卡點。以下是「新手可能卡」的潛在點（我因為有 root 知識/只按字面所以沒真的卡死）：

| # | 步驟 | 訊息/現象 | 新手可能的理解 | 解決 | 嚴重度 |
|---|---|---|---|---|---|
| 1 | 0-1 | apt 結尾「Restarting the system to load the new kernel ... consider rebooting」 | 以為要重開機 | 講義 0-1 括號與 0-2 都有預告，OK | 低（已處理） |
| 2 | 2 | `grep ^nginx_` 多出 `nginx_exporter_build_info{...}` 一行，講義範例沒有 | 「我是不是做錯了？」 | 講義加一句「可能會多出 nginx_exporter_build_info 等其他行，可忽略」 | 低 |
| 3 | 4-2 | 填表要用 PromQL 查「網卡」，結果是 2 條 + 要比對 MAC；`ip -br link` 有 8 張，且 `@if2` 後綴 | 不知道怎麼比 | 講義已有提醒；第 5-3 也寫了忽略 `@if2`，但 4-2 的提醒沒提 `@if2` | 低 |
| 4 | 5-2 | 「Prometheus 要用什麼位址才能連到筆電本身？」 | 不知道 `host.docker.internal` 是一個特殊名字，提示只說「回去看 extra_hosts」，但 3-2 那段寫「extra_hosts：第 5 步才會用到，先貼上就好」，沒說名字叫什麼意思 | 照講義看提示後可推，但需看 spoiler 才確定；預期 3～5 分後翻解答 | 中 |
| 5 | 6-1 | restart 後我在 3 秒查到 state=unknown（網頁可能顯示空白） | 以為壞了 | 講義已有「最多 5 秒內可能暫時空白」 | 低 |
| 6 | 7 | `docker compose up -d` 約 50 秒（下載 Grafana）沒有任何進度提示以外的說明 | 以為當機 | 講義課前準備有 pull，但沒做的人會等 | 低 |

## 講義文字與實測不符之處
1. 第 1 步：「看到 `Container nginx-lab-nginx-1  Started`」——實際輸出 ` Container nginx-lab-nginx-1 Started`（單空白，且 Compose v5 的字樣是 Creating/Created/Starting/Started）；字面比對的學生可能會疑惑，但語意相同。低。
2. 第 2 步：範例輸出少了 `nginx_exporter_build_info{...} 1` 這一行（grep `^nginx_` 會匹配到）。低。
3. 0-3 預期輸出與實測完全一致（v5.8.1、29.10.1 [...]）。
4. 5-2 錯誤訊息、6-2 Pending/Firing 時間都與實測一致，沒有不符。
5. 第 3 步「幾十到幾百都有可能」：本次經過 ssh 跑 `curl` 迴圈約 45 req/s，符合下限。
6. 時間表：第 0 步 10 分、第 4 步 15 分對新手偏緊；第 7 步沒預先 pull 時會多出約 1 分鐘下載。

## 估計真實學生耗時（含思考與打字、不含卡關）
0: 10～12 分｜1: 3～5｜2: 5～8｜3: 8～12｜4: 12～18｜5: 8～12｜6: 8～12｜7: 5～8｜合計約 60～85 分鐘（助教表合計約 80 分）。

## 具體修改建議
1. 第 2 步範例輸出下方加一句：「你可能還會多看到一行 `nginx_exporter_build_info{...} 1`，那是 exporter 自己的版本資訊，忽略即可。」
2. 3-2 的原句「`extra_hosts`：第 5 步才會用到，先貼上就好。」建議改為「`extra_hosts`：讓這個容器裡的 `host.docker.internal` 這個名字指向筆電本身，第 5 步才會用到，先貼上就好。」這樣 5-2 的「提示：回去看 extra_hosts」才有足夠線索，不必一定看解答。（若想保留思考空間，維持現狀也可，但助教要預期很多人翻 spoiler。）
3. 4-2 網卡那條提醒補上「`ip -br link` 的名稱會帶 `@if2` 之類後綴，忽略它」（目前只在 5-3 才提）。
4. 第 1 步「看到 `Container nginx-lab-nginx-1  Started`」改成「看到 `nginx-lab-nginx-1` 後面是 `Started` 或 `Running`」，避免空白數與版本差異造成字面比對。
5. 第 7 步開頭加一句「第一次執行會下載 Grafana 映像，可能要等 30～60 秒，畫面一直跑是正常的」（沒做課前 pull 的人）。
6. 6-1 的「重開後最多 5 秒內可能暫時空白」可保留；若有人看到 `unknown` 也算正常（API 版本）。非必要。
7. 0-2 的 `newgrp docker`：我沒測到實際 permission denied 流程（因我是新 ssh 連線）。建議助教自己用「同一個 shell 先裝完馬上 docker info」測一次，確認疑難排解那句字樣。

## 未驗證項目（需要真人/瀏覽器彩排）
- btop 畫面與操作（q 離開）。
- 所有瀏覽器畫面：Targets 綠色 UP/紅色 DOWN、Alerts 頁顏色與 INACTIVE 狀態文字、Graph 分頁曲線、Grafana 儀表板外觀。
- `newgrp docker` / permission denied 路徑。
- 流量停止後曲線「一兩分鐘降回去」。
- nano 實際編輯與縮排錯誤情境（我是用程式寫入，不會有手誤）。
