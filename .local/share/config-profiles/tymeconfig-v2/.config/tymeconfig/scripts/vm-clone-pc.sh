#!/usr/bin/env bash
set -euo pipefail

# Full-PC Arch Linux BTRFS -> Bootable UEFI QEMU/KVM raw disk cloner.
# Must run as root (invoked via pkexec by vm-manager.py).

VM_DIR="${1:-}"
TARGET_USER="${2:-tyme}"

if [[ -z "$VM_DIR" ]]; then
    echo "Usage: $0 <vm_dir> [target_user]" >&2
    exit 2
fi

mkdir -p "$VM_DIR"
LOG_FILE="$VM_DIR/clone.log"
IMG_FILE="$VM_DIR/disk.img"
DONE_FILE="$VM_DIR/clone.done"
FAIL_FILE="$VM_DIR/clone.fail"
rm -f "$DONE_FILE" "$FAIL_FILE"
exec > >(tee -a "$LOG_FILE") 2>&1

HOST_BTRFS_MNT="/tmp/tyme-clone-host-$$"
VM_BTRFS_MNT="/tmp/tyme-clone-vmbtrfs-$$"
CHROOT_MNT="/tmp/tyme-clone-chroot-$$"
SNAP_PREFIX="_tyme_vm_snap_$$"
LOOP_DEV=""
SNAPS_CREATED=()

cleanup() {
    set +e
    for m in "$CHROOT_MNT/sys" "$CHROOT_MNT/proc" "$CHROOT_MNT/dev/pts" "$CHROOT_MNT/dev" \
             "$CHROOT_MNT/boot" "$CHROOT_MNT/var/log" "$CHROOT_MNT/var/cache/pacman/pkg" \
             "$CHROOT_MNT/home" "$CHROOT_MNT" "$VM_BTRFS_MNT"; do
        if mountpoint -q "$m" 2>/dev/null; then
            umount -lf "$m" 2>/dev/null || true
        fi
    done
    if [[ -n "$LOOP_DEV" ]]; then
        losetup -d "$LOOP_DEV" 2>/dev/null || true
    fi
    if mountpoint -q "$HOST_BTRFS_MNT" 2>/dev/null; then
        for sn in "${SNAPS_CREATED[@]}"; do
            btrfs subvolume delete "$HOST_BTRFS_MNT/$sn" >/dev/null 2>&1 || true
        done
        umount -lf "$HOST_BTRFS_MNT" 2>/dev/null || true
    fi
    rmdir "$CHROOT_MNT" "$VM_BTRFS_MNT" "$HOST_BTRFS_MNT" 2>/dev/null || true
}

on_err() {
    local code=$?
    echo "[ERROR] Clone failed at line $1 (exit $code)"
    printf 'failed\n' > "$FAIL_FILE"
    chown "$TARGET_USER:$TARGET_USER" "$LOG_FILE" "$FAIL_FILE" 2>/dev/null || true
}
trap 'on_err $LINENO' ERR
trap cleanup EXIT

echo "[1/7] Inspecting host filesystems and computing clone size..."
ROOT_SRC="$(findmnt -n -o SOURCE / | sed 's/\[.*\]//')"
BOOT_SRC="$(findmnt -n -o SOURCE /boot || true)"
HOST_ROOT_UUID="$(blkid -s UUID -o value "$ROOT_SRC")"
HOST_BOOT_UUID=""
if [[ -n "$BOOT_SRC" ]]; then
    HOST_BOOT_UUID="$(blkid -s UUID -o value "$BOOT_SRC" || true)"
fi

USED_GB="$(df -BG --output=used / | tail -n 1 | tr -dc '0-9')"
USED_BYTES="$(df -B1 --output=used / | tail -n 1 | tr -dc '0-9')"
AVAIL_GB="$(df -BG --output=avail "$VM_DIR" | tail -n 1 | tr -dc '0-9')"
NEED_GB=$(( USED_GB + 30 ))
if (( NEED_GB < 60 )); then
    NEED_GB=60
fi
if (( USED_GB + 8 >= AVAIL_GB )); then
    echo "Not enough free disk space: need >${USED_GB}G + headroom, have ${AVAIL_GB}G free." >&2
    exit 1
fi
if (( NEED_GB > AVAIL_GB + USED_GB )); then
    NEED_GB=$(( USED_GB + 25 ))
fi

