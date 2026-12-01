## Lab：幫 Nginx 裝上監控

:::info
**給助教：時間分配與砍步驟順序**

| 步驟 | 內容 | 時間 |
|---|---|---|
| 0 | btop、檢查 Docker | 10 分 |
| 1 | clone、啟動 Nginx、看 stub_status | 5 分 |
| 2 | 加 nginx-exporter，看「翻譯」後的 metric | 10 分 |
| 3 | 加 Prometheus、寫 `prometheus.yml`、灌流量看曲線（**必做**） | 15 分 |
| 4 | 天真版 node-exporter、填對照表 | 15 分 |
| 5 | 修正版 node-exporter、第二個坑 | 10 分 |
| 6 | 告警：停掉 Nginx，看 Pending → Firing | 10 分 |
| 7 | Grafana 儀表板 | 5 分 |
| — | 講師 trace 示範（學生只看） | 10 分 |

時間不夠時，**依序**砍：
1. 第 7 步改由講師投影展示。
2. 第 5 步不讓學生自己想，直接打開解答照抄。
3. 第 6 步改由講師示範。

**第 3 步一定要保留**，學生必須親眼看到灌流量時曲線往上衝。

每一步做完後的完整檔案，放在 GitHub repo 的 `solution` 分支 `nginx-lab/steps/` 底下（`step-1-nginx` ～ `step-7-grafana`）。學生落後太多時，可以直接把那一步的 `compose.yaml` 和 `prometheus/` 複製過去接著做。
:::

這個 Lab 從一台「什麼監控都沒有」的 Nginx 網站開始，每一步加上一樣東西，最後得到一套完整的 monitoring：

```
Nginx ──(stub_status)──> nginx-exporter ──┐
                                           ├──> Prometheus ──> 告警
筆電本身 ─────────────> node-exporter ────┘        │
                                                    └──> Grafana 儀表板
```

所有東西都跑在 Docker 裡。repo 裡的 `compose.yaml` 是一張「這台電腦上跑了哪些服務」的清單，一開始只有 Nginx；之後每一步，你會照講義把一段設定貼進這張清單。

:::warning
**每一步都請照著打，不要跳步。** 卡住超過 3 分鐘就舉手問助教。
:::

---

### 課前準備（選做）

如果你上課前有空，先在家裡做完這一段，上課就不用等下載（全班一起下載會很慢）。沒做也沒關係，第 0、1 步會帶你從頭做。

1. 照第 0 步的「安裝 Docker」（0-2）裝好 Docker，並通過「檢查 Docker」（0-3）的三項檢查。安裝結束時如果看到 kernel 或「Restarting the system to load the new kernel...」「重開機」之類的訊息，**可以忽略，不用重開機**。
2. 照第 1 步 clone repo（只做 `git clone`，不用啟動）。
3. 先把之後會用到的映像下載好：

   ```bash
   docker pull public.ecr.aws/nginx/nginx:1.30.8-alpine
   docker pull ghcr.io/nginx/nginx-prometheus-exporter:1.5.3
   docker pull quay.io/prometheus/prometheus:v3.16.0
   docker pull quay.io/prometheus/node-exporter:v1.13.1
   docker pull docker.io/grafana/grafana:13.2.7
   ```

   每一行輸出裡出現 `Status: Downloaded newer image ...` 或 `Status: Image is up to date ...` 就是成功（它通常在倒數第二行）。

4. **上課前一天**再執行一次 `cd ~/lsa-demo && git pull`，拿最新版的檔案。

---

### 第 0 步：看看筆電現在的狀態，並準備好 Docker

#### 0-1 用 btop 看筆電

monitoring 最原始的樣子，就是「打開一個畫面看機器現在忙不忙」。先裝一個這樣的工具：

```bash
sudo apt install -y btop
btop
```

畫面上可以看到：

- **CPU**：每一顆核心各自有多忙。
- **mem**：記憶體總共多少、用了多少。
- **disks**：磁碟用了多少。
- **net**：網路現在上傳、下載多快。
- **proc**：目前在跑的程式，誰最吃資源。

按 `q` 離開 btop，再打這兩行，把**精確數字**記下來，第 4 步要拿來對照（注意 `free -b` 的單位是 bytes，和 btop 的 GiB 不同）：

