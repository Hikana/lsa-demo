# node-exporter 的坑：實測紀錄

- 量測日期：2026-11-29
- 環境：pve-730-a 上的 VM 117（`lsa-lab-demo`），Ubuntu 24.04 cloud image（noble），4 vCPU、8 GiB RAM、40 GB 磁碟
- Docker Engine 29.10.1（官方 docker-ce apt repo，rootful），Docker Compose v5.8.1
- node-exporter `quay.io/prometheus/node-exporter:v1.13.1`，Prometheus `quay.io/prometheus/prometheus:v3.16.0`
- 主機指令與 PromQL 在同一分鐘內取值；PromQL 用 Prometheus HTTP API 即時查詢。

標記說明：**「需改講義」** 表示實測結果和 spec 5.3 節表格的「預期」不同，講義要照實測改寫。

## 1. 天真版（`compose.naive.yaml`，target `node-exporter:9100`）

| 項目 | 主機指令（實測） | PromQL | PromQL 實測 | spec 預期 | 結論 |
|---|---|---|---|---|---|
| CPU 數 | `nproc` → `4` | `count(node_cpu_seconds_total{mode="idle"})` | `4` | 相同 | 相同，符合預期 |
| 記憶體總量 | `free -b` → total `8326922240` | `node_memory_MemTotal_bytes` | `8326922240` | 相同 | 相同，符合預期 |
| 根目錄大小 | `df -B1 /` → `/dev/sda1 40483942400` | `node_filesystem_size_bytes{mountpoint="/"}` | **查無結果（Empty query result）** | 不同（看到容器的 overlay） | **需改講義**（見下方說明） |
| 網卡 | `ip -br a` → 9 張：`lo`、`eth0`、`docker0`、`br-…`、5 張 `veth…` | `node_network_info` | 2 張：`lo`、`eth0`（MAC `4a:95:4f:82:d5:b4`，是容器自己的 eth0；主機 eth0 的 MAC 是 `bc:24:11:74:6d:32`） | 不同（只看得到容器自己的 eth0） | 符合預期，但有陷阱（見下方說明） |

### 根目錄：不是「看到 overlay」，而是「查不到」（需改講義）

- 容器裡的 `/` 確實是 overlay（`/proc/mounts` 第一行：`overlay / overlay rw,relatime,lowerdir=/var/lib/containerd/...`）。
- 但 node-exporter 預設的 `--collector.filesystem.fs-types-exclude` 本來就排除 `overlay`（以及 proc、sysfs 等虛擬檔案系統），所以 `mountpoint="/"` 這條 series **根本不存在**，Graph 頁面會顯示 `Empty query result`。
- 不加篩選查 `node_filesystem_size_bytes`，天真版只回三條，而且大小都是**主機整顆磁碟**的大小：

  | mountpoint | device | fstype | 值 |
  |---|---|---|---|
  | `/etc/hostname` | `/dev/sda1` | ext4 | 40483942400 |
  | `/etc/hosts` | `/dev/sda1` | ext4 | 40483942400 |
  | `/etc/resolv.conf` | `/dev/sda1` | ext4 | 40483942400 |

  這三個是 Docker 從主機 bind mount 進容器的檔案，所以會顯示主機磁碟的大小。
- 建議講義改法：對照表的「預期」寫「查不到（空的）」；再請學生拿掉 `{mountpoint="/"}` 查一次，看到 `/etc/hosts` 這類奇怪的掛載點，藉此說明「容器有自己的掛載表（mount namespace），node-exporter 看不到主機的 `/`」。成因的說法（mount namespace）不用改。

### 網卡：名稱一樣，要看 MAC 或數量

- 這台 VM 的主機網卡剛好也叫 `eth0`，所以只看名稱會以為一樣；實際上是容器自己的 veth 對端（`duplex="full"`、MAC 不同）。學生筆電的主機網卡多半叫 `enp0s3`、`wlp2s0` 之類，比較容易看出差異，但講義最好提示「比對 MAC（`address` 標籤）或張數」。
- 換版本之後，舊 target 的 series 最多還會在即時查詢裡出現 5 分鐘（Prometheus 的 lookback）。實測切換後 `node_network_info` 裡還混著一條舊 instance 的 `veth…`。講義的查詢可以加上 `{instance="node-exporter:9100"}`，或提醒學生看 `instance` 標籤。

## 2. 修正版（`compose.yaml`，target `host.docker.internal:9100`）

