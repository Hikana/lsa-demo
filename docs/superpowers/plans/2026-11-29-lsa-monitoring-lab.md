# LSA Monitoring Lab 組合包：實作計畫

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal：** 做一個學生用的 Docker 組合包（選課服務和 Prometheus 生態，含 TODO 填空），以及一個填好答案的 `solution` 分支、講師 trace 示範、講義 Lab 草稿，並在 pve-730-a 的乾淨 24.04 VM 上驗證和彩排。

**Architecture：** 主 `compose.yaml` 用 `include:` 一步一步疊上各模組資料夾。`main` 分支是學生的答題卷，`solution` 分支從 `main` 分出來，只多填好的 TODO。所有 Docker 端的驗證都在 pve-730-a 上複製出來的 VM 裡做，因為 hikana-agent 本機沒有 docker 權限。

**Tech Stack：** Python 3.12、Flask、gunicorn、prometheus_client、opentelemetry；Prometheus、node_exporter、Grafana、OTel Collector、Tempo；Docker Compose ≥ 2.20；Proxmox `qm`／cloud-init。

**Spec：** `docs/superpowers/specs/2026-11-29-lsa-monitoring-lab-design.md`

## Global Constraints

- 學生環境：Ubuntu 24.04，Docker Engine 用官方 docker-ce apt repo（rootful，不用 snap、rootless 或 Docker Desktop），Compose ≥ 2.20。
- 映像來源：Prometheus 和 node-exporter 用 `quay.io/prometheus/*`；Python 用 `public.ecr.aws/docker/library/python:3.12-slim`；Grafana 用 `docker.io/grafana/grafana`。所有 tag 都釘在實作當下的穩定版，不用 `latest`。
- `main` 分支不能含任何 TODO 的解答。解答只能出現在 `solution` 分支和講義草稿的 spoiler 裡。
- 學生可見的文字（TODO 註解、講義）一律用繁體中文。
- Grafana 儀表板不放任何延遲相關的 panel。
- 選課服務對外開 8000 port，Prometheus 開 9090，node-exporter 開 9100，Grafana 開 3000。
- metric 名稱固定為 `course_enroll_total`，label 只有 `course` 和 `result`（`success` 或 `full`）。
- pve-730-a 上的新 VM 用 1xx 的 VMID（目前下一個可用的是 117），不可碰 700～722 和 3000 以上。儲存用 `local-lvm`，網路接 `vmbr0`。

## Review Focus

1. **學生改壞 `app.py`**（縮排錯、少 import）：`docker compose up --build` 要清楚報出 Python 錯誤，不能默默不動。由 Task 1 的 smoke 腳本驗證容器有沒有起來。
2. **同一個 Counter 用不同 label 組合**（例如 `result="unknown_course"`）：不存在的課程要回 404，而且不計入 Counter，才不會讓 label 爆量。由 Task 1 的測試釘住。
3. **loadgen 尖峰期間，慢請求把 worker 佔滿**：要確認不慢的請求也不會被拖到超過 1 秒，否則「只有部分同學慢」的故事就破了。由 Task 4 的測試加 Task 7 的實測驗證。
4. **學生忘了把 node-exporter 的 target 改成 `host.docker.internal`**：Targets 頁要顯示 DOWN，錯誤訊息要看得懂。在 Task 7 實測並截取錯誤字串寫進講義。
5. **重新 `docker compose up` 後，Prometheus 的資料不見**：學生會以為自己做錯了。Prometheus 要掛 named volume，由 Task 2 驗證。

---

### Task 1：選課服務（`app/`）

**Files：**
- Create：`app/app.py`、`app/enroll_rules.py`、`app/requirements.txt`、`app/Dockerfile`、`app/compose.yaml`、`compose.yaml`、`tests/test_app.py`、`tests/test_enroll_rules.py`、`requirements-dev.txt`、`README.md`

**Interfaces：**
- Produces：
  - `enroll_rules.HOT_COURSE = "GE101"`
  - `enroll_rules.is_slow_case(student_id: str, course_id: str) -> bool`：當 `course_id == HOT_COURSE` 且 `student_id` 以 `s108` 或 `s109` 開頭時為真（延畢生）。
  - `enroll_rules.check_prerequisite(student_id, course_id, sleep=time.sleep) -> bool`：在 OTel span `check_prerequisite` 裡執行；`is_slow_case` 為真時呼叫 `sleep(random.uniform(2.5, 3.0))`。永遠回傳 True。
  - `app.COURSES: dict[str, dict]`：5 門課，`GE101` 名額 100000，其他課數千。
  - `POST /enroll`：form 欄位 `course_id`、`student_id`。回 200 加 `{"result": "success"|"full"}`；課程不存在回 404。
  - `GET /`：HTML 課程列表，每門課一個加選表單。
  - 服務名稱 `app`，port 8000；gunicorn 設 `--workers 2 --threads 32`。