```bash
nproc
free -b
```

- CPU 數（`nproc` 印出的數字）：＿＿＿＿
- 記憶體總量（`free -b` 的 `Mem:` 那列，第一個數字 total）：＿＿＿＿

（安裝時如果看到 kernel 或「重開機」的提示訊息，可以忽略，不用重開機。）

:::info
btop 很好用（它的用途就是「當下用眼睛看」），但它有兩個限制：只看得到「現在」，看不到一小時前；而且你要一直盯著它。接下來的 Prometheus 會解決這兩件事。
:::

#### 0-2 安裝 Docker

這個 Lab 的每個元件都跑在 Docker 容器裡。

:::warning
**請用下面這種裝法（Docker 官方的 apt 套件庫）。不要用：**
- `snap install docker`（snap 版）
- rootless 模式（`dockerd-rootless-setuptool.sh`）
- Docker Desktop

這三種裝法的網路和權限行為不一樣，第 4、5 步的實驗會做不出來。
如果你已經裝過 Docker，直接跳到「0-3 檢查 Docker」，檢查沒過再回來重裝。
:::

一行一行貼上執行：

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker $USER
```

安裝結束時如果印出 `Restarting the system to load the new kernel will not be handled automatically, so you should consider rebooting.` 之類的訊息，**可以忽略，不用重開機**。

最後一行讓你不用每次都打 `sudo docker`。它要**重新登入**才會生效：登出再登入，或是在目前的終端機打：

```bash
newgrp docker
```

#### 0-3 檢查 Docker

三項都要通過：

```bash
docker compose version
```

預期：`Docker Compose version v2.20` 以上（例如助教測試時是 `Docker Compose version v5.8.1`）。

```bash
docker info --format '{{.ServerVersion}} {{.SecurityOptions}}'
```

預期：印出版本號和一串安全選項，類似 `29.10.1 [name=apparmor,profile=default name=seccomp,profile=builtin name=cgroupns]`（細節可能略有不同）。**裡面不能有 `rootless`**；有的話代表你裝成 rootless 模式。如果印出 `permission denied`，見下方疑難排解。

```bash
snap list docker
```

預期：`error: no matching snaps installed`。如果列出了 docker，代表你裝了 snap 版，請先 `sudo snap remove docker`，再回到 0-2 重裝。

:::spoiler 疑難排解
- `permission denied while trying to connect to the docker API at unix:///var/run/docker.sock`（不同版本字樣可能略有不同，重點是 `permission denied`）：`usermod` 還沒生效。登出再登入，或先打 `newgrp docker`。
- `docker: 'compose' is not a docker command`：沒裝到 `docker-compose-plugin`，重跑 0-2 最後的 `apt-get install` 那一行。
:::

---

### 第 1 步：把 Nginx 跑起來

:::info
**如果課前已經 clone 過，跳過 `git clone` 那行。** 如果貼了 `git clone` 之後看到 `fatal: destination path 'lsa-demo' already exists and is not an empty directory.`，意思就是你已經 clone 過了，不是壞掉，直接往下做 `cd` 就好。
:::

```bash
cd ~
git clone https://github.com/Hikana/lsa-demo.git
cd ~/lsa-demo/nginx-lab
```

**之後所有指令都在 `~/lsa-demo/nginx-lab` 這個資料夾裡打。** 如果看到 `no configuration file provided: not found`，代表你不在這個資料夾，先 `cd ~/lsa-demo/nginx-lab` 再重打。

先看一下清單 `compose.yaml`：

```bash
cat compose.yaml
```

現在只有一個服務 `nginx`，下面還有幾行 `# TODO 第 N 步`，那是之後要貼東西的位置。啟動它：

```bash
docker compose up -d
```

最後一行出現 `nginx-lab-nginx-1` 和 `Started`（或 `Running`）就是成功。確認網站有在動：

```bash
curl http://localhost:8080
```

會印出一大段 HTML，裡面有 `Welcome to nginx!`。（也可以用瀏覽器開 http://localhost:8080 看。）

#### 1-1 Nginx 的「狀態頁」

Nginx 內建一個很陽春的狀態頁 `stub_status`，repo 裡已經幫你開好了（設定在 `nginx/default.conf`，有興趣可以 `cat` 看看）：

