## Lab：幫選課系統裝上監控

:::info
**給助教：時間分配與砍步驟順序**

| 步驟 | 內容 | 時間 |
|---|---|---|
| 0 | btop、檢查 Docker | 10 分 |
| 1 | clone、啟動選課服務 | 5 分 |
| 2 | 在 `app.py` 加 Counter 和 `/metrics` | 15 分 |
| 3 | 加 Prometheus、填 scrape 設定、第一條 PromQL | 15 分 |
| 4 | 天真版 node-exporter、填對照表 | 15 分 |
| 5 | 修正版 node-exporter、第二個坑 | 10 分 |
| 6 | loadgen 搶課高峰（**必做**） | 10 分 |
| 7 | 告警：停掉服務，看 Pending → Firing | 10 分 |
| 8 | Grafana 儀表板 | 5 分 |
| — | 講師 trace 示範（學生只看；腳本見 solution 的 `docs/demo-script.md`） | 10 分 |

時間不夠時，**依序**砍：
1. 第 8 步改由講師投影展示。
2. 第 5 步不讓學生自己想，直接打開解答照抄。
3. 第 7 步改由講師示範。

**時間估計：** 學生有做課前準備時，全部約 65～90 分鐘（彩排實測指令只花幾分鐘，其餘是閱讀、打字、看網頁）。**沒做課前準備的話，第 1、3、4、8 步會因為教室網路慢（clone、build、下載三個映像，Grafana 映像近 2 GB）而超時，強烈建議上課前一週公告要做課前準備。**

**第 4 步最容易超時**：4-2 要打 4 條 PromQL、讀 label、填 4 列對照表，常常要 12～18 分鐘。可以請兩人一組分工填表（一人查 CPU／記憶體，一人查根目錄／網卡），或先要求只做前兩列。

**第 6 步一定要保留**，學生必須親眼看到搶課高峰時曲線往上衝。

**發布前檢查：** GitHub repo 的預設分支必須是 `main`（否則學生 clone 下來會是空的工作目錄）。clone 網址是 `https://github.com/Hikana/lsa-demo.git`，clone 時指定資料夾名 `lsa-monitoring-lab`，後面的 `cd` 才對得上。
:::

這個 Lab 會接手前言的選課系統。我們從一個「什麼監控都沒有」的選課服務開始，每一步加上一樣東西，最後得到一套完整的 monitoring：

```
選課服務 ──(/metrics)──┐
                        ├──> Prometheus ──> 告警
筆電本身 ──(node-exporter)┘        │
                                   └──> Grafana 儀表板
```

做法很簡單：repo 裡的 `compose.yaml` 是一張「裝了什麼」的清單，每一步就把清單上的一行取消註解（刪掉 `# `）。

:::warning
**每一步都請照著打，不要跳步。** 卡住超過 3 分鐘就舉手，或打開該步的「解答」對照。解答是給你卡住時對答案用的，先自己試過再打開，學到的會比較多。
:::

---

### 課前準備（選做）

如果你上課前有空，先在家裡做完這一段，上課就不用等下載（全班一起下載會很慢）。沒做也沒關係，第 0、1 步會帶你從頭做。

1. 照第 0 步的「安裝 Docker」（0-2）裝好 Docker，並通過「檢查 Docker」（0-3）的三項檢查。安裝結束時如果看到 kernel 或「Restarting the system to load the new kernel...」「重開機」之類的訊息，**可以忽略，不用重開機**。
2. 照第 1 步 clone repo（只做 `git clone` 和 `cd`，不用啟動）。
3. 先把之後會用到的映像下載好：

   ```bash
   cd ~/lsa-monitoring-lab
   docker compose build
   docker pull quay.io/prometheus/prometheus:v3.16.0
   docker pull quay.io/prometheus/node-exporter:v1.13.1
   docker pull docker.io/grafana/grafana:13.2.7
   ```

   `docker compose build` 會下載 Python 映像並裝好選課服務需要的套件；後面三行是 Prometheus、node-exporter、Grafana。每一行輸出裡出現 `Status: Downloaded newer image ...` 或 `Status: Image is up to date ...` 就是成功（它通常在倒數第二行，最後一行是映像名稱）。