| 項目 | 主機指令（實測） | PromQL 實測 | 結論 |
|---|---|---|---|
| CPU 數 | `4` | `4` | 相同 |
| 記憶體總量 | `8326922240` | `8326922240` | 相同 |
| 根目錄大小 | `/dev/sda1 40483942400` | `40483942400`（`device="/dev/sda1"`, `fstype="ext4"`, `mountpoint="/"`） | 相同 |
| 網卡 | `lo`、`eth0`、`docker0`、`br-…`、veth 數張 | 同一組網卡（`count(node_network_info)` = 9，其中一條是剛被刪掉的容器留下的 veth，5 分鐘內消失） | 相同 |

修正版另外看得到 `/boot`、`/boot/efi`、`/run`、`/run/lock`、`/run/user/1000`，和 `df` 一致。

## 3. 第二個坑：換成修正版、忘了改 target

只把 include 換成 `node-exporter/compose.yaml`，`prometheus.yml` 的 node target 還是 `node-exporter:9100` 時，Targets 頁的錯誤字串（逐字）：

```
Get "http://node-exporter:9100/metrics": dial tcp: lookup node-exporter on 127.0.0.11:53: server misbehaving
```

- 注意是 `server misbehaving`，不是常見的 `no such host`。講義引用錯誤訊息時要用這句，並解釋：`127.0.0.11` 是 Docker 內建的 DNS；node-exporter 改用 host 網路後就不在 compose 網路裡，DNS 查不到這個名字。
- 改成 `host.docker.internal:9100` 並 reload 後，`up{job="node"}` 在 5 秒內變回 1。

## 4. ufw

- Ubuntu 24.04 cloud image 預設 `ufw status` → `Status: inactive`。這個狀態下 Prometheus 容器連主機的 `host.docker.internal:9100` 完全正常。
- 測試：`ufw allow OpenSSH` → `ufw default deny incoming` → `ufw enable`：
  - 容器 → 主機 9100 的**新連線**被擋：Targets 頁顯示

    ```
    Get "http://host.docker.internal:9100/metrics": context deadline exceeded
    ```

    `journalctl -k` 會看到 `[UFW BLOCK] ... DPT=9100`。
  - 陷阱：`ufw enable` 當下 Prometheus 已經開著的 keep-alive 連線不受影響，node target 會繼續 UP，直到 Prometheus 重啟（或連線斷掉）才變 DOWN。學生可能會覺得「開防火牆之後過一陣子才壞」。
  - Docker 發布的 port（8000、9090、3000）從區網仍然連得到（Docker 自己的 iptables 規則繞過 ufw）；用 host 網路的 9100 從區網連不到。
  - 解法（實測有效）：`sudo ufw allow from 172.16.0.0/12 to any port 9100 proto tcp`，node target 10 秒內恢復 UP。
- 測完已 `ufw disable` + `ufw reset`，VM 回到預設的 inactive。
- 學生筆電（桌面版 Ubuntu 24.04）預設同樣是 inactive（未在本次實測，屬推論）；講義建議加一句：「如果你自己開過 ufw，第 5 步 target 會 `context deadline exceeded`，請加上面那條規則」。

## 5. 其他和講義有關的實測

- **vim 改設定檔後 reload 沒反應（已修正）**：原本 `prometheus/compose.yaml` 單獨掛 `prometheus.yml` 一個檔案。vim（Ubuntu 預設設定）存檔會換掉檔案的 inode（實測 548385 → 534889），`git checkout` 也會；容器裡還是舊檔，`curl -X POST localhost:9090/-/reload` 載入的是舊設定。已改成掛整個 `prometheus/` 資料夾（`./:/etc/prometheus:ro`），兩個分支都已修正。
- **告警多久會 Firing（已修正）**：原本沒設 `evaluation_interval`，預設 1 分鐘，`docker compose stop app` 後 45 秒內不會 Firing。已在 `global` 加 `evaluation_interval: 5s`；實測停掉 app 後 32 秒 `CourseAppDown` 變成 firing。
- **Prometheus 資料保存**：`docker compose up -d --force-recreate prometheus` 前後，`count_over_time(up{job="course-app"}[1h])` 從 10 變 11，資料沒有遺失（named volume `prometheus-data`）。
- **Grafana 13.2.7 首頁**：匿名打開 `http://localhost:3000/` 會轉到 `/d/default-home-dashboard/home`，內容是「選課系統」儀表板，五個 panel 都有資料。講義若寫儀表板網址，用首頁 `http://localhost:3000/` 就好，不要寫 `/d/course`。
- **尖峰延遲**（loadgen 每秒 50 筆時用 curl 抽查）：非 GE101 或學號非 s108／s109 的請求 0.003～0.006 秒；GE101 + s108／s109 的請求 2.58～2.98 秒。