```bash
curl http://localhost:8081/stub_status
```

會印出類似：

```
Active connections: 1
server accepts handled requests
 3 3 3
Reading: 0 Writing: 1 Waiting: 0
```

第三行的三個數字分別是「接受過幾條連線、處理過幾條連線、總共收過幾個請求」。多打幾次 `curl http://localhost:8080`，再看一次 stub_status，最後一個數字會變大。

這就是 Nginx 願意告訴你的全部了：**只有連線數和請求總數**，沒有「成功幾次、失敗幾次」，也沒有「每個請求花多久」。記住這件事，最後一步會再回來。

---

### 第 2 步：加上翻譯：nginx-exporter

Prometheus 只看得懂一種固定格式（講義 Part 1 看過的 `名稱{標籤} 數值`），看不懂 stub_status 那種隨意的文字。所以要在中間放一個 **exporter**，把 stub_status 翻成 Prometheus 的格式。Nginx 官方就有提供一個：`nginx-prometheus-exporter`。

用你習慣的編輯器打開 `compose.yaml`（例如 `nano compose.yaml`），找到這一行：

```yaml
  # TODO 第 2 步：在這一行下面貼上 nginx-exporter
```

在它**下面**貼上：

```yaml
  nginx-exporter:
    image: ghcr.io/nginx/nginx-prometheus-exporter:1.5.3
    command:
      - --nginx.scrape-uri=http://nginx:8081/stub_status
    ports:
      - "127.0.0.1:9113:9113"
```

:::warning
**縮排很重要。** `nginx-exporter:` 前面是 **2 個空白**，和上面的 `nginx:` 對齊；`image:`、`command:`、`ports:` 前面是 4 個空白。YAML 用空白決定階層，多一格少一格意思就不一樣。
:::

存檔（nano 是 Ctrl+O、Enter，再 Ctrl+X 離開），然後：

```bash
docker compose up -d
```

`--nginx.scrape-uri=http://nginx:8081/stub_status` 的意思是「去 `nginx` 這台的 8081 port 讀 stub_status」。在 Docker 裡，同一份 `compose.yaml` 的服務可以直接用**服務名字**互相找到，所以寫 `nginx` 就好。

看看翻譯後的結果：

```bash
curl -s http://localhost:9113/metrics | grep ^nginx_
```

會看到類似：

```
nginx_connections_accepted 12
nginx_connections_active 1
nginx_connections_handled 12
nginx_connections_reading 0
nginx_connections_waiting 0
nginx_connections_writing 1
nginx_http_requests_total 15
nginx_exporter_build_info{...} 1
nginx_up 1
```

（`nginx_exporter_build_info` 那行是 exporter 自己的版本資訊，可以忽略。）

和第 1 步的 stub_status 比一比：是同一批數字，只是換成了「一行一個名稱、一個數值」的格式。`nginx_up 1` 是 exporter 自己加的，意思是「我讀得到 Nginx」。

:::spoiler 疑難排解
- `docker compose up -d` 印出 `yaml: line N: ...` 或 `mapping values are not allowed in this context`：縮排錯了。檢查 `nginx-exporter:` 是不是剛好 2 個空白，底下幾行是不是 4 個空白。
- `curl` 印出 `Connection refused`：exporter 還在啟動，等 3 秒再試；或用 `docker compose ps` 看 `nginx-exporter` 是不是 `Up`。
- 只看到 `nginx_up 0`：exporter 連不到 Nginx。檢查 `--nginx.scrape-uri=` 後面的網址有沒有打錯。
:::

---

### 第 3 步：請 Prometheus 定期來收數字（必做）

exporter 只會呈現「現在」的數字。**Prometheus** 會每隔幾秒去讀一次，存起來，於是就有了歷史，可以畫成曲線。

#### 3-1 寫 Prometheus 的設定檔

`prometheus/` 資料夾現在是空的（只有一個說明檔）。在裡面新建 `prometheus.yml`：

```bash
nano prometheus/prometheus.yml
```

貼上：

```yaml
global:
  scrape_interval: 5s      # 每 5 秒去抓一次數字
  evaluation_interval: 5s  # 每 5 秒檢查一次告警規則（第 6 步才用到）

scrape_configs:
  - job_name: nginx
    static_configs:
      - targets: ["nginx-exporter:9113"]
```