4. **上課前一天**再執行一次 `cd ~/lsa-monitoring-lab && git pull`，拿最新版的檔案（助教可能在這之後修正過內容）。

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

先用眼睛看一下 CPU 有幾條核心、記憶體 Total 大概多少（btop 顯示的是 GiB）。按 `q` 離開 btop，再打這兩行，把**精確數字**記下來，第 4 步要拿來對照（注意 `free -b` 的單位是 bytes，和 btop 的 GiB 不同）：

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

預期：`Docker Compose version v2.20` 以上（例如助教測試時是 `Docker Compose version v5.8.1`）。版本太舊的話，後面 `include:` 會不能用。

```bash
docker info --format '{{.ServerVersion}} {{.SecurityOptions}}'
```

預期：印出版本號和一串安全選項，類似 `29.10.1 [name=apparmor,profile=default name=seccomp,profile=builtin name=cgroupns]`（細節可能略有不同）。**裡面不能有 `rootless`**；有的話代表你裝成 rootless 模式。如果印出 `permission denied`，見下方疑難排解。

```bash
snap list docker
```

預期：`error: no matching snaps installed`。如果列出了 docker，代表你裝了 snap 版，請先 `sudo snap remove docker`，再回到 0-2 重裝。

（如果你曾經裝過 Docker Desktop，再多跑一個 `docker context show`，預期印出 `default`。）

:::spoiler 疑難排解
- `permission denied while trying to connect to the docker API at unix:///var/run/docker.sock`（不同版本字樣可能略有不同，重點是 `permission denied`）：`usermod` 還沒生效。登出再登入，或先打 `newgrp docker`。
- `docker: 'compose' is not a docker command`：沒裝到 `docker-compose-plugin`，重跑 0-2 最後的 `apt-get install` 那一行。
:::

---

### 第 1 步：把選課系統跑起來

:::info
**如果課前已經 clone 過，跳過 `git clone` 那行，直接 `cd ~/lsa-monitoring-lab`。** 如果貼了 `git clone` 之後看到 `fatal: destination path 'lsa-monitoring-lab' already exists and is not an empty directory.`，意思就是你已經 clone 過了，不是壞掉，直接 `cd ~/lsa-monitoring-lab` 就好。
:::

```bash
cd ~
git clone https://github.com/Hikana/lsa-demo.git lsa-monitoring-lab
cd ~/lsa-monitoring-lab
```

**之後所有指令都在 `~/lsa-monitoring-lab` 這個資料夾裡打。** 如果看到 `no configuration file provided: not found`，代表你不在這個資料夾，先 `cd ~/lsa-monitoring-lab` 再重打。

先看一下主檔 `compose.yaml`：

```bash
cat compose.yaml
```

```yaml
include:
  - app/compose.yaml
  # 之後的實驗會在這裡加上其他服務，例如：
  # - loadgen/compose.yaml  # 模擬九點開放選課的流量
  # - prometheus/compose.yaml
  # - grafana/compose.yaml  # 儀表板：開 http://localhost:3000 看「選課系統」（免登入）
  # node-exporter 有兩個版本，一次只能 include 其中一個（兩個服務同名，同時 include 不會報錯，但會被合併成一個奇怪的設定）：
  # 步驟 4（先看天真版的問題）：
  # - node-exporter/compose.naive.yaml
  # 步驟 5（改好修正版後）：把上面那行註解掉，改成 include 這一行：
  # - node-exporter/compose.yaml
```

`include:` 底下目前只有一行 `app/compose.yaml`，也就是選課服務。其他行前面有 `#`，代表還沒啟用。這份清單就是「目前裝了什麼」。

啟動：

```bash
docker compose up -d
```

第一次會花一兩分鐘下載和建置。最後看到類似下面這行就是啟動了（前面的 `✔` 不一定會出現）：

```
 ✔ Container lsa-monitoring-lab-app-1  Started
```

用瀏覽器打開 http://localhost:8000 ，會看到「選課系統」的表格，列出 5 門課。隨便挑一門，學號欄位填 `s112000001`，按「加選」。畫面會顯示：