- [ ] **Step 1：寫失敗的測試**（`tests/test_enroll_rules.py`、`tests/test_app.py`，用 Flask test client，`sleep` 注入假函式）
  - `test_slow_case_only_hot_course_and_s108_s109`：`is_slow_case("s108000001","GE101")` 為真；`("s113000001","GE101")` 為假；`("s108000001","IM201")` 為假。
  - `test_check_prerequisite_sleeps_only_in_slow_case`：慢情況下假 sleep 被呼叫一次，參數介於 2.5 和 3.0；其他情況不呼叫。
  - `test_enroll_success`：POST GE101 回 200，`result == "success"`。
  - `test_enroll_full`：把某門課的名額設為 0 後 POST，回 `result == "full"`。
  - `test_enroll_unknown_course_404`。
  - `test_index_lists_courses`：GET `/` 的內容包含每個 course_id。
- [ ] **Step 2：** 執行 `python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt && .venv/bin/pytest -q`，預期 FAIL（找不到模組）。
- [ ] **Step 3：實作 `app.py` 和 `enroll_rules.py`。** `app.py` 要在學生要改的位置留四個 TODO 區塊（import、定義 Counter、`.inc()`、掛上 `/metrics`），每個 TODO 附繁中提示；第 1、4 個的提示可以直接給整行。
- [ ] **Step 4：** 執行 `.venv/bin/pytest -q`，預期全部 PASS。
- [ ] **Step 5：** 寫 `Dockerfile`（base 用 Global Constraints 指定的 Python 映像，CMD 跑 gunicorn）、`app/compose.yaml`、主 `compose.yaml`（`include:` 只有 `app/compose.yaml`，下面用註解列出之後要加的行）、`README.md`（指向講義）。`docker compose config` 要留到 Task 7 在 VM 上驗證。
- [ ] **Step 6：Commit**（`main`）：`feat(app): course enrollment service with TODOs`。
- [ ] **Step 7：建 `solution` 分支並填好 TODO**，新增 `tests/test_metrics.py` 只放在這個分支：
  - `test_metrics_counts_success`：POST GE101 一次後，GET `/metrics` 的內容包含 `course_enroll_total{course="GE101",result="success"} 1.0`。
  - `test_unknown_course_not_counted`：POST 不存在的課程後，`/metrics` 裡不會出現該課程的 label。
  
  執行 pytest，預期 PASS。Commit：`solution(app): metrics counter`。

### Task 2：Prometheus 模組

**Files：** Create：`prometheus/compose.yaml`、`prometheus/prometheus.yml`、`prometheus/alerts.yml`

**Interfaces：**
- Consumes：服務 `app:8000`。
- Produces：服務名稱 `prometheus`、port 9090、named volume `prometheus-data`、`extra_hosts: ["host.docker.internal:host-gateway"]`、`rule_files: [/etc/prometheus/alerts.yml]`。

- [ ] **Step 1：在 `main` 寫三個檔案。**
  - `prometheus.yml`：`global.scrape_interval: 5s`；`scrape_configs:` 底下用繁中 TODO 註解提示 course-app 和 node 兩個 job。
  - `alerts.yml`：一個空的 group `course-app`，用 TODO 註解提示「服務掛掉 30 秒就觸發」。
  - `compose.yaml`：加 `--web.enable-lifecycle`，學生改完設定可以 reload。
- [ ] **Step 2：** 在 `solution` 分支填好：`job_name: course-app`、`targets: ["app:8000"]`；`job_name: node`、`targets: ["host.docker.internal:9100"]`（修正後的值）；alert `CourseAppDown`，`expr: up{job="course-app"} == 0`，`for: 30s`。
- [ ] **Step 3：** 兩個分支都用 promtool 驗證（`docker run --rm -v $PWD/prometheus:/p quay.io/prometheus/prometheus:<tag> ...`，entrypoint 改成 promtool，跑 `check config` 和 `check rules`），在 Task 7 的 VM 上執行。預期 `SUCCESS`。`main` 版也必須能通過，因為 TODO 只是註解。
- [ ] **Step 4：Commit** 兩個分支。

### Task 3：node-exporter 模組（坑）

**Files：** Create：`node-exporter/compose.naive.yaml`、`node-exporter/compose.yaml`

**Interfaces：** Produces：天真版的服務 `node-exporter` 接 bridge 網路、port 9100；修正版和天真版同名，不會同時 include。

- [ ] **Step 1：在 `main` 寫兩個檔案。**
  - `compose.naive.yaml`：完整、可用的天真版。
  - `compose.yaml`：只放 image 和 TODO 註解，提示四件事：`network_mode: host`、`pid: host`、`/:/host:ro,rslave`、`--path.rootfs=/host`，再加一句「改完後 Prometheus 還連得到它嗎？」。
