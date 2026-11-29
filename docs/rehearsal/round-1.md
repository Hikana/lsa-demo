# 彩排第 1 輪報告（Task 9）

- 日期：2026-11-29　VM：118 `lsa-rehearsal-1`（2 核 / 4 GB / 40 GB，Ubuntu 24.04.5，範本 190 全新 clone）
- 方式：只讀 `docs/handout-lab.md`，逐句照做；瀏覽器步驟用 VM 內 HTTP API 代替（標「UI 未驗證」）。
- 唯一偏離：repo 沒有 GitHub remote，改用 bundle：`git clone ~/lab-main.bundle lsa-monitoring-lab`（見卡點 C-1，這是 bundle 才有的現象，真學生不會遇到）。
- 時間欄是「機器實際耗時」（指令跑完的牆鐘時間），不含學生閱讀、打字、思考，真人時間要乘上相當倍數，所以不能直接和講義的分鐘數比。
- 沒開任何 spoiler；所有 TODO 都是照提示自己寫的，沒有走到「靠解答」。

## 逐步結果

| 步驟 | 狀態 | 機器時間 | 講義 |
|---|---|---|---|
| 課前準備 pull | 順利（見差異 D-5） | 約 10 秒（映像已在） | 選做 |
| 0-1 btop | 順利；UI 未驗證 | 10 秒 | 10 分（含 0-2、0-3） |
| 0-2 裝 Docker | 順利 | 35 秒 | |
| 0-3 檢查 Docker | 順利（見差異 D-1） | 5 秒 | |
| 1 clone、啟動 | 順利（bundle 假象 C-1）；UI 未驗證 | 26 秒 build + 啟動 | 5 分 |
| 2 Counter、/metrics | 順利 | 7 秒 rebuild | 15 分 |
| 3 Prometheus、PromQL | 卡住一次（C-2）；UI 未驗證 | 16 秒起 + reload | 15 分 |
| 4 天真版、對照表 | 順利；UI 未驗證 | 14 秒 | 15 分 |
| 5 修正版、第二個坑 | 順利；UI 未驗證 | 20 秒 + 約 15 秒 | 10 分 |
| 6 loadgen | 順利；UI 未驗證 | 約 100 秒（含等進入九點） | 10 分 |
| 7 告警 | 卡住一次（C-3）；UI 未驗證 | 約 45 秒（Pending/Firing） | 10 分 |
| 8 Grafana | 順利；UI 未驗證 | 83 秒（拉 Grafana 映像）+ 約 45 秒等資料 | 5 分 |

### 步驟 0-1 btop
- 狀態：順利，UI 未驗證。`sudo apt install -y btop` 沒先 `apt update` 也能裝（btop 1.3.0）；`timeout 3 btop` 在 pty 內有輸出 alternate screen 控制碼，能啟動。
- 學生要在畫面上看到：CPU 區塊 2 條核心、mem Total 約 3.8 GiB、disks、net、proc。
- 旁註：apt 結尾印出 `Restarting the system to load the new kernel will not be handled automatically, so you should consider rebooting.` 這是 needrestart 的訊息，學生可能被嚇到或真的去重開機。建議在 0-1 加一句「看到 kernel/重開機訊息可以忽略」。

### 步驟 0-2 / 0-3 Docker
- 狀態：順利。`docker compose version` 是 v5.8.1，`docker info` 沒有 rootless，`snap list docker` 印出 `error: no matching snaps installed`，`docker context show` 是 `default`。
- 模擬限制：我用「重新 ssh 登入」代替登出再登入；`newgrp docker` 也可行（開子 shell）。學生在同一終端機打 `newgrp docker` 之後，後面所有指令都在那個子 shell，開新終端機分頁又會失效，這個地方在真人環境容易被問（本輪沒法真實驗證）。
- 差異 D-1：`docker info` 的安全選項實際是 `name=apparmor,profile=default name=seccomp,profile=builtin name=cgroupns`，講義寫的是 `name=apparmor name=seccomp,profile=builtin name=cgroupns`。判斷條件（沒有 `rootless`）不受影響，只是文字不同。