```
{"result":"success"}
```

按瀏覽器的「上一頁」回去，多加選幾門課。

:::info
現在的選課服務是「黑盒子」：它有沒有在動、今天被加選了幾次、有幾次額滿，除了一直按按鈕，我們完全沒辦法知道。下一步就要讓它自己把這些數字講出來。
:::

---

### 第 2 步：在選課服務裡加上第一個 metric

回想講義前面的例子：

`http_requests_total{page="加選", status="成功"}  15234`

一個 metric 有**名稱、標籤、數值**三個部分。這一步我們要讓選課服務吐出這樣一個 metric：

`course_enroll_total{course="IM201", result="success"}  3`

意思是：「IM201 這門課，加選成功，到目前為止 3 次」。

#### 2-1 先確認現在沒有 metric

打開 http://localhost:8000/metrics ，會看到 `Not Found`。這是正常的，我們還沒做。

#### 2-2 改程式

用你習慣的編輯器打開 `app/app.py`（例如 `nano app/app.py`）。裡面有 4 個 `TODO`，照提示一個一個補：

| TODO | 要做什麼 |
|---|---|
| TODO 1 | 匯入 `prometheus_client` 的 `Counter` 和 `make_wsgi_app`（程式碼在提示裡，照抄即可） |
| TODO 2 | 定義一個 Counter，名稱 `course_enroll_total`，標籤是 `course` 和 `result`，變數名稱叫 `ENROLL_COUNTER` |
| TODO 3 | 每次加選完，把對應的計數加 1 |
| TODO 4 | 把 `/metrics` 掛到 app 上（程式碼在提示裡，照抄即可） |

:::info
**Counter（計數器）** 是最簡單的 metric：一個只會往上加的數字。「今天加選了幾次」就是一個 Counter。
寫 `Counter(...)` 時，括號裡依序放三樣東西：**名稱**、**一句說明**（隨你寫）、**標籤名稱的清單**。
:::

**TODO 1 和 TODO 4**：提示裡已經有完整的程式碼。把 `提示：` 後面（或 `# 提示：` 下一行 `# ` 後面）的程式碼，**另起新的一行**照抄上去，**不要**抄到 `#` 和 `提示：`。例如 TODO 1 的提示是：

```python
# 提示：from prometheus_client import Counter, make_wsgi_app
```

你要新增的那一行是：

```python
from prometheus_client import Counter, make_wsgi_app
```

（只把 `# ` 刪掉是不行的，會留下 `提示：` 這幾個字，Python 看不懂。）

**TODO 2 和 TODO 3**：照提示自己寫。

不管哪一個，新寫的那行**縮排要和它上下的程式碼對齊**（Python 用縮排判斷程式碼屬於哪一段）：TODO 1、2、4 在最外層，前面不留空白；TODO 3 在 `enroll()` 裡面，前面 4 個空白。

:::spoiler 解答（app/app.py 改完的四處）
TODO 1：
```python
from prometheus_client import Counter, make_wsgi_app
```

TODO 2：
```python
ENROLL_COUNTER = Counter(
    "course_enroll_total", "Course enrollment attempts", ["course", "result"]
)
```

TODO 3（在 `enroll()` 裡，`return` 的上面，前面縮排 4 個空白）：
```python
    ENROLL_COUNTER.labels(course=course_id, result=result).inc()
```

TODO 4（檔案最後，不用縮排）：
```python
app.wsgi_app = DispatcherMiddleware(app.wsgi_app, {"/metrics": make_wsgi_app()})
```
:::

#### 2-3 重新建置並確認

改了程式碼，要重新建置映像才會生效：

```bash
docker compose up -d --build
```

`up -d --build` 印出一排 `Started` 不代表程式真的在跑。打 `docker compose ps -a`，如果 `app` 的狀態是 `Exited`，就是 Python 程式有錯，看下面的疑難排解（`docker compose logs app`）。

再打開 http://localhost:8000/metrics 。這次不是 `Not Found`，而是一大串文字。這是 Prometheus 的格式，很多行是 Python 本身的資訊（`python_`、`process_` 開頭），先不用管。

