# HANDOFF：2026-12 LSA o11y / monitoring 課程收尾

寫於 2026-12-11。12/10 上課結束後的整理：做了什麼、東西放在哪、哪些 VM 可以刪。
密碼和 community 都不寫在這份文件（這個 repo 是公開的）。

## 1. SRX550M 監控 demo（本資料夾）

- 跑在 pve-730-a 的 VM 132 `lsa-monitor`（10.32.22.216，DHCP，MAC BC:24:11:73:93:54）。
  **2026-12-11 已正常關機**，`qm start 132` 可以再開起來。
- VM 上的 `~/srx-monitor/` 就是這個資料夾，以下是推上來時改掉的地方：
  - 換成佔位字：SNMP community、Gmail 帳號、收件人、SRX IP
  - `alertmanager/gmail-app-password` 沒有推上來，只留在 VM 上
- Grafana 的 dashboard 存在 Docker volume `grafana-data`，**沒有匯出**。主機面板是匯入 1860 號，SRX 面板是手動建的（查 `srx_cpu`）。
- VM 132 有兩個 Proxmox snapshot：`full-stack-20261209`、`rebuilt-by-hikana-20261209`。
- VM 上還有：`~/apt-backup`（apt 版的舊設定），以及 grafana 和 zabbix 的 .deb 安裝檔。

### SRX 端目前的狀態（使用者在 SRX 上自己設的）
- `snmp community <community> authorization read-only`，clients 只允許 `10.32.22.216/32`
- zone `lab` 的 ge-0/0/1.0 開了 `host-inbound-traffic system-services snmp`
- **如果刪掉 VM 132**，記得把 SRX 上的 SNMP community 和 host-inbound snmp 一起拿掉，不然設定會一直留著，沒人用。

## 2. 為這門課開的 VM（全在 pve-730-a，都從模板 190 clone）

建立時間取自 LVM 磁碟的建立時間（+0800），pve task log 的時間對得上。

| VMID | 名稱 | 建立時間 | 規格 | 用途 | 目前狀態 | 建議 |
|---|---|---|---|---|---|---|
| 190 | tpl-ubuntu2404-lab | 11/29 18:00 | 模板 | 所有 lab VM 的來源 | 模板 | **保留**。只要還會再 clone VM 就需要它 |
| 117 | lsa-lab-demo | 11/29 18:01 | 4C/8G/40G，用了 9.6G | 選課組合包的 solution，加上 OTel、Tempo trace 示範 | 執行中 | **可刪**。程式在 GitHub 的 main 和 solution 分支。刪之前看一下 home 底下的 `pw`、`lab.bundle`、`measure.sh` 要不要留 |
| 118 | lsa-nginx-rehearsal | 12/01 14:18 | 4C/8G/40G，用了 5.5G | nginx-lab 的彩排機 | 執行中 | **可刪**。之前就已經標成「彩排機，可砍」 |
| 132 | lsa-monitor | 12/04 16:00 | 2C/4G/20G，有 2 個 snapshot | SRX 的 SNMP 監控 demo（本資料夾） | **已關機** | 可以先關著放；確定不用了再刪，順便清掉 SRX 端的設定 |
| 135 | lsa-slowenroll-rehearsal | 12/08 14:21 | 4C/8G/30G，用了 7.7G | 「選課 3 秒之謎」講師示範（`demo/slow-enroll-mini`，otel-lgtm） | 執行中 | **可刪**。程式在 repo 裡 |
| 136 | lsa-mail | 12/09 13:14 | 1C/1G/10G，用了 2.4G | 讓 Alertmanager 寄信的共用 Mailpit | 執行中 | **可刪**。上課前就說課後要停。上面存了 Gmail 轉寄設定 |
| 137 | monitor | 12/10 19:52 | 6C/8G/40G | **不是 o11y 用的**，是學生 koyoze 的影像辨識測試機 | 執行中，有人在用 | **保留** |

clone 過程中失敗或重做的（都已經刪掉）：
- 118：11/29 試了三次，12/01 又重來一次
- 137：12/09 試過一次

117、118、132、135、136 全部刪掉的話，可以釋放約 29 GB RAM、18 vCPU、140 GB 的 thin LV 配額。pve-730-a 的 local-lvm 目前已經超配（約 840/744 GiB）。

## 3. 其他殘留
- pve-730-a 上裝了 `snmp` 套件（一開始拿來測 snmpwalk 用的），可以移除。
- VM 137 的 SSH 轉發是在 pve-730-a 用 iptables 手動加的，`10.32.236.1:2237 → 10.32.22.234:22`，comment 是 `hikana-monitor-ssh-137`。這條規則沒有存檔，pve 重開機就會消失。
- 共用 CephFS 上有 snippet `shared-fs:snippets/lsa-lab-vendor.yaml`，是這個 lab 的 cloud-init 用的。如果 190 還要用就保留。

## 4. 這個分支（srx-monitor-demo）
除了 `srx-monitor/`，這個分支也一起帶上了本機 main 原本還沒推的 3 個 commit：
- `demo/slow-enroll`（完整版，後來被刪掉）
- `demo/slow-enroll-mini`
- 刪除完整版的那個 commit

還沒合進 main。
