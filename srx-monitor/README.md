# srx-monitor：用 Prometheus + SNMP 監控 Juniper SRX550M

2026-12 LSA o11y 課程 demo。原本跑在 pve-730-a 的 VM 132 `lsa-monitor`（Ubuntu 24.04）。

## 為什麼要 SNMP
SRX 的 Junos CLI 不能下 `top`（`unknown command`），要先 `start shell` 才行。
所以監控網路設備時，要讓設備透過 SNMP 把數字交出來，不是登進去看。

## 架構
```
SRX550M --(SNMP v2c, UDP 161)--> snmp-exporter --> Prometheus --> Grafana
                                  VM 本機 node-exporter --^         Alertmanager → Gmail
```
Prometheus 的 target 寫的是 SRX 的 IP，但實際連的是 snmp-exporter。exporter 負責把 SNMP「翻譯」成 Prometheus 看得懂的格式（見 `relabel_configs`）。

## SRX 端設定（在 SRX CLI 下）
```
set snmp community <SNMP_COMMUNITY> authorization read-only
set snmp community <SNMP_COMMUNITY> clients <監控VM IP>/32
set security zones security-zone lab interfaces ge-0/0/1.0 host-inbound-traffic system-services snmp
commit confirmed 5
commit
```

## 啟動
1. 把 `<SNMP_COMMUNITY>`、`<SRX_IP>`、`<YOUR_GMAIL>`、`<ALERT_RECEIVER>` 換成自己的值
2. Gmail 應用程式密碼寫進 `alertmanager/gmail-app-password`（已在 .gitignore）
3. `docker compose up -d`
4. Prometheus：http://<VM>:9090 → 查 `srx_cpu`；Grafana 只綁 127.0.0.1:3000，用 SSH 通道看

## 用到的 OID（Debian 的 snmp 套件沒 MIB，所以用數字）
| OID | 意義 |
|---|---|
| 1.3.6.1.4.1.2636.3.1.13.1.8.9.1.0.0 | jnxOperatingCPU，Routing Engine |
| 1.3.6.1.2.1.1.3.0 | sysUpTime |

驗證：`snmpget -v2c -c <SNMP_COMMUNITY> <SRX_IP> 1.3.6.1.4.1.2636.3.1.13.1.8.9.1.0.0`

Grafana 主機面板用 dashboard ID 1860（Node Exporter Full）。