找 `course_enroll`（瀏覽器按 Ctrl+F）。**如果找不到，是因為服務重新啟動後還沒有人加選**：回 http://localhost:8000 加選一次，再重新整理 `/metrics`。或在終端機打：

```bash
curl -s -X POST http://localhost:8000/enroll -d course_id=IM201 -d student_id=s112000001
curl -s http://localhost:8000/metrics | grep course_enroll_total
```

預期看到：

```
{"result":"success"}
# HELP course_enroll_total Course enrollment attempts
# TYPE course_enroll_total counter
course_enroll_total{course="IM201",result="success"} 1.0
```

（`HELP` 後面那句是你在 TODO 2 寫的說明，不一樣沒關係。）

多加選幾次、換不同的課，看數字和標籤怎麼變。對照講義：`course_enroll_total` 是**名稱**、`{course="IM201",result="success"}` 是**標籤**、`1.0` 是**數值**。

:::spoiler 疑難排解
- 打開 http://localhost:8000 連不上：程式可能有語法錯誤，服務起不來。打 `docker compose logs app` 看最後幾行的錯誤訊息（例如 `IndentationError` 是縮排錯、`NameError` 是名字打錯），改好後再跑一次 `docker compose up -d --build`。`docker compose ps -a` 看到 `Exited` 也是同一個原因。
- `/metrics` 還是 `Not Found`：TODO 4 沒做，或忘了 `--build`。
:::

---

### 第 3 步：請 Prometheus 定期來收數字

`/metrics` 只是「現在的數字」。Prometheus 會每隔幾秒去讀一次，存成「時間＋數字」的紀錄（時間序列），我們才能看趨勢、設告警。

#### 3-1 把 Prometheus 加進清單

編輯 `compose.yaml`，啟用 Prometheus 那一行。啟用後，`include:` 底下實際生效的清單會是：

```yaml
include:
  - app/compose.yaml
  - prometheus/compose.yaml
```

:::warning
找到 `  # - prometheus/compose.yaml` 那一行，刪掉 `# ` 就好，**前面兩個空白要留著**。改完用上面的清單對照（`#` 開頭的說明行不用管；只看沒有 `#` 的那幾行）。
:::

```bash
docker compose up -d
```

打開 http://localhost:9090/targets 。這一頁列出 Prometheus 要去讀的對象（target），**現在是空的**，因為還沒告訴它要讀誰。

#### 3-2 告訴 Prometheus 去哪裡讀

打開 `prometheus/prometheus.yml`，照 `TODO 1` 的註解新增一個 job。

:::warning
檔案裡**已經有** `scrape_configs:` 這一行了（就在 TODO 註解的上面），**不要再貼一次**。你只要在它底下（縮排 2 格）接上下面這一段（`< >` 的地方換成你的答案，`< >` 本身也要拿掉）：
:::

```yaml
  - job_name: <job 名稱>
    static_configs:
      - targets: ["<主機名稱>:<port>"]
```

提示：compose 裡的服務可以直接用「服務名稱」當主機名稱。選課服務的服務名稱和 port，打開 `app/compose.yaml` 就看得到。

改完之後，叫 Prometheus 重新讀設定檔（不用重開容器）：

```bash
curl -X POST http://localhost:9090/-/reload
```

成功的話**什麼都不會印出來**。如果印出 `failed to reload config`，代表 YAML 有錯，看錯誤訊息裡的行號修正後再 reload 一次。

:::spoiler 疑難排解
- `/targets` 的 `course-app` 是紅色 **DOWN**，錯誤訊息有 `connection refused`（例如 `dial tcp 172.18.0.2:8080: connect: connection refused`）：target 的主機名稱或 port 寫錯了。打開 `app/compose.yaml` 對照服務名稱和 port（`"127.0.0.1:8000:8000"` 最後那個是容器內的 port，Prometheus 連的是它），改好後再 reload 一次。
- 印出 `yaml: unmarshal errors: line 21: field scrape_configs already set in type config.plain`：意思是「`scrape_configs:` 出現了兩次」。檔案裡原本就有一行 `scrape_configs:`，你又貼了一行。把你貼的那行 `scrape_configs:` 刪掉，只留 `- job_name` 以下的部分（縮排 2 格，放在原本那行底下）。
:::