意思是：有一個工作叫 `nginx`，每 5 秒去 `nginx-exporter` 的 9113 port 讀 `/metrics`。

#### 3-2 把 Prometheus 加進清單

打開 `compose.yaml`，這一步要貼**兩個地方**。

第一個，找到 `  # TODO 第 3 步：在這一行下面貼上 prometheus`，在下面貼上（`prometheus:` 前面 2 個空白）：

```yaml
  prometheus:
    image: quay.io/prometheus/prometheus:v3.16.0
    ports:
      - "127.0.0.1:9090:9090"
    volumes:
      - ./prometheus:/etc/prometheus:ro
      - prometheus-data:/prometheus
    extra_hosts:
      - "host.docker.internal:host-gateway"
```

第二個，檔案**最下面**有 `# TODO 第 3 步：在這一行下面貼上 volumes`，在下面貼上（`volumes:` **靠最左邊，前面沒有空白**）：

```yaml
volumes:
  prometheus-data:
```

這幾行是什麼意思：

- `./prometheus:/etc/prometheus:ro`：把你剛剛建立 `prometheus.yml` 的那個資料夾，唯讀放進容器裡，Prometheus 啟動時會去讀它。
- `prometheus-data`：給 Prometheus 存歷史資料的地方，容器重開資料也不會不見。
- `extra_hosts`：讓 Prometheus 容器裡的 `host.docker.internal` 這個名字指向**筆電本身**。第 5 步才會用到，先貼上就好。

```bash
docker compose up -d
```

#### 3-3 確認 Prometheus 有讀到

用瀏覽器開 http://localhost:9090/targets ，會看到 `nginx` 這個 job，狀態是綠色的 **UP**。

到 http://localhost:9090/query ，在輸入框打：

```
nginx_http_requests_total
```

按 **Execute**，會看到一行結果和一個數字，就是 Nginx 到現在收過幾個請求。

:::spoiler 疑難排解
- 打不開 http://localhost:9090 ：用 `docker compose ps -a` 看 `prometheus` 的狀態。如果是 `Exited`，打 `docker compose logs prometheus | tail`，最後幾行通常會指出是哪個檔案、第幾行有錯。
  - `open /etc/prometheus/prometheus.yml: no such file or directory`：檔案名稱或位置不對。確認是 `prometheus/prometheus.yml`（`ls prometheus/` 看看）。
  - `yaml: line N: ...`：`prometheus.yml` 縮排錯了，`- job_name` 前面要 2 個空白。
  - 改好之後打 `docker compose up -d` 再啟動一次。
- Targets 頁顯示 **DOWN**，錯誤有 `connection refused` 或 `no such host`：`targets` 裡的名字或 port 打錯了，應該是 `nginx-exporter:9113`。改好後打 `docker compose restart prometheus`。
:::

#### 3-4 灌流量，看曲線往上衝

到目前為止只有你自己在連 Nginx。**另外開一個終端機分頁**，貼上這行，模擬很多人一起連網站：

```bash
while true; do curl -s -o /dev/null http://localhost:8080; done
```

它會一直跑、什麼都不印，這是正常的。回到瀏覽器的 http://localhost:9090/query ，查：

```
rate(nginx_http_requests_total[1m])
```

切到 **Graph** 分頁。`rate(...[1m])` 的意思是「過去 1 分鐘內，平均每秒多了幾個請求」，也就是**每秒請求數**。你會看到曲線從接近 0 一路往上衝（數字多大看你的筆電多快，幾十到幾百都有可能）。

這就是講義 Part 1 說的 Golden Signals 裡的 **Traffic**。

回到那個終端機分頁按 **Ctrl+C** 停掉，等一兩分鐘再看圖，曲線會降回去。

:::info
為什麼不直接看 `nginx_http_requests_total`？因為它是**累計總數**（Counter），只會一直變大，看不出「現在忙不忙」。`rate()` 把它換成「每秒多少」，才看得出流量的起伏。
:::

---

### 第 4 步：量筆電本身，結果踩到坑

Nginx 的數字有了，接下來想知道**筆電本身**的 CPU、記憶體、磁碟、網路。這些數字由 **node-exporter** 提供，它是一個專門把「主機狀態」翻成 Prometheus 格式的 exporter。