META_FILE="$VM_DIR/clone.meta.json"
write_meta() {
    local stg="$1" cstart="$2"
    printf '{"totalBytes":%s,"startEpoch":%s,"copyStartEpoch":%s,"stage":%s,"totalStages":7}\n' \
        "$USED_BYTES" "$START_EPOCH" "$cstart" "$stg" > "$META_FILE.tmp"
    mv "$META_FILE.tmp" "$META_FILE"
    chown "$TARGET_USER:$TARGET_USER" "$META_FILE" 2>/dev/null || true
}
START_EPOCH="$(date +%s)"
write_meta 1 0

echo "Host root=$ROOT_SRC (UUID=$HOST_ROOT_UUID), used=${USED_GB}G, avail=${AVAIL_GB}G -> image=${NEED_GB}G"

echo "[2/7] Creating sparse GPT raw disk image ($IMG_FILE, ${NEED_GB}G)..."
write_meta 2 0
truncate -s "${NEED_GB}G" "$IMG_FILE"
sfdisk --quiet "$IMG_FILE" <<'EOF'
label: gpt
size=1024M, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="EFI"
type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="ARCH_CLONE"
EOF

LOOP_DEV="$(losetup -Pf --show "$IMG_FILE")"
P1="${LOOP_DEV}p1"
P2="${LOOP_DEV}p2"
for _ in $(seq 1 20); do
    [[ -b "$P1" && -b "$P2" ]] && break
    sleep 0.1
done

echo "[3/7] Formatting EFI (FAT32) and BTRFS root partitions..."
write_meta 3 0
mkfs.vfat -F32 -n TYME_EFI "$P1" >/dev/null
mkfs.btrfs -f -L TYME_CLONE "$P2" >/dev/null

NEW_BOOT_UUID="$(blkid -s UUID -o value "$P1")"
NEW_ROOT_UUID="$(blkid -s UUID -o value "$P2")"
echo "New EFI UUID=$NEW_BOOT_UUID, New BTRFS UUID=$NEW_ROOT_UUID"

echo "[4/7] Inspecting host root layout and cloning system..."
write_meta 4 0
mkdir -p "$HOST_BTRFS_MNT" "$VM_BTRFS_MNT" "$CHROOT_MNT"
ROOT_FSTYPE="$(findmnt -n -o FSTYPE / || true)"
USE_BTRFS_SEND=0
if [[ "$ROOT_FSTYPE" == "btrfs" ]] && mount -o subvolid=5 "$ROOT_SRC" "$HOST_BTRFS_MNT" 2>/dev/null; then
    if btrfs subvolume show "$HOST_BTRFS_MNT/@" >/dev/null 2>&1; then
        USE_BTRFS_SEND=1
    else
        umount "$HOST_BTRFS_MNT" || true
    fi
fi

mount "$P2" "$VM_BTRFS_MNT"
SUBVOLS=("@" "@home" "@pkg" "@log")
COPY_EPOCH="$(date +%s)"

if [[ "$USE_BTRFS_SEND" -eq 1 ]]; then
    for sv in "${SUBVOLS[@]}"; do
        if btrfs subvolume show "$HOST_BTRFS_MNT/$sv" >/dev/null 2>&1; then
            snap="${SNAP_PREFIX}_${sv#@}"
            [[ "$sv" == "@" ]] && snap="${SNAP_PREFIX}_root"
            btrfs subvolume snapshot -r "$HOST_BTRFS_MNT/$sv" "$HOST_BTRFS_MNT/$snap" >/dev/null
            SNAPS_CREATED+=("$snap")
            echo "  Snapshotted $sv -> $snap"
        fi
    done

    echo "[5/7] Cloning full PC subvolumes via btrfs send/receive (copying everything)..."
    write_meta 5 "$COPY_EPOCH"
    for sv in "${SUBVOLS[@]}"; do
        if btrfs subvolume show "$HOST_BTRFS_MNT/$sv" >/dev/null 2>&1; then
            snap="${SNAP_PREFIX}_${sv#@}"
            [[ "$sv" == "@" ]] && snap="${SNAP_PREFIX}_root"
            echo "  Streaming $sv into VM image (this copies every package, file & config)..."
            btrfs send -q "$HOST_BTRFS_MNT/$snap" | btrfs receive -q "$VM_BTRFS_MNT"
            mv "$VM_BTRFS_MNT/$snap" "$VM_BTRFS_MNT/$sv"
            btrfs property set -ts "$VM_BTRFS_MNT/$sv" ro false
        fi
    done

    umount "$VM_BTRFS_MNT"
    for sn in "${SNAPS_CREATED[@]}"; do
        btrfs subvolume delete "$HOST_BTRFS_MNT/$sn" >/dev/null 2>&1 || true
    done
    SNAPS_CREATED=()
    umount "$HOST_BTRFS_MNT"
