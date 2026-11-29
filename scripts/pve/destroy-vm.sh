#!/usr/bin/env bash
# 刪除 lab 用的 VM。只接受 VMID 117、118、190，且名稱必須以 lsa- 開頭或等於 tpl-ubuntu2404-lab。
# 用法（在本機）：ssh pve730a 'bash -s' -- <vmid> < scripts/pve/destroy-vm.sh
set -euo pipefail

VMID=${1:?用法：destroy-vm.sh <vmid>}
case "$VMID" in
  117|118|190) ;;
  *) echo "拒絕：VMID $VMID 不在允許清單 {117,118,190}" >&2; exit 1;;
esac
if ! qm status "$VMID" >/dev/null 2>&1; then
  echo "VMID $VMID 不存在，略過" >&2; exit 0
fi
name=$(qm config "$VMID" | awk '/^name:/{print $2}')
if [[ "$name" != lsa-* && "$name" != "tpl-ubuntu2404-lab" ]]; then
  echo "拒絕：VMID $VMID 的名稱是 '$name'，不是 lab 的 VM" >&2; exit 1
fi
qm stop "$VMID" --skiplock 1 >/dev/null 2>&1 || true
qm destroy "$VMID" --purge 1
echo "已刪除 $VMID ($name)"