我們先用最直覺的方式：像其他服務一樣，把它放進一個容器裡跑。

#### 4-1 加上天真版 node-exporter

打開 `compose.yaml`，找到 `  # TODO 第 4 步：在這一行下面貼上 node-exporter...`，在下面貼上：

```yaml
  node-exporter:
    image: quay.io/prometheus/node-exporter:v1.13.1
    ports:
      - "127.0.0.1:9100:9100"
```

打開 `prometheus/prometheus.yml`，在**最後面**加一個 job（`- job_name` 前面一樣是 2 個空白，和上面的 `nginx` 對齊）：

```yaml
  - job_name: node
    static_configs:
      - targets: ["node-exporter:9100"]
```

改完設定要讓 Prometheus 重新讀一次：

```bash
docker compose up -d
docker compose restart prometheus
```

到 http://localhost:9090/targets ，確認 `nginx` 和 `node` 兩個都是 **UP**。

:::spoiler 解答（prometheus/prometheus.yml 這一步的樣子）
```yaml
global:
  scrape_interval: 5s
  evaluation_interval: 5s

scrape_configs:
  - job_name: nginx
    static_configs:
      - targets: ["nginx-exporter:9113"]

  - job_name: node
    static_configs:
      - targets: ["node-exporter:9100"]
```
:::

#### 4-2 填對照表

左邊在**終端機**打指令，右邊在 http://localhost:9090/query 查 PromQL，把兩邊的結果填進表格，最後判斷一不一樣。

| 項目 | 終端機指令 | 筆電的結果 | PromQL | Prometheus 的結果 | 一樣嗎？ |
|---|---|---|---|---|---|
| CPU 數 | `nproc` | | `count(node_cpu_seconds_total{mode="idle"})` | | |
| 記憶體總量（bytes） | `free -b`（看 `Mem:` 那行的 `total`） | | `node_memory_MemTotal_bytes` | | |
| 根目錄大小（bytes） | `df -B1 /`（看 `1B-blocks`） | | `node_filesystem_size_bytes{mountpoint="/"}` | | |
| 網卡 | `ip -br link`（看名稱、MAC、幾張） | | `node_network_info`（看 `device`、`address` 標籤、幾條） | | |

填表小提醒：

- 數字很長沒關係，比前幾位就好。
- `ip -br link` 的網卡名稱可能帶 `@if2` 之類的後綴（例如 `veth1a2b@if2`），比對時忽略 `@` 後面的部分。
- **根目錄**那一列如果查出來是空的（`Empty query result`），也是一種結果，照實填「查不到」。接著把 `{mountpoint="/"}` 拿掉，只查 `node_filesystem_size_bytes`，看看它看到的是哪些 `mountpoint`。
- **網卡**那一列，名稱可能剛好一樣（例如兩邊都有 `eth0`），**不要只看名稱**，要比對 `address`（MAC 位址，`xx:xx:xx:xx:xx:xx` 那串）和總共幾張。

填完之後想一想：**為什麼有些一樣、有些不一樣？**

:::spoiler 解答（助教測試機的實測結果與成因）
助教在一台 4 核、8 GB 的 Ubuntu 24.04 上量到的結果（你的數字會不同，但「一樣／不一樣」應該相同）：

| 項目 | 筆電的結果 | Prometheus 的結果 | 一樣嗎？ |
|---|---|---|---|
| CPU 數 | `4` | `4` | 一樣 |
| 記憶體總量 | `8326922240` | `8326922240` | 一樣 |
| 根目錄大小 | `/dev/sda1` `40483942400` | **查不到**（Empty query result） | 不一樣 |
| 網卡 | 好幾張：`lo`、`eth0`、`docker0`、`br-…`、數張 `veth…` | 2 條：`lo`、`eth0`；但這個 `eth0` 的 MAC 和筆電的不同 | 不一樣（名稱同、MAC 和張數不同） |

拿掉 `{mountpoint="/"}` 後，只會看到三個奇怪的掛載點：`/etc/hostname`、`/etc/hosts`、`/etc/resolv.conf`。

**成因：容器不是虛擬機。** 容器是用 Linux 的 **namespace** 把一個程式「關在自己的視角裡」，但 namespace 只隔離了**一部分**的東西：

