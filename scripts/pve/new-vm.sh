#!/usr/bin/env bash
# 從範本 190 full clone 一台新 VM，開機並等 qemu-guest-agent 回報 IP 後印出。
# 用法（在本機）：ssh pve730a 'bash -s' -- <vmid> <name> [cores] [mem_mb] [disk] < scripts/pve/new-vm.sh
# 最後一行輸出是 IPv4 位址。
set -euo pipefail

TEMPLATE=190
VMID=${1:?用法：new-vm.sh <vmid> <name> [cores] [mem_mb] [disk]}
NAME=${2:?用法：new-vm.sh <vmid> <name> [cores] [mem_mb] [disk]}
CORES=${3:-4}
MEM=${4:-8192}
DISK=${5:-40G}
TIMEOUT_S=${TIMEOUT_S:-600}

# 只允許 lab 專用的 VMID 與名稱
case "$VMID" in 117|118) ;; *) echo "VMID $VMID 不在允許清單 {117,118}" >&2; exit 1;; esac
[[ "$NAME" == lsa-* ]] || { echo "名稱必須以 lsa- 開頭" >&2; exit 1; }
if qm status "$VMID" >/dev/null 2>&1; then
  echo "VMID $VMID 已存在，先用 destroy-vm.sh 刪掉" >&2; exit 1
fi

# 確認 190 仍是本 lab 的範本，才拿來 clone
tpl_cfg=$(qm config "$TEMPLATE" 2>/dev/null) || { echo "範本 $TEMPLATE 不存在，先跑 make-template.sh" >&2; exit 1; }
grep -q '^name: tpl-ubuntu2404-lab$' <<<"$tpl_cfg" || { echo "VMID $TEMPLATE 不是 tpl-ubuntu2404-lab，停止" >&2; exit 1; }
grep -q '^template: 1' <<<"$tpl_cfg" || { echo "VMID $TEMPLATE 不是範本（template: 1），先 destroy-vm.sh $TEMPLATE 再重跑 make-template.sh" >&2; exit 1; }

qm clone "$TEMPLATE" "$VMID" --name "$NAME" --full 1 --storage local-lvm >&2
qm set "$VMID" --cores "$CORES" --memory "$MEM" >&2
qm resize "$VMID" scsi0 "$DISK" >&2
qm start "$VMID" >&2

deadline=$((SECONDS + TIMEOUT_S))
ip=""
while (( SECONDS < deadline )); do
  if out=$(qm guest cmd "$VMID" network-get-interfaces 2>/dev/null); then
    ip=$(printf '%s' "$out" | python3 -c '
import json,sys
for i in json.load(sys.stdin):
    if i.get("name")=="lo": continue  # 172.17.* 是 docker0，其他位址都可能是 vmbr0 的 DHCP
    for a in i.get("ip-addresses",[]):
        if a.get("ip-address-type")=="ipv4" and not a["ip-address"].startswith("172.17."):
            print(a["ip-address"]); sys.exit()
')
    [[ -n "$ip" ]] && break
  fi
  sleep 5
done
[[ -n "$ip" ]] || { echo "等了 ${TIMEOUT_S}s 還拿不到 IP（guest agent 未回應）" >&2; exit 1; }
echo "$ip"
