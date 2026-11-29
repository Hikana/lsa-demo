# 學生會卡在哪（助教會議用）

整理自彩排第 1～3 輪（`docs/rehearsal/round-1.md`、`round-2.md`、`round-3.md`）。嚴重度：高／中／低。「現狀」指 `solution` 分支上的講義是否已處理。所有網頁畫面都沒有人類實機驗證（見最後一節）。

## 卡點總表

| 編號 | 步驟 | 症狀／錯誤訊息 | 嚴重度 | 哪一輪發現 | 現狀 | 上課時助教該怎麼救 |
|---|---|---|---|---|---|---|
| C-3 | 7-1 | reload 印出 `failed to reload config: one or more errors occurred while applying the new configuration`，沒有行號也沒檔名 | 中高 | 輪 1、輪 2 | 已修：7-1 說明這是 `alerts.yml` 的錯，教 `docker compose logs prometheus \| tail`；`alerts.yml` 的 TODO 註解強調要刪 `rules: []` 的 `[]`；補「行號只是大概位置」 | 叫學生打 `docker compose logs --tail 10 prometheus`，看倒數幾行的 `alerts.yml: yaml: line N`；檢查 `rules: []` 的 `[]` 有沒有刪、`alert`／`expr`／`for` 是否對齊 |
| C-2 | 3-2 | 整段貼上範例後 reload 報 `field scrape_configs already set in type config.plain` | 中 | 輪 1 | 已修：範例拿掉 `scrape_configs:`，並加警告框「檔案裡已經有 `scrape_configs:`」；輪 3 確認讀起來清楚 | 看 `prometheus/prometheus.yml`，刪掉學生多貼的第二個 `scrape_configs:`，只留 `- job_name` 以下，縮排 2 格 |
| R2-1 | 5-2 | 講義原本說兩個 node-exporter 版本「同時 include 會衝突」，實測 Compose v5.8.1 不報錯而是合併，忘記註解 naive 版時毫無提示 | 中 | 輪 2 | 已修：改寫成「不會報錯，但會合併成奇怪的設定」，compose.yaml 註解同步 | 症狀是 node 行為怪異、`ports` 與 `network_mode: host` 並存；檢查根 `compose.yaml` 只 include 一個 node-exporter 版本 |
| R2-2 | 3-2 | Targets 顯示 DOWN，`connection refused`（target 的 port 或主機寫錯，例如 `app:8080`） | 中 | 輪 2 | 已修：3-2 疑難排解新增「DOWN + connection refused」，指向 `app/compose.yaml` 的 port | 對照 `app/compose.yaml`（`8000:8000`）與 `prometheus.yml` 的 target，改成 `app:8000` 後 reload |
| R2-3 | 5-1 | `docker compose up -d` 印出 `failed to parse .../node-exporter/compose.yaml: yaml: line 21: mapping values are not allowed in this context`（縮排錯） | 中 | 輪 2 | 已修：5-1 補「`network_mode`、`pid`、`command`、`volumes` 前面都是 4 個空白」及對應疑難排解 | 看錯誤訊息的檔名和行號，欄位要與 `image:` 對齊（4 格） |
| N-3 | 1 | 課前已 clone 的學生又貼 `git clone`，得 `fatal: destination path 'lsa-monitoring-lab' already exists and is not an empty directory.` | 中 | 輪 3 | 已修：「已 clone 就跳過」改成程式碼區塊**上方**的資訊框，並寫明 `already exists` 代表已 clone，直接 `cd` | 告訴學生這不是壞掉，`cd ~/lsa-monitoring-lab` 繼續 |
| D-2/D-3 | 5-4 | 講義原本寫「5 分鐘內會看到舊資料」「網卡張數與 `ip -br link` 一樣」，實測舊資料立刻消失、張數差 1（7 對 6） | 低中 | 輪 1、輪 2、輪 3 | 已修：改為大致描述，比對 lo、eth0、docker0 的 MAC（輪 3 實測 MAC 一致、舊 series 無殘留） | 提醒學生不用逐張數，比 MAC 即可；舊的 `node-exporter:9100` 資料若出現可忽略 |
| N-1 | 課前準備 / 0-1 / 0-2 | `apt` 結尾印 `Restarting the system to load the new kernel will not be handled automatically, so you should consider rebooting.`，在家的學生想重開機 | 低中 | 輪 1、輪 2、輪 3 | 已修：輪 3 把「可忽略，不用重開機」加到課前準備與 0-2（原本只在 0-1） | 告訴學生忽略它；若真的重開了也無妨，只要之後重新登入 |
| N-4 | 4-2 | 時間：打 4 條 PromQL、填 4 列表，估 12～18 分，可能超過 15 分 | 低中 | 輪 3 | 已修（文字）：TA 區塊註明並建議兩人一組分工填表；未修的部分是本身的工作量（維持 15 分配額） | 兩人一組分工；落後就先做 CPU／記憶體兩列，根目錄與網卡由助教示範 |
| R2-4 | 2-3 | `up -d --build` 輸出全是 Started，但程式其實起不來（`docker compose ps -a` 為 `Exited (3)`，`curl` 連不上） | 低 | 輪 2 | 已修：2-3 加「看到 `Exited` 就是程式有錯，看疑難排解」（輪 3 確認存在） | `docker compose logs app`，常見是 `IndentationError`（TODO 3 要縮排 4 格） |
| R2-5 | 1 | 在 `~` 打 `docker compose up -d`：`no configuration file provided: not found` | 低 | 輪 2 | 已修：第 1 步加對應說明 | `cd ~/lsa-monitoring-lab` |
| R2-6 | 7-1 | 錯誤行號誤導：指到 `rules:`，實際錯在 `expr:` 縮排 | 低 | 輪 2 | 已修：疑難排解補「行號只是大概位置」 | 檢查整條規則每個欄位縮排 |
| R2-7 | 4-1 | 新 `node` job 貼到檔尾，縮排 0，`did not find expected key` | 低 | 輪 2 | 已修：4-1 補「縮排和 course-app 完全一樣」 | 看錯誤行號，`- job_name` 前要有 2 個空白，接在 `course-app` 下面 |
| R2-8 | 0-3 | 疑難排解寫 `Docker daemon socket`，實際是 `connect to the docker API at unix:///var/run/docker.sock` | 低 | 輪 2 | 已修：改為實際字串並註明重點是 `permission denied` | 登出再登入，或 `newgrp docker`；`newgrp` 只對當前終端機有效，開新分頁又會失效 |
| N-2 | 0-1 | 「記下 CPU 數和記憶體」用不到：btop 是 GiB，第 4 步是 bytes | 低 | 輪 3 | 已修：0-1 改成看完 btop 後跑 `nproc`、`free -b` 記精確數字，保留 btop「當下用眼睛看」的用途 | 提醒學生填 `nproc` 和 `free -b` 的數字 |
| N-5 | 7-1 | reload 後規則短暫為 `unknown`／無徽章（最多 5 秒），學生以為沒綠色 INACTIVE 是錯的 | 低 | 輪 3 | 已修（文字，由 API 推測，UI 未驗證）：7-1 註明暫時空白／unknown | 等 5 秒重新整理 |
| N-6 | 課前準備 | 課前 clone 之後 repo 若被助教修正，學生沒更新 | 低 | 輪 3 | 已修：課前準備加「上課前一天 `git pull`」；仍須助教公告提醒 | 上課時 `git pull`（若學生改過檔案可能衝突，必要時 `git stash`） |
| D-4 | 7-2 | PENDING 實測 2～4 秒，講義原寫 3～10 秒 | 低 | 輪 1、輪 3 | 已修：改為 2～10 秒 | 無需處理 |
| D-8 | 8 | Grafana 就緒實測約 20～21 秒，講義寫 10～20 秒 | 低 | 輪 1、輪 3 | 已修：改為 10～25 秒 | 請學生等一下再重新整理 |
| R2-9 | 6 | 先 `logs -f loadgen` 再 `up -d`，什麼都沒印就結束 | 低 | 輪 2 | 未修：影響很小，不值得增加講義長度 | 告訴學生還沒 `up -d`（彩排者已建議可加一句，未採用） |
| D-6 | 1 | 輸出沒有 `✔`（非 TTY 才如此） | 低 | 輪 1、輪 3 | 已修：講義寫「`✔` 不一定出現」 | 無需處理 |
| R3-1 | 課前 / 6 | 課前 `docker compose build` 只建 app，不含 loadgen；第 6 步才第一次 build loadgen（只花幾秒，Python 基底已在） | 低 | 輪 3 | 未修：沒有實際影響；若學生用舊版 repo 沒下載 Python 基底，上課才會下載 | 若第 6 步 `up -d` 很慢，是在 build loadgen，等一下 |
| R1-A | 7 後 | `app` 重啟後 Counter 歸零，曲線出現斷點，學生會問「為什麼數字變小」 | 低 | 輪 1 | 未修：屬講師口頭說明 | 說明 Counter 重啟歸零，`rate()` 會自動處理 |
| T-1 | 全程 | 沒做課前準備時，第 1、3、4、8 步在教室網路下下載會超時（Grafana 映像近 2 GB） | 高（時間） | 輪 1、輪 3 | 部分修：TA 區塊寫明估計與「強烈建議課前準備」；無法由講義解決 | 上課前一週公告；現場可用助教機器或本地快取（若有）；時間不夠依序砍第 8、5、7 步 |