- **CPU、記憶體一樣**：node-exporter 是讀 `/proc/stat`、`/proc/meminfo` 這兩個檔案拿到 CPU 和記憶體的。這兩個檔案**沒有 namespace**，容器裡讀到的就是整台筆電的值。（btop 也是讀同樣的檔案，所以和你第 0 步記下的數字一致。）
- **根目錄不一樣**：檔案系統受 **mount namespace** 隔離。容器有自己的一份掛載表，它的 `/` 是 Docker 疊出來的 overlay 檔案系統，不是筆電的硬碟；node-exporter 預設會略過 overlay 這種檔案系統，所以 `mountpoint="/"` 直接查不到。剩下那三個 `/etc/...` 是 Docker 從筆電塞進容器的單一檔案，所以才會冒出來。
- **網卡不一樣**：網路受 **network namespace** 隔離。容器只看得到 Docker 發給它的那張虛擬網卡（容器裡也叫 `eth0`，但 MAC 不同），看不到筆電真正的網卡。

注意，**不是**「容器把所有資源都隔離了」：如果是那樣，CPU 和記憶體也應該不一樣才對。
:::

---

### 第 5 步：修正版 node-exporter

既然問題出在 namespace，修正的方法就是讓 node-exporter **跳過**那幾個 namespace，直接用筆電的。

#### 5-1 換成修正版

打開 `compose.yaml`，把第 4 步貼的那段 `node-exporter:`（4 行）**整段刪掉**，在同一個位置換成：

```yaml
  node-exporter:
    image: quay.io/prometheus/node-exporter:v1.13.1
    network_mode: host
    pid: host
    volumes:
      - /:/host:ro,rslave
    command:
      - --path.rootfs=/host
```

每一行在做什麼：

| 設定 | 跳過哪個 namespace | 作用 |
|---|---|---|
| `network_mode: host` | network | 直接用筆電的網路，看得到筆電真正的網卡 |
| `pid: host` | pid | 看得到筆電上所有的程式，不是只有容器裡那幾個 |
| `/:/host:ro,rslave` | mount | 把筆電的根目錄唯讀放進容器的 `/host` |
| `--path.rootfs=/host` | （搭配上一行） | 告訴 node-exporter：筆電的檔案系統在 `/host` 底下 |

注意修正版**沒有 `ports`**：用了 host 網路，容器就直接聽在筆電的 9100 port，不需要（也不能）再設 `ports`。

```bash
docker compose up -d
```

:::spoiler 疑難排解
- `yaml: line N: ...`：縮排錯了。`network_mode`、`pid`、`volumes`、`command` 都要和 `image:` 對齊（4 個空白），底下的 `- ` 再多 2 格。
- 出現兩個 `node-exporter:`（舊的沒刪乾淨）：Compose 會報 `mapping key "node-exporter" already defined`，把舊的那段刪掉。
:::

#### 5-2 第二個坑

到 http://localhost:9090/targets 看 `node` 那一行。等 10 秒左右重新整理，它會變成紅色的 **DOWN**，錯誤訊息是：

```
Get "http://node-exporter:9100/metrics": dial tcp: lookup node-exporter on 127.0.0.11:53: server misbehaving
```

讀讀看這句話：Prometheus 去問 `127.0.0.11`（Docker 內建的 DNS）「`node-exporter` 這個名字在哪」，結果問不到。

想一想：node-exporter 現在用的是**筆電的網路**（`network_mode: host`），它還在 Docker 幫容器們建的那個網路裡嗎？Prometheus 要用什麼位址才能連到「筆電本身」的 9100 port？

提示：回去看第 3 步貼的 `extra_hosts` 那一段。

想好之後，把 `prometheus/prometheus.yml` 裡 `node` 的 target 改掉，再重新讀設定：

```bash
docker compose restart prometheus
```

約 10 秒後重新整理 Targets 頁，`node` 回到 **UP**。

:::spoiler 解答（prometheus/prometheus.yml 的 node job）
```yaml
  - job_name: node
    static_configs:
      - targets: ["host.docker.internal:9100"]
```
第 3 步貼的 `extra_hosts: host.docker.internal:host-gateway`，讓 Prometheus 容器裡的 `host.docker.internal` 這個名字指向筆電本身。node-exporter 用了 host 網路，就是直接聽在筆電的 9100 port 上，所以要用這個名字去連。