重新整理 http://localhost:9090/targets ，會看到一個 `course-app`，狀態是綠色的 **UP**。

:::spoiler 解答（prometheus/prometheus.yml）
```yaml
scrape_configs:
  - job_name: course-app
    static_configs:
      - targets: ["app:8000"]
```
`app` 是 `app/compose.yaml` 裡的服務名稱，`8000` 是選課服務的 port。
:::

#### 3-3 第一條 PromQL

PromQL 是 Prometheus 的查詢語言。打開 http://localhost:9090/query ，在上方的輸入框打：

```
course_enroll_total
```

按 **Execute**。在 **Table** 分頁會看到你剛剛加選過的課，每個「課程 × 結果」組合一行，數值和 `/metrics` 上的一樣。切到 **Graph** 分頁，可以看到這幾個數字隨時間的變化。

再試一條：

```
up
```

`up` 是 Prometheus 自動產生的：每個 target 一條，`1` 代表讀得到、`0` 代表讀不到。第 7 步的告警會用到它。

---

### 第 4 步：量筆電本身，結果踩到坑

選課服務的數字有了，接下來想知道**筆電本身**的 CPU、記憶體、磁碟、網路。這些數字由 **node-exporter** 提供，它就是一個專門把「主機狀態」翻成 `/metrics` 格式的小程式。

我們先用最直覺的方式：像其他服務一樣，把它放進一個容器裡跑。

#### 4-1 加上天真版 node-exporter

編輯 `compose.yaml`，找到 `  # - node-exporter/compose.naive.yaml`，刪掉 `# `（前面兩個空白留著）。生效的清單：

```yaml
include:
  - app/compose.yaml
  - prometheus/compose.yaml
  - node-exporter/compose.naive.yaml
```

編輯 `prometheus/prometheus.yml`，照 `TODO 2` 再加一個 job：`job_name` 叫 `node`，target 是 `node-exporter:9100`。寫法和第 3 步的 `course-app` 一樣，接在它下面，**縮排也要一樣**：`- job_name` 的 `-` 前面有 2 個空白，不要貼到檔案最後面變成頂格。

```bash
docker compose up -d
curl -X POST http://localhost:9090/-/reload
```

到 http://localhost:9090/targets ，確認 `course-app` 和 `node` 兩個都是 **UP**。

:::spoiler 解答（prometheus/prometheus.yml 這一步的樣子）
```yaml
scrape_configs:
  - job_name: course-app
    static_configs:
      - targets: ["app:8000"]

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
| 網卡 | 9 張：`lo`、`eth0`、`docker0`、`br-…`、數張 `veth…`；`eth0` 的 MAC 是 `bc:24:11:74:6d:32` | 2 條：`lo`、`eth0`；但這個 `eth0` 的 MAC 是 `4a:95:4f:82:d5:b4` | 不一樣（名稱同、MAC 和張數不同） |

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

#### 5-1 改 node-exporter/compose.yaml

打開 `node-exporter/compose.yaml`，照檔案開頭的 4 個 TODO，在 `node-exporter:` 底下補上設定。格式提示：`network_mode`、`pid`、`command`、`volumes` 都要和 `image:` 對齊，前面 4 個空白。

```yaml
services:
  node-exporter:
    image: quay.io/prometheus/node-exporter:v1.13.1
    network_mode: <...>
    pid: <...>
    command:
      - <啟動參數>
    volumes:
      - <主機路徑>:<容器路徑>:<選項>