- [ ] **Step 2：** 在 `solution` 分支填好修正版。
- [ ] **Step 3：Commit** 兩個分支。實測放在 Task 7。

### Task 4：loadgen

**Files：** Create：`loadgen/loadgen.py`、`loadgen/Dockerfile`、`loadgen/compose.yaml`、`tests/test_loadgen.py`

**Interfaces：**
- Consumes：`POST http://app:8000/enroll`。
- Produces：
  - `pick_request(rng: random.Random) -> tuple[str, str]`：回傳 `(course_id, student_id)`。約 60% 選 `GE101`；學號中約 30% 以 `s108` 或 `s109` 開頭，其餘以 `s110`～`s114` 開頭，後面接 6 位數字。
  - `rate_at(t: float, baseline: float, peak: float, peak_start: float, peak_duration: float) -> float`：回傳時間 t 應有的每秒請求數。
  - 環境變數：`TARGET`（預設 `http://app:8000`）、`BASELINE_RPS=2`、`PEAK_RPS=50`、`PEAK_START_S=60`、`PEAK_DURATION_S=240`。尖峰結束後回到 baseline，不會退出。

- [ ] **Step 1：寫失敗的測試**
  - `test_pick_request_distribution`：用固定 seed 抽 10000 次，GE101 佔 0.55～0.65，s108／s109 佔 0.25～0.35。
  - `test_rate_at_phases`：`rate_at(0,…) == 2`、`rate_at(100,…) == 50`、`rate_at(400,…) == 2`。
- [ ] **Step 2：** 執行 pytest，預期 FAIL。
- [ ] **Step 3：實作。** 用 `concurrent.futures.ThreadPoolExecutor(max_workers=128)` 依 `rate_at` 送出請求（慢請求不能擋住送出的節奏），每 10 秒印一行繁中進度，例如「[九點開放] 目前每秒 50 筆」。
- [ ] **Step 4：** 執行 pytest，預期 PASS。
- [ ] **Step 5：Commit**（`main`，再 merge 進 `solution`）。

### Task 5：Grafana 模組

**Files：** Create：`grafana/compose.yaml`、`grafana/provisioning/datasources/prometheus.yaml`、`grafana/provisioning/dashboards/dashboards.yaml`、`grafana/dashboards/course.json`

**Interfaces：**
- Consumes：`http://prometheus:9090`、`course_enroll_total`、`up`，以及 `node_*`。
- Produces：服務 `grafana`、port 3000；匿名 Viewer（`GF_AUTH_ANONYMOUS_ENABLED=true`）；datasource UID `prometheus`。

- [ ] **Step 1：** 寫 provisioning 和儀表板「選課系統」，panel 包括：
  - 每秒加選數（依課程）：`sum by (course)(rate(course_enroll_total[1m]))`
  - 成功與額滿比例
  - 服務在線：`up{job="course-app"}`
  - 主機 CPU：`1 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m]))`
  - 主機記憶體

  不放任何延遲 panel。
- [ ] **Step 2：Commit**（`main`，再 merge 進 `solution`）。驗證放在 Task 7。

### Task 6：講師 trace 示範（`demo/o11y/`）

**Files：** Create：`demo/o11y/compose.yaml`、`demo/o11y/Dockerfile.app`、`demo/o11y/otel-collector.yaml`、`demo/o11y/tempo.yaml`、`demo/o11y/grafana-tempo-datasource.yaml`、`demo/o11y/README.md`

**Interfaces：**
- Consumes：`app/` 的原始碼，以及 `enroll_rules.check_prerequisite` 的 span。
- Produces：
  - 覆寫 `app` 服務：build `Dockerfile.app`（在學生 image 上加 `opentelemetry-distro`、`opentelemetry-exporter-otlp`、Flask instrumentation），用 `opentelemetry-instrument gunicorn ...` 啟動，`OTEL_SERVICE_NAME=course-app`，`OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4317`。
  - 服務 `otel-collector`、`tempo`；Grafana 加 Tempo datasource。

- [ ] **Step 1：** 寫上述檔案。`demo/o11y/compose.yaml` 用 `include` 或 override 疊在主檔上；README 寫給講師看的操作步驟，包含 loadgen 怎麼縮短時間。
- [ ] **Step 2：** 在 Task 7 的 demo VM 上驗證：Grafana Explore 用 TraceQL `{ duration > 2s }` 查得到 `/enroll` trace，其中 `check_prerequisite` span 長度 ≥ 2.5s。
- [ ] **Step 3：Commit**（`main`）。

### Task 7：PVE 範本、端到端驗證和坑的實測

**Files：** Create：`scripts/pve/make-template.sh`、`scripts/pve/new-vm.sh`、`scripts/pve/destroy-vm.sh`、`scripts/smoke.sh`、`docs/pitfall-measurements.md`