## 上課前助教 checklist

- [ ] 講義第 1 步的 `<助教帳號>` 已換成正式 GitHub 帳號（講義裡有兩處提醒框）。
- [ ] GitHub repo 的預設分支是 `main`（否則學生 clone 下來是空的工作目錄）。
- [ ] 上課前一週已公告課前準備（安裝 Docker、clone、build、pull 三個映像），並提醒上課前一天 `git pull`。
- [ ] 知道 ufw 的狀況：若學生筆電 `sudo ufw status` 是 active，第 5 步改成 `host.docker.internal:9100` 後會是 DOWN，要照講義疑難排解放行。彩排環境 ufw 都是 `inactive`，沒驗證過。
- [ ] 確認學生裝的是 Docker Engine（官方 apt 套件庫），不是 Docker Desktop、snap 版或 rootless：看 0-3 三項檢查。
- [ ] 確認 `main` 分支沒有 TODO 解答，解答只在 `solution` 分支。

## 彩排沒驗證到的

- **所有瀏覽器畫面**：btop 畫面、Prometheus 的 Targets／Query（Table、Graph）／Alerts 頁（含 PENDING 黃、FIRING 紅、INACTIVE 綠的顏色）、Grafana 儀表板 5 張圖。三輪都以 VM 內 HTTP API 取代。助教務必實機走一遍。
- **Prometheus v3 UI 的措辭**：講義寫的按鈕、分頁名稱（Table／Graph、Alerts 狀態字樣）未與真實畫面對照。
- **真實教室網路與 40 人同時下載**：彩排在 PVE 內網，下載很快；教室情境只能推測。
- **Ubuntu Desktop 與 server 映像的差異**：彩排用的是 Ubuntu 24.04.5 server 風格的 VM，學生的 Desktop 版可能有不同的預設套件、防火牆、snap 預裝的 Docker。
- **開著 ufw 的筆電**：彩排 VM 的 ufw 都是 inactive，第 5 步 ufw 疑難排解沒被觸發過。
- 另外：學生用 nano／vim 實際編輯、`newgrp docker` 在真人終端機的行為，也只是模擬。