```

:::spoiler 疑難排解
- `docker compose up -d` 印出 `failed to parse .../node-exporter/compose.yaml: yaml: line 21: mapping values are not allowed in this context`：代表 YAML 縮排不對，某個欄位的位置錯了（行號和路徑會指出是哪個檔案、大約哪一行）。回頭檢查 `network_mode`、`pid`、`command`、`volumes` 是不是都和 `image:` 對齊（4 個空白），`command` 和 `volumes` 底下的 `- ` 項目則再多縮 2 格。
:::

:::spoiler 解答（node-exporter/compose.yaml）
```yaml
services:
  node-exporter:
    image: quay.io/prometheus/node-exporter:v1.13.1
    # 用主機的網路（跳過 network namespace）：網卡流量才是主機的。
    # 注意：host 網路模式下不能設 ports；容器直接聽主機的 9100。
    # Prometheus 靠 prometheus/compose.yaml 裡的 extra_hosts（host.docker.internal:host-gateway）
    # 以 host.docker.internal:9100 連到主機上的 node-exporter。
    network_mode: host
    # 跳過 pid namespace：看得到主機的行程，行程相關的指標才是主機的。
    pid: host
    command:
      # 告訴 node-exporter 到 /host 底下讀主機的檔案系統（磁碟用量等）。
      - --path.rootfs=/host
    volumes:
      # 唯讀掛入主機根目錄（跳過 mount namespace）；rslave 讓之後主機新掛載的目錄也看得到。
      - /:/host:ro,rslave
```
:::

#### 5-2 換成修正版

編輯 `compose.yaml`，兩個版本不能同時 include（服務同名）。兩個都留著不會報錯，但會被合併成一個奇怪的設定，結果不是你要的 —— 所以一定要把天真版那行註解回去：

1. 在 `  - node-exporter/compose.naive.yaml` 的 `-` 前面加回 `# `，變回 `  # - node-exporter/compose.naive.yaml`。
2. 找到 `  # - node-exporter/compose.yaml`，刪掉 `# `。

生效的清單：

```yaml
include:
  - app/compose.yaml
  - prometheus/compose.yaml
  - node-exporter/compose.yaml
```

```bash
docker compose up -d
```

#### 5-3 第二個坑

到 http://localhost:9090/targets 看 `node` 那一行。等 10 秒左右重新整理，它會變成紅色的 **DOWN**，錯誤訊息是：

```
Get "http://node-exporter:9100/metrics": dial tcp: lookup node-exporter on 127.0.0.11:53: server misbehaving
```

讀讀看這句話：Prometheus 去問 `127.0.0.11`（Docker 內建的 DNS）「`node-exporter` 這個名字在哪」，結果問不到。

想一想：node-exporter 現在用的是**筆電的網路**（`network_mode: host`），它還在 Docker 幫容器們建的那個網路裡嗎？Prometheus 要用什麼位址才能連到「筆電本身」的 9100 port？

提示：打開 `prometheus/compose.yaml`，看 `extra_hosts` 那一段。

把 `prometheus/prometheus.yml` 裡 `node` 的 target 改掉，再 reload：

```bash
curl -X POST http://localhost:9090/-/reload
```

約 5～10 秒後重新整理 Targets 頁，`node` 回到 **UP**。

:::spoiler 解答（prometheus/prometheus.yml 的 node job）
```yaml
  # node-exporter 跑在主機上，容器要透過 host.docker.internal 才連得到
  - job_name: node
    static_configs:
      - targets: ["host.docker.internal:9100"]
```
`prometheus/compose.yaml` 裡的 `extra_hosts: host.docker.internal:host-gateway`，讓 Prometheus 容器裡的 `host.docker.internal` 這個名字指向筆電本身。node-exporter 用了 host 網路，就是直接聽在筆電的 9100 port 上，所以要用這個名字去連。

這也是在說「容器的網路和主機的網路不一樣」：在容器裡，`localhost` 是容器自己，不是筆電。

另外注意：其他服務的 `ports` 都寫成 `127.0.0.1:...`，只有你的筆電自己連得到；修正版 node-exporter 用了 host 網路、不能設 `ports`，所以它聽的是筆電所有網卡的 9100，同一個網路的人也連得到。這是為了讓 Prometheus 容器能從 Docker 網路連進來，代價是多開了一個 port。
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

#### 5-4 再查一次對照表

回 http://localhost:9090/query 再查一次第 4 步的四條 PromQL。這次根目錄查得到了，大小和 `df -B1 /` 一樣；網卡也變成筆電真正的那些：比對 `lo`、`eth0`、`docker0` 的名稱和 MAC，應該和 `ip -br link` 一樣。（總張數可能差一兩張，例如剛建立或剛消失的 `veth`，不用在意；`ip -br link` 裡的名稱會帶 `@if2` 之類的後綴，比對時忽略它。）