### 步驟 1
- 狀態：順利。
- C-1（bundle 假象，不是講義問題）：`git clone ~/lab-main.bundle` 印 `warning: remote HEAD refers to nonexistent ref, unable to checkout`，因為 bundle 的 HEAD 指向不存在的分支。我以操作員身分補了 `git checkout main`。真正 clone GitHub 不會有這個現象，但發布前要確認 GitHub 上預設分支是 `main`。
- 實際輸出是 `Container lsa-monitoring-lab-app-1  Started`，沒有講義的 `✔`（非 TTY 才會如此，TTY 下大概有），不影響。
- UI 未驗證：學生要看到 http://localhost:8000 的「選課系統」表格 5 門課，加選後出現 `{"result":"success"}`。curl 證實 POST 回傳正確、首頁 HTML 有 5 列。

### 步驟 2
- 狀態：順利。TODO 1、4 照「另起新行」抄；TODO 2 依 Counter 說明框寫出 `Counter("course_enroll_total", "enroll count", ["course", "result"])`；TODO 3 依提示寫出 `ENROLL_COUNTER.labels(course=course_id, result=result).inc()`，縮排 4 格。`--build` 後 `/metrics` 有 `course_enroll_total{course="IM201",result="success"} 1.0`，與講義預期一致。
- 風險（未實際發生，推測）：TODO 3 的註解本身已縮排 4 格，學生接著寫會自然對齊，這部分設計得好。TODO 1 的「提示：」整行是註解，學生若只刪 `# ` 會留下「提示：」，講義已警告。

### 步驟 3
- C-2（卡住，中度）：3-2 的格式範例含 `scrape_configs:` 這一行，但 `prometheus.yml` 裡已經有 `scrape_configs:`。我照範例整段貼到檔案最後，reload 印出
  ```
  failed to reload config: couldn't load configuration ... yaml: unmarshal errors:
    line 21: field scrape_configs already set in type config.plain
  ```
  我的理解：「scrape_configs 已經設定過」？我不知道哪裡設定過，因為只看到註解。最後的處理方式是看檔案中間有一行 `scrape_configs:`，把自己貼的重複那行刪掉，只保留 `- job_name` 以下。這個要靠學生發現「檔案裡其實已經有 scrape_configs:」，IM 學生很可能卡超過 3 分鐘。
  建議：講義的格式範例拿掉 `scrape_configs:`，改成「接在 `scrape_configs:` 底下，縮排 2 格」，並明說「檔案裡已經有 `scrape_configs:` 這行，不要再貼一次」；或在 `prometheus.yml` 的 TODO 1 註解旁直接留一行 `# 在這一行底下接 - job_name`。
- 其他：`/-/reload` 成功時沒輸出，與講義一致；Targets 3-5 秒內 `course-app` UP；`course_enroll_total`、`up` 查得到。UI 未驗證：Targets 頁要看到綠色 UP；`/query` 的 Table / Graph 分頁。
- 備註：3-1 刪 `# ` 要保留前兩個空白，講義有警告，這輪用 sed 代替，沒有驗證學生會不會把空白也刪掉（若刪掉會變成 `include:` 清單縮排不一致，建議下輪由人工驗證）。

### 步驟 4
- 狀態：順利。兩個 target 都 UP。對照表實測（2 核 / 3.8 GB VM）：

  | 項目 | 筆電 | Prometheus | 一樣嗎 |
  |---|---|---|---|
  | CPU 數 | 2 | 2 | 一樣 |
  | 記憶體 | 4106084352 | 4106084352 | 一樣 |
  | 根目錄 | 40483942400 | Empty query result | 不一樣 |
  | 網卡 | 7 條（lo、eth0、docker0、br-、3 個 veth），eth0 MAC bc:24:11:02:8b:cb | 2 條（lo、eth0），eth0 MAC da:d4:6c:20:63:36 | 不一樣 |

  去掉 `{mountpoint="/"}` 後只剩 `/etc/hostname`、`/etc/hosts`、`/etc/resolv.conf`，與講義預期一致。
- UI 未驗證：學生要看到 Targets 兩個 UP、`count(...)` 等四條查詢的 Table 結果。
- 觀察：`ip -br link` 的 veth 名稱帶 `@if2` 後綴，學生直接比對 `device` 標籤時要意識到。屬於小事。