這也是在說「容器的網路和主機的網路不一樣」：在容器裡，`localhost` 是容器自己，不是筆電。

另外注意：其他服務的 `ports` 都寫成 `127.0.0.1:...`，只有你的筆電自己連得到；修正版 node-exporter 用了 host 網路，它聽的是筆電所有網卡的 9100，同一個網路的人也連得到。這是為了讓 Prometheus 容器能從 Docker 網路連進來，代價是多開了一個 port。
:::

:::spoiler 疑難排解：改了 target 還是 DOWN，錯誤是 `context deadline exceeded`
錯誤長這樣：
```
Get "http://host.docker.internal:9100/metrics": context deadline exceeded
```
這通常是你自己開過 Ubuntu 的防火牆 ufw，它擋住了容器連到筆電的 9100 port。先確認：
```bash
sudo ufw status
```
如果顯示 `Status: active`，加一條規則，只允許 Docker 的內部網段連 9100：
```bash
sudo ufw allow from 172.16.0.0/12 to any port 9100 proto tcp
```
約 10 秒內 target 會回到 UP。（Ubuntu 預設 ufw 是 `inactive`，沒開過的人不會遇到。）
:::

#### 5-3 再查一次對照表

回 http://localhost:9090/query 再查一次第 4 步的四條 PromQL。這次根目錄查得到了，大小和 `df -B1 /` 一樣；網卡也變成筆電真正的那些：比對 `lo`、`eth0`、`docker0` 的名稱和 MAC，應該和 `ip -br link` 一樣。（總張數可能差一兩張，例如剛建立或剛消失的 `veth`，不用在意；`ip -br link` 裡的名稱會帶 `@if2` 之類的後綴，比對時忽略它。）

:::info
換版本之後，Prometheus **有可能**還留著舊的天真版資料，看起來「多出幾條」。如果真的看到，看每一行的 `instance` 標籤：`node-exporter:9100` 是舊的，忽略它；`host.docker.internal:9100` 才是新的。
:::

---

### 第 6 步：Nginx 掛了，告警要響

我們不可能 24 小時盯著圖。告警（alert）就是「條件成立就通知人」。

#### 6-1 寫告警規則

新建 `prometheus/alerts.yml`：

```bash
nano prometheus/alerts.yml
```

貼上：

```yaml
groups:
  - name: nginx
    rules:
      - alert: NginxDown
        expr: nginx_up == 0
        for: 30s
        annotations:
          summary: "Nginx 已經掛掉超過 30 秒"
```

意思是：`nginx_up` 等於 0（exporter 讀不到 Nginx）**持續 30 秒**，就發出告警 `NginxDown`。

再打開 `prometheus/prometheus.yml`，告訴 Prometheus 有這個規則檔。在 `global:` 那一段和 `scrape_configs:` 中間加上（**靠最左邊，前面沒有空白**）：

```yaml
rule_files:
  - /etc/prometheus/alerts.yml
```

（路徑是 `/etc/prometheus/`，因為第 3 步把 `prometheus/` 資料夾放進容器的這個位置了。）

```bash
docker compose restart prometheus
```

打開 http://localhost:9090/alerts ，會看到 `NginxDown`，狀態是 **INACTIVE**（綠色，代表條件不成立、一切正常）。重開後最多 5 秒內可能暫時空白，等幾秒再重新整理。

:::spoiler 解答（prometheus/prometheus.yml 完整的樣子）
```yaml
global:
  scrape_interval: 5s
  evaluation_interval: 5s

rule_files:
  - /etc/prometheus/alerts.yml

scrape_configs:
  - job_name: nginx
    static_configs:
      - targets: ["nginx-exporter:9113"]

  - job_name: node
    static_configs:
      - targets: ["host.docker.internal:9100"]
```
:::

:::spoiler 疑難排解
- http://localhost:9090 打不開了：設定檔有錯，Prometheus 起不來。打 `docker compose logs prometheus | tail`，最後幾行會有檔名和行號（例如 `/etc/prometheus/alerts.yml: yaml: line 4: ...`）。行號只是大概位置，請檢查整條規則每個欄位的縮排（`alert`、`expr`、`for`、`annotations` 要對齊）。改好之後打 `docker compose up -d`。
- Alerts 頁是空的：`rule_files` 沒加，或路徑打錯（要是 `/etc/prometheus/alerts.yml`，不是 `prometheus/alerts.yml`）。
:::