:::info
換版本之後，Prometheus **有可能**還留著舊的天真版資料（通常很快就消失，但偶爾會殘留一下），看起來「多出幾條」。如果真的看到，看每一行的 `instance` 標籤：`node-exporter:9100` 是舊的，忽略它；`host.docker.internal:9100` 才是新的。也可以直接只查新的：

```
node_network_info{instance="host.docker.internal:9100"}
```
:::

---

### 第 6 步：九點開放選課（必做）

到目前為止，選課服務只有你一個人在按。這一步加上 **loadgen**，模擬「九點一到，全校同學一起搶課」。

編輯 `compose.yaml`，找到 `  # - loadgen/compose.yaml  # 模擬九點開放選課的流量`，刪掉**開頭**的 `# `（後面那段說明留著沒關係）。生效的清單：

```yaml
include:
  - app/compose.yaml
  - loadgen/compose.yaml
  - prometheus/compose.yaml
  - node-exporter/compose.yaml
```

```bash
docker compose up -d
docker compose logs -f loadgen
```

loadgen 一開始每秒只送 2 筆加選（平常），**啟動約 1 分鐘後**進入「九點開放」，每秒 50 筆，持續 4 分鐘。log 每 10 秒印一行（括號裡的數字每個人會略有不同）：

```
[平常] 目前每秒 2 筆（過去 10 秒：有回應 20、失敗 0）
...
[九點開放] 目前每秒 50 筆（過去 10 秒：有回應 ...、失敗 0）
```

看到 `[九點開放]` 之後按 Ctrl+C 離開 log（loadgen 會繼續跑），到 http://localhost:9090/query 查：

```
rate(course_enroll_total[1m])
```

切到 **Graph** 分頁。`rate(...[1m])` 的意思是「過去 1 分鐘內，平均每秒加了多少」，也就是**每秒加選數**。你會看到每門課一條線，在九點開放那一刻一起往上衝，熱門課 GE101 衝得最高。

想看全部加起來，查：

```
sum(rate(course_enroll_total[1m]))
```

尖峰開始後會一路爬升到每秒 40～50 左右。

:::info
- 觀察一下 `result="full"`：名額只有 300 人的 MG220，在尖峰一段時間後會開始出現「額滿」的線。
- 這就是講義說的 Golden Signals 裡的 **Traffic**。
- 尖峰 4 分鐘就結束了，想再看一次：`docker compose restart loadgen`，1 分鐘後會再衝一次。
:::

:::spoiler 疑難排解
- 圖是平的：可能還在「平常」階段，看 `docker compose logs loadgen` 有沒有出現 `[九點開放]`。
- Graph 上看不到尖峰：把圖上方的時間範圍調成 `15m`。
:::

---

### 第 7 步：服務掛了，告警要響

我們不可能 24 小時盯著圖。告警（alert）就是「條件成立就通知人」。這一步的情境是：**搶課高峰把選課服務打掛了**。

#### 7-1 寫告警規則

打開 `prometheus/alerts.yml`，照 TODO 新增一條規則：選課服務讀不到（`up` 是 0）超過 30 秒就觸發。格式提示：

```yaml
groups:
  - name: course-app
    rules:
      - alert: <規則名稱>
        expr: <PromQL 條件>
        for: <持續多久>
```

**一定要把原本那行 `rules: []` 整行刪掉（換成 `rules:`），再把你的規則接在它底下（縮排 6 格）。** 不能留著 `rules: []` 再往下加，那樣是錯的（`[]` 代表「空清單」）。

```bash
curl -X POST http://localhost:9090/-/reload
```

:::spoiler 疑難排解
如果 reload 印出下面這樣的訊息：

```
failed to reload config: one or more errors occurred while applying the new configuration (--config.file="/etc/prometheus/prometheus.yml")
```

這種錯誤**沒有行號，也沒說是哪個檔案**，代表是 `alerts.yml` 有問題（最常見的原因是 `rules: []` 沒刪掉）。打下面這行看真正的錯誤：

```bash
docker compose logs prometheus | tail
```