### 步驟 5
- 狀態：順利（沒開 spoiler）。`node-exporter/compose.yaml` 的四個 TODO 逐行明講（`network_mode: host`、`pid: host`、`/:/host:ro,rslave`、`--path.rootfs=/host`），學生照寫即可；`docker compose up -d` 後約 10 秒 `node` 變 DOWN，錯誤字串與講義完全相同：`Get "http://node-exporter:9100/metrics": dial tcp: lookup node-exporter on 127.0.0.11:53: server misbehaving`。
- 第二個坑：看 `prometheus/compose.yaml` 的 `extra_hosts` 得到 `host.docker.internal`，改 target 為 `host.docker.internal:9100` 後 reload，約 5 秒 UP。ufw 在這台是 `inactive`，所以疑難排解未觸發。
- 5-4：根目錄 `40483942400`（與 `df` 一致）；網卡 6 條，MAC 與主機一致（`ip -br link` 7 條中少一條，原因見 D-3）。
- 差異 D-3：5-4 講義說「網卡的張數和 MAC 也和 `ip -br link` 一樣」。實測 `ip -br link` 7 張，Prometheus 6 條。對不上，是因為某個 veth 在這兩次查詢之間才建立或被 node-exporter 過濾。學生逐張比對時會發現數量差 1，建議改為「大致一致，lo、eth0、docker0 與 MAC 相同」。（若是 node-exporter 預設過濾的設備，需另查。）
- 差異 D-2：5-4 info 框說「剛換版本 5 分鐘內還會顯示舊的天真版資料，看起來會多出幾條」。實測沒有舊資料：換 target 後舊 series 立刻被 staleness 標記掉，查 `node_network_info` 只有 `host.docker.internal:9100`。學生不會看到講義描述的現象，可能反而疑惑；建議改成「如果看到 `node-exporter:9100` 的舊資料，是舊資料，忽略」。
- UI 未驗證：Targets 頁紅色 DOWN 與錯誤文字、`/query` 結果。
- 操作員備註：我用 `sed s/node-exporter:9100/host.docker.internal:9100/` 改 target，連帶改到 `prometheus.yml` 裡 TODO 2 的註解；學生手改不會有此副作用，不算講義問題。

### 步驟 6
- 狀態：順利。loadgen 啟動後 log 依序為 `[平常] ... 20 筆`、`[九點開放] ...`，與講義格式相同，約 60 秒進入九點，之後每 10 秒約 480–500 筆。
- 查詢：`sum(rate(course_enroll_total[1m]))` 在進入九點約 20 秒後 50.0；講義說「爬升到 40～50 左右」，實測很快達到 50，OK。`GE101` 最高（約 29/s），`MG220` 出現 `result="full"`，與講義描述一致。
- UI 未驗證：Graph 分頁曲線往上衝、時間範圍 15m；學生要看到 5 條線（每門課一條）加 MG220 的 full 線。
- 備註：這一步 prometheus 5 秒抓取、`rate[1m]` 需要累積樣本，剛進入九點的前 20-30 秒曲線還在爬，圖不是瞬間垂直，不影響。

### 步驟 7
- C-3（卡住，中高度）：7-1 的 `rules: []` 那行。我把規則貼到檔案最後但沒刪 `rules: []`，reload 印出 `failed to reload config: one or more errors occurred while applying the new configuration (--config.file="/etc/prometheus/prometheus.yml")`。錯誤訊息**沒有行號、沒有提到 alerts.yml**，與步驟 3 的 YAML 錯誤（有行號）完全不同。講義 7-1 沒有說規則錯誤時要去哪裡看。我只能從 `docker compose logs prometheus` 找到 `/etc/prometheus/alerts.yml: yaml: line 1: did not find expected key` 這種仍很難懂的訊息。
  建議：在 7-1 加疑難排解：「`reload` 印出 `one or more errors occurred` 代表 `alerts.yml` 有問題，打 `docker compose logs --tail 5 prometheus` 看最後一行」，並更明確說「把 `rules: []` 的 `[]` 刪掉，規則接在 `rules:` 底下，縮排 6 格」。
- 正確寫法之後：`/alerts` API 顯示 `CourseAppDown inactive`；`docker compose stop app` 後約 3 秒就是 pending（講義說 5～10 秒，差異 D-4），約 34 秒 firing（講義 30～35 秒，吻合）；`start app` 12 秒後告警清空。
- 備註：停掉 app 期間 loadgen 回報失敗 501，重啟後恢復，講義沒提，但這是個好現象（loadgen 的 log 顯示失敗數上升）。
- UI 未驗證：`/alerts` 頁黃色 PENDING、紅色 FIRING 的顯示，以及「INACTIVE 綠色」。
- 另：`app` 重啟後記憶體內計數歸零（`course_enroll_total` 重置、名額重置），第 8 步以前的曲線會有個斷點，學生看圖時可能問「為什麼數字變小」，建議講師口頭提一下 Counter 重啟歸零，`rate()` 會自動處理。