**Interfaces：**
- Produces：
  - `make-template.sh`：在 pve-730-a 上把 `noble-server-cloudimg-amd64.img` 做成範本 VMID 190，名稱 `tpl-ubuntu2404-lab`，cloud-init 使用者 `student`，注入 `~/.ssh/id_ed25519_workvm.pub`，CPU type `x86-64-v3`。
  - `new-vm.sh <vmid> <name> [cores] [mem_mb]`：從範本 full clone，開機，等到 qemu-guest-agent 回報 IP 後印出來。
  - `destroy-vm.sh <vmid>`：拒絕刪除不在 117～189 範圍內的 VMID。
  - `smoke.sh`：在 VM 裡對 `solution` 分支跑完第 1～8 步，逐項檢查 HTTP 和 PromQL 的結果。

- [ ] **Step 1：** 寫三個 PVE 腳本，在本機用 `ssh pve730a 'bash -s' < script` 執行。建立範本，再用 `new-vm.sh 117 lsa-lab-demo 4 8192` 建出 demo VM，預期印出 IP，而且 `ssh student@<ip> true` 成功。
- [ ] **Step 2：** 在 demo VM 上照官方 docker-ce apt 步驟安裝 Docker，確認 `docker compose version` ≥ 2.20。
- [ ] **Step 3：** 寫 `smoke.sh`。它依序疊加 include 和 `docker compose up -d --build`，並斷言以下各項：
  - `curl :8000/metrics` 包含 `course_enroll_total`
  - Prometheus API `up{job="course-app"}` 為 1
  - 修正版後 `up{job="node"}` 為 1
  - loadgen 尖峰期間 `sum(rate(course_enroll_total[1m])) > 20`
  - `docker compose stop app` 後 45 秒內，`ALERTS{alertname="CourseAppDown",alertstate="firing"}` 存在
  - Grafana `/api/health` 正常
  - 尖峰期間非熱門課的請求延遲 < 1s（用 curl 計時抽查，對應 Review Focus 第 3 點）
- [ ] **Step 4：** 在 demo VM 上用 `solution` 跑 `smoke.sh`，預期全部 PASS。失敗就修正，並 commit 到對應的分支。
- [ ] **Step 5：坑的實測。** 天真版和修正版各跑一次，記錄 `nproc`、`free -b`、`df -B1 /`、`ip -br a` 與對應 PromQL 的值；同時記錄 ufw 狀態，以及忘了改 target 時 Targets 頁的錯誤字串。寫進 `docs/pitfall-measurements.md`。結果和 spec 預期不同時，以實測為準，並標記需要改講義。
- [ ] **Step 6：** 在 demo VM 上疊 `demo/o11y`，完成 Task 6 Step 2 的驗證。
- [ ] **Step 7：Commit**：`test: e2e smoke and pitfall measurements`。

### Task 8：講義 Lab 段落草稿

**Files：** Create：`docs/handout-lab.md`

- [ ] **Step 1：** 依 spec 第 6 節的步驟 0～8 撰寫。每一步包含：
  - 要打的指令
  - 預期看到什麼（用 Task 7 實測的真實輸出）
  - `:::spoiler 解答` 區塊
  
  另外加上第 0 步的 Docker 安裝和 rootless／snap 檢查、「課前準備（選做）」，以及第 4 步的對照表（空白給學生填）和成因說明。用詞要以完全不懂 monitoring 的資管系學生為讀者。
- [ ] **Step 2：** 自己照字面在新的 VM 上走一遍，任何一步要靠猜才做得下去就改寫。
- [ ] **Step 3：Commit**：`docs: handout lab draft`。

### Task 9：彩排 2～3 輪

**Files：** Create：`docs/rehearsal/round-N.md`、`docs/rehearsal/stuck-list.md`

- [ ] **Step 1：** `new-vm.sh 118 lsa-rehearsal-1 2 4096`（記憶體用 spec 建議的學生規格）。在使用者同意推上 GitHub 之前，先用 `git bundle` 把 `main` 複製進 VM；講義裡的 clone 指令暫時改成從 bundle clone。
- [ ] **Step 2：** 派一個 subagent，扮演「完全不懂 monitoring 的資管系學生」，只照 `docs/handout-lab.md` 的字面在 VM 上做，repo 用 `main` 分支。卡住就停，回報步驟、錯誤訊息，以及它以為那句話是什麼意思。結果寫進 `round-N.md`。
- [ ] **Step 3：** 依回報修正講義或組合包，commit 後 `destroy-vm.sh 118`。
- [ ] **Step 4：** 重複 Step 1～3，直到某一輪沒有新的卡點，或做滿 3 輪。最後彙整成 `stuck-list.md`，給助教會議用。
