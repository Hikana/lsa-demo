#!/usr/bin/env bash
# 在 pve-730-a 上建立 Ubuntu 24.04 cloud-init 範本（VMID 190, tpl-ubuntu2404-lab）。
# 用法（在本機）：ssh pve730a 'bash -s' < scripts/pve/make-template.sh
# 前置：/var/lib/vz/template/iso/noble-server-cloudimg-amd64.img 與 /root/workvm.pub 已在 PVE 上。
# 副作用：會寫入叢集共用的 /mnt/pve/shared-fs/snippets/lsa-lab-vendor.yaml。這個檔案屬於本 lab
# （範本 190 的 cicustom vendor-data 用到它）；範本與 117/118 都刪掉之後可以一併刪除。
set -euo pipefail

VMID=190
NAME=tpl-ubuntu2404-lab
IMG=/var/lib/vz/template/iso/noble-server-cloudimg-amd64.img
PUBKEY=/root/workvm.pub
STORAGE=local-lvm
BRIDGE=vmbr0
# 使用 shared-fs（cephfs，已開 snippets 內容類型）放 vendor-data，不改動任何 storage 設定
SNIPPET_STORAGE=shared-fs
SNIPPET_NAME=lsa-lab-vendor.yaml
SNIPPET_PATH=/mnt/pve/shared-fs/snippets/$SNIPPET_NAME

if qm status "$VMID" >/dev/null 2>&1; then
  existing=$(qm config "$VMID" | awk '/^name:/{print $2}')
  if [[ "$existing" == "$NAME" ]]; then
    if qm config "$VMID" | grep -q '^template: 1'; then
      echo "範本 $VMID ($NAME) 已存在，略過。要重建請先 destroy-vm.sh $VMID" >&2
      exit 0
    fi
    echo "VMID $VMID ($NAME) 存在但不是範本（上次建到一半？）。請先跑 destroy-vm.sh $VMID 再重跑本腳本。" >&2
    exit 1
  fi
  echo "VMID $VMID 已被 '$existing' 使用，停止。" >&2
  exit 1
fi
[[ -f "$IMG" ]] || { echo "找不到 $IMG" >&2; exit 1; }
[[ -f "$PUBKEY" ]] || { echo "找不到 $PUBKEY" >&2; exit 1; }

# cloud image 沒有 qemu-guest-agent；用 vendor-data 在第一次開機時裝好並啟動
cat > "$SNIPPET_PATH" <<'YAML'
#cloud-config
package_update: true
packages:
  - qemu-guest-agent
runcmd:
  - systemctl enable --now qemu-guest-agent
YAML

qm create "$VMID" --name "$NAME" --ostype l26 \
  --cpu x86-64-v3 --cores 2 --memory 4096 \
  --net0 virtio,bridge="$BRIDGE" \
  --scsihw virtio-scsi-single \
  --serial0 socket --vga serial0 \
  --agent enabled=1
qm set "$VMID" --scsi0 "$STORAGE:0,import-from=$IMG,discard=on,iothread=1"
qm set "$VMID" --ide2 "$STORAGE:cloudinit" --boot order=scsi0
qm set "$VMID" --ciuser student --sshkeys "$PUBKEY" --ipconfig0 ip=dhcp \
  --cicustom "vendor=$SNIPPET_STORAGE:snippets/$SNIPPET_NAME"
qm template "$VMID"
echo "範本完成：$VMID $NAME"