else
    echo "[5/7] Creating VM subvolumes and copying host filesystem..."
    write_meta 5 "$COPY_EPOCH"
    btrfs subvolume create "$VM_BTRFS_MNT/@" >/dev/null
    btrfs subvolume create "$VM_BTRFS_MNT/@home" >/dev/null
    if command -v rsync >/dev/null 2>&1; then
        rsync -aAXH --numeric-ids \
            --exclude=/dev/* --exclude=/proc/* --exclude=/sys/* --exclude=/tmp/* \
            --exclude=/run/* --exclude=/mnt/* --exclude=/media/* --exclude=/lost+found \
            --exclude=/boot/* --exclude=/home/*/.local/share/tyme-vms/* \
            / "$VM_BTRFS_MNT/@/"
    else
        cp -a --one-file-system / "$VM_BTRFS_MNT/@/"
    fi
    umount "$VM_BTRFS_MNT"
fi

echo "[6/7] Mounting cloned system & copying /boot + updating VM fstab/bootloader..."
write_meta 6 "$COPY_EPOCH"
mount -o subvol=@,compress=zstd:3 "$P2" "$CHROOT_MNT"
mkdir -p "$CHROOT_MNT/home" "$CHROOT_MNT/var/cache/pacman/pkg" "$CHROOT_MNT/var/log" "$CHROOT_MNT/boot"
mount -o subvol=@home,compress=zstd:3 "$P2" "$CHROOT_MNT/home" || true
mount -o subvol=@pkg,compress=zstd:3 "$P2" "$CHROOT_MNT/var/cache/pacman/pkg" || true
mount -o subvol=@log,compress=zstd:3 "$P2" "$CHROOT_MNT/var/log" || true
mount "$P1" "$CHROOT_MNT/boot"

cp -a /boot/. "$CHROOT_MNT/boot/"

# Patch fstab inside cloned VM ONLY
if [[ -f "$CHROOT_MNT/etc/fstab" ]]; then
    sed -i "s|$HOST_ROOT_UUID|$NEW_ROOT_UUID|g" "$CHROOT_MNT/etc/fstab"
    if [[ -n "$HOST_BOOT_UUID" ]]; then
        sed -i "s|$HOST_BOOT_UUID|$NEW_BOOT_UUID|g" "$CHROOT_MNT/etc/fstab"
    fi
fi

# Patch systemd-boot entries & kernel cmdline inside cloned VM ONLY
for f in "$CHROOT_MNT/boot/loader/entries/"*.conf "$CHROOT_MNT/etc/kernel/cmdline"; do
    [[ -f "$f" ]] || continue
    sed -i "s|$HOST_ROOT_UUID|$NEW_ROOT_UUID|g" "$f"
done

echo "[7/7] Adding virtio/btrfs modules & rebuilding VM initramfs..."
write_meta 7 "$COPY_EPOCH"
if [[ -f "$CHROOT_MNT/etc/mkinitcpio.conf" ]]; then
    if grep -q '^MODULES=()' "$CHROOT_MNT/etc/mkinitcpio.conf"; then
        sed -i 's|^MODULES=()|MODULES=(virtio_blk virtio_pci virtio_scsi bochs vmwgfx btrfs usbhid hid_generic)|' "$CHROOT_MNT/etc/mkinitcpio.conf"
    else
        sed -i 's|^MODULES=(\(.*\))|MODULES=(\1 virtio_blk virtio_pci virtio_scsi bochs vmwgfx btrfs usbhid hid_generic)|' "$CHROOT_MNT/etc/mkinitcpio.conf"
    fi
fi

mount --bind /dev "$CHROOT_MNT/dev"
mount --bind /dev/pts "$CHROOT_MNT/dev/pts"
mount -t proc proc "$CHROOT_MNT/proc"
mount -t sysfs sysfs "$CHROOT_MNT/sys"

chroot "$CHROOT_MNT" /usr/bin/mkinitcpio -P || true

chown "$TARGET_USER:$TARGET_USER" "$IMG_FILE" "$LOG_FILE"
printf 'ok\n' > "$DONE_FILE"
chown "$TARGET_USER:$TARGET_USER" "$DONE_FILE"
echo "[DONE] Full-PC Arch VM clone ready!"