### 步驟 8
- 狀態：順利。`grafana/compose.yaml` 加上後 `/api/health` 約 20 秒回 ok，datasource 預設 Prometheus、`course` 儀表板自動載入，5 張圖的 expr 都能在 Prometheus 查到資料（每秒加選 5 條、成功/額滿 2 條、服務在線 1、CPU、記憶體各 1）。儀表板預設時間範圍 `now-15m`、5 秒自動更新。
- UI 未驗證：免登入開 http://localhost:3000/ 就是「選課系統」儀表板，5 張圖。
- 備註：Grafana 映像是這輪最慢的下載（83 秒含拉映像）。課前準備的 `docker pull` 若學生沒做，現場全班同時拉會慢，講義已經有警告，沒新問題。

## 卡點清單（嚴重度排序，最傷的在最前面）

1. **C-3（中高）步驟 7-1：`rules: []` 沒刪就 reload，錯誤訊息毫無線索。** `failed to reload config: one or more errors occurred...` 沒行號、沒說檔名；講義只教過「看行號修正」，那是步驟 3 的錯誤格式。學生會卡在這裡且不知道往哪看。改法：7-1 加一段「reload 失敗要看 `docker compose logs --tail 5 prometheus`」，並把「刪掉 `[]`」做成醒目的粗體步驟；`alerts.yml` 的 TODO 註解旁放 `rules:` 範例骨架。
2. **C-2（中）步驟 3-2：範例含 `scrape_configs:`，檔案裡已經有，貼了就重複。** 錯誤訊息 `field scrape_configs already set in type config.plain` 對 IM 學生是天書。改法：範例拿掉 `scrape_configs:` 那行，明說「接在已有的 `scrape_configs:` 底下」；或在 yml 的 TODO 1 註解下面放一個縮排位置標記。步驟 4-1 的 `node` job 同樣有這個風險，但講義說「接在它下面」，較不易出錯。
3. **D-2/D-3（低中）步驟 5-4 的兩句描述與實測不符**：舊資料沒有殘留；網卡張數 7 對 6。學生若逐條比對會懷疑自己做錯。改法：把這兩段改成大致描述，並要求「比 lo、eth0、docker0 的 MAC」。
4. **C-1（發布前檢查，非學生問題）**：GitHub repo 的預設分支必須是 `main`，且 `<助教帳號>` 要替換。bundle 的 HEAD 錯誤是我的測試方式造成。
5. **小項**：apt 的「重開機」提示會嚇到人（步驟 0-1）；`newgrp docker` 只對當前終端機有效，開新分頁的學生會再遇到 `permission denied`（0-3 疑難排解有提到登出再登入，這項沒新問題但建議加粗）。

## 講義描述與實際輸出不同之處

- D-1（0-3）`docker info` 的安全選項實測為 `name=apparmor,profile=default name=seccomp,profile=builtin name=cgroupns`，與講義範例的 `name=apparmor name=seccomp,profile=builtin name=cgroupns` 不同。
- D-2（5-4 info 框）換版後沒有「多出幾條」舊資料；舊 series 立即消失。
- D-3（5-4）網卡「張數與 `ip -br link` 一樣」：實測主機 7 張、Prometheus 6 條。
- D-4（7-2）規則變 PENDING 實測約 3 秒，講義寫 5～10 秒（FIRING 約 34 秒吻合）。
- D-5（課前準備）每個 `docker pull` 最後一行是映像名稱，`Status: ...` 在倒數第二行；講義說「最後出現 Status: ...」略有出入。
- D-6（步驟 1）`✔ Container ... Started` 的 `✔` 在非 TTY 輸出不存在（只在 TTY 下有，不算錯）。
- D-7（步驟 3-2 與 7-1 reload 錯誤）講義只描述 `failed to reload config`；規則檔錯誤的實際訊息為 `one or more errors occurred while applying the new configuration`，沒有行號。

## 未驗證項目（本輪無瀏覽器）

所有 UI 畫面（btop 畫面、各頁面、Prometheus Targets/Alerts 頁顏色、Graph 曲線、Grafana 儀表板）都沒有親眼看到，只由 API 資料佐證。下輪建議有一次真人實機走完，特別是：Graph 曲線在九點那刻的形狀、Alerts 頁顏色、Grafana 5 張圖有資料。