#### 6-2 把 Nginx 打掛

```bash
docker compose stop nginx
```

一直重新整理 http://localhost:9090/alerts ：

1. 約 5～10 秒後，規則變成 **PENDING**（黃色）：條件成立了，但還沒滿 30 秒，先觀察。
2. 約 30～40 秒後，變成 **FIRING**（紅色）：確定出事，告警發出。

實際工作中，FIRING 會接到 Email、Slack、手機通知，值班工程師就是這樣在半夜被叫醒的。

把 Nginx 救回來：

```bash
docker compose start nginx
```

幾秒後告警消失，回到 INACTIVE。

:::info
想一想：
1. 為什麼要設 `for: 30s`，而不是一讀不到就馬上告警？（提示：網路偶爾掉一次封包，值得把人叫醒嗎？）
2. Prometheus 自己也有一個 metric 叫 `up`，代表「我讀不讀得到這個 target」。Nginx 掛掉的時候，去查 `up{job="nginx"}` 會是多少？為什麼這裡要用 `nginx_up`，不用 `up`？
:::

:::spoiler 解答（第 2 題）
`up{job="nginx"}` 還是 **1**。Prometheus 讀的是 nginx-exporter，exporter 本身好好的，所以 `up` 是 1；是 exporter 讀不到 Nginx，才把 `nginx_up` 設成 0。告警要量的是「你真正在乎的東西」，不是「中間那個翻譯有沒有活著」。
:::

---

### 第 7 步：看一眼正式環境長什麼樣：Grafana

Prometheus 的網頁適合查東西，但不適合一直掛在螢幕上看。正式環境會用 **Grafana** 把常看的圖排成一張儀表板。這一步的儀表板已經做好了，取消兩行註解就能看。

打開 `compose.yaml`，最上面有：

```yaml
# include:
#   - grafana/compose.yaml
```

把這兩行開頭的 `# ` 刪掉，變成（`include:` 靠最左邊，`- grafana` 前面 2 個空白）：

```yaml
include:
  - grafana/compose.yaml
```

```bash
docker compose up -d
```

再到另一個終端機分頁，把第 3 步的流量重新開起來，等一下圖上才有東西看：

```bash
while true; do curl -s -o /dev/null http://localhost:8080; done
```

打開 http://localhost:3000/ ，不用登入，直接就是「Nginx 監控」儀表板，有 5 張圖：

- Nginx 每秒請求數
- Nginx 連線數
- Nginx 活著嗎（nginx_up）
- CPU 使用率
- 記憶體使用率

前三張來自第 2 步的 nginx-exporter，後兩張來自第 5 步的 node-exporter。整個 Lab 做的事，最後就變成這一張圖。

做完記得回到流量那個分頁按 **Ctrl+C**。

:::spoiler 疑難排解
- `docker compose up -d` 很久沒結束：沒做課前準備的話，這時才開始下載 Grafana 映像，助教測試時約 50 秒，教室網路可能更久。
- 打開是空白或一直轉：Grafana 第一次啟動要 10～25 秒，等一下再重新整理。
- 圖上「No data」：時間範圍調成 `Last 15 minutes`；或是 Prometheus 的 Targets 頁有 target 是 DOWN。
:::

#### 但是……

回到前言的故事。值班工程師收到的警告是「**加選頁面回應變慢**」，有些同學要等 3 秒。

看看你的儀表板：每秒請求數有了、連線數有了、Nginx 有沒有活著有了、CPU 和記憶體也有了。

**可是，沒有任何一張圖告訴你「每個請求花了多久」。**

還記得第 1 步嗎？stub_status 從頭到尾只給了連線數和請求總數。就算真的有人在等 3 秒，這張儀表板也看起來一切正常；Nginx 沒掛，第 6 步的告警也不會響。

就算我們想辦法再加一張「回應時間」的圖，頂多也只能看到「有些請求很慢」。**是誰慢？慢在程式的哪一步？** 這些都是我們事前沒想到要量的問題。

接下來，講師會在另一台機器上，用另一種方式把這 3 秒找出來。