最後幾行會有 `/etc/prometheus/alerts.yml: yaml: line N: ...` 的字樣（訊息內容和行號可能不同，例如 `line 3: did not find expected '-' indicator`，重點是檔名是 `alerts.yml`）。行號只是大概位置，請檢查整條規則每個欄位的縮排（`alert`、`expr`、`for` 要對齊），以及 `rules:` 那一行。
:::

打開 http://localhost:9090/alerts ，會看到你的規則，狀態是 **INACTIVE**（綠色，代表條件不成立、一切正常）。（reload 後第一次評估前，最多 5 秒內，狀態可能暫時空白或顯示 unknown，等幾秒再重新整理就會變 INACTIVE。）

:::spoiler 解答（prometheus/alerts.yml）
```yaml
groups:
  - name: course-app
    rules:
      - alert: CourseAppDown
        expr: up{job="course-app"} == 0
        for: 30s
        labels:
          severity: critical
        annotations:
          summary: "選課服務已經掛掉超過 30 秒"
```
`labels` 和 `annotations` 是選填，沒寫也會動。
:::

#### 7-2 把服務打掛

```bash
docker compose stop app
```

一直重新整理 http://localhost:9090/alerts ：

1. 約 2～10 秒後，規則變成 **PENDING**（黃色）：條件成立了，但還沒滿 30 秒，先觀察。
2. 約 30～35 秒後，變成 **FIRING**（紅色）：確定出事，告警發出。

實際工作中，FIRING 會接到 Email、Slack、手機通知，值班工程師就是這樣在半夜被叫醒的。

把服務救回來：

```bash
docker compose start app
```

幾秒後告警消失，回到 INACTIVE。

:::info
想一想：為什麼要設 `for: 30s`，而不是一讀不到就馬上告警？（提示：網路偶爾掉一次封包，值得把人叫醒嗎？）
:::

---

### 第 8 步：看一眼正式環境長什麼樣：Grafana

Prometheus 的網頁適合查東西，但不適合一直掛在螢幕上看。正式環境會用 **Grafana** 把常看的圖排成一張儀表板。這一步的儀表板已經做好了，加一行就能看。

編輯 `compose.yaml`，找到 `  # - grafana/compose.yaml ...`，刪掉開頭的 `# `。生效的清單：

```yaml
include:
  - app/compose.yaml
  - loadgen/compose.yaml
  - prometheus/compose.yaml
  - grafana/compose.yaml
  - node-exporter/compose.yaml
```

```bash
docker compose up -d
docker compose restart loadgen
```

（第二行讓搶課高峰再來一次，等一下圖上才有東西看。）

打開 http://localhost:3000/ ，不用登入，直接就是「選課系統」儀表板，有 5 張圖：

- 每秒加選數（依課程）
- 成功與額滿比例
- 服務在線
- 主機 CPU 使用率
- 主機記憶體使用率

前三張來自你在第 2 步親手加的 Counter 和 `up`，後兩張來自第 5 步的 node-exporter。整個 Lab 做的事，最後就變成這一張圖。

:::spoiler 疑難排解
- 打開是空白或一直轉：Grafana 第一次啟動要 10～25 秒，等一下再重新整理。
- 圖上「No data」：時間範圍調成 `Last 15 minutes`；或是 Prometheus 的 Targets 頁有 target 是 DOWN。
:::

#### 但是……

回到前言的故事。值班工程師收到的警告是「**加選頁面回應變慢**」，有些同學要等 3 秒。

現在看看你的儀表板：加選次數有了、成功還是額滿有了、服務有沒有在線有了、CPU 和記憶體也有了。

**可是，沒有任何一張圖告訴你「每次加選花了多久」。**

你在第 2 步寫的 Counter 只會「數次數」，不會「計時間」。就算真的有人在等 3 秒，這張儀表板也看起來一切正常；服務沒掛，第 7 步的告警也不會響。

就算我們再加一張「回應時間」的圖，頂多也只能看到「有些請求很慢」。**是誰慢？慢在程式的哪一步？** 這些都是我們事前沒想到要量的問題。

接下來，講師會在另一台機器上，用另一種方式把這 3 秒找出來。
