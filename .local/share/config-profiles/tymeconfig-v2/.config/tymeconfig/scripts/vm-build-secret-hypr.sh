#!/usr/bin/env bash
set -euo pipefail

# Build an isolated Secret Hyprland QEMU/KVM VM (real VM, NOT running on host PC).
# Copies OS root (@) + /boot, creates a clean isolated @home/tyme with Hyprland + tymeconfig-v2 only.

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

HOST_BTRFS_MNT="/tmp/tyme-shv-host-$$"
VM_BTRFS_MNT="/tmp/tyme-shv-vmbtrfs-$$"
CHROOT_MNT="/tmp/tyme-shv-chroot-$$"
SNAP_NAME="_tyme_shv_snap_$$"
LOOP_DEV=""
SNAP_CREATED="false"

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
        if [[ "$SNAP_CREATED" == "true" ]]; then
            btrfs subvolume delete "$HOST_BTRFS_MNT/$SNAP_NAME" >/dev/null 2>&1 || true
        fi
        umount -lf "$HOST_BTRFS_MNT" 2>/dev/null || true
    fi
    rmdir "$CHROOT_MNT" "$VM_BTRFS_MNT" "$HOST_BTRFS_MNT" 2>/dev/null || true
}

on_err() {
    local code=$?
    echo "[ERROR] Secret Hyprland VM build failed at line $1 (exit $code)"
    printf 'failed\n' > "$FAIL_FILE"
    chown "$TARGET_USER:$TARGET_USER" "$LOG_FILE" "$FAIL_FILE" 2>/dev/null || true
}
trap 'on_err $LINENO' ERR
trap cleanup EXIT

echo "[1/7] Checking host filesystem for Secret Hyprland VM base..."
ROOT_SRC="$(findmnt -n -o SOURCE / | sed 's/\[.*\]//')"
BOOT_SRC="$(findmnt -n -o SOURCE /boot || true)"
HOST_ROOT_UUID="$(blkid -s UUID -o value "$ROOT_SRC")"
HOST_BOOT_UUID=""
[[ -n "$BOOT_SRC" ]] && HOST_BOOT_UUID="$(blkid -s UUID -o value "$BOOT_SRC" || true)"

OS_BYTES="$(du -sb --one-file-system /usr /opt /etc /var/lib 2>/dev/null | awk '{s+=$1} END {print (s>0 ? s : 12000000000)}')"
META_FILE="$VM_DIR/clone.meta.json"
START_EPOCH="$(date +%s)"
write_meta() {
    local stg="$1" cstart="$2"
    printf '{"totalBytes":%s,"startEpoch":%s,"copyStartEpoch":%s,"stage":%s,"totalStages":7}\n' \
        "$OS_BYTES" "$START_EPOCH" "$cstart" "$stg" > "$META_FILE.tmp"
    mv "$META_FILE.tmp" "$META_FILE"
    chown "$TARGET_USER:$TARGET_USER" "$META_FILE" 2>/dev/null || true
}
write_meta 1 0

echo "[2/7] Creating 40G sparse GPT raw VM disk ($IMG_FILE)..."
write_meta 2 0
truncate -s 40G "$IMG_FILE"
sfdisk --quiet "$IMG_FILE" <<'EOF'
label: gpt
size=1024M, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="EFI"
type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="SECRET_HYPR_VM"
EOF

LOOP_DEV="$(losetup -Pf --show "$IMG_FILE")"
P1="${LOOP_DEV}p1"
P2="${LOOP_DEV}p2"
for _ in $(seq 1 20); do
    [[ -b "$P1" && -b "$P2" ]] && break
    sleep 0.1
done

echo "[3/7] Formatting VM EFI and BTRFS partitions..."
write_meta 3 0
mkfs.vfat -F32 -n SECRET_EFI "$P1" >/dev/null
mkfs.btrfs -f -L SECRET_HYPR "$P2" >/dev/null
NEW_BOOT_UUID="$(blkid -s UUID -o value "$P1")"
NEW_ROOT_UUID="$(blkid -s UUID -o value "$P2")"

echo "[4/7] Snapshotting & sending Arch OS root (@) into VM..."
COPY_EPOCH="$(date +%s)"
write_meta 4 "$COPY_EPOCH"
mkdir -p "$HOST_BTRFS_MNT" "$VM_BTRFS_MNT" "$CHROOT_MNT"
mount -o subvolid=5 "$ROOT_SRC" "$HOST_BTRFS_MNT"
mount "$P2" "$VM_BTRFS_MNT"

btrfs subvolume snapshot -r "$HOST_BTRFS_MNT/@" "$HOST_BTRFS_MNT/$SNAP_NAME" >/dev/null
SNAP_CREATED="true"
btrfs send -q "$HOST_BTRFS_MNT/$SNAP_NAME" | btrfs receive -q "$VM_BTRFS_MNT"
mv "$VM_BTRFS_MNT/$SNAP_NAME" "$VM_BTRFS_MNT/@"
btrfs property set -ts "$VM_BTRFS_MNT/@" ro false

btrfs subvolume delete "$HOST_BTRFS_MNT/$SNAP_NAME" >/dev/null 2>&1 || true
SNAP_CREATED="false"
umount "$HOST_BTRFS_MNT"

echo "[5/7] Creating clean isolated @home, @pkg, @log inside VM..."
write_meta 5 "$COPY_EPOCH"
btrfs subvolume create "$VM_BTRFS_MNT/@home" >/dev/null
btrfs subvolume create "$VM_BTRFS_MNT/@pkg" >/dev/null
btrfs subvolume create "$VM_BTRFS_MNT/@log" >/dev/null
umount "$VM_BTRFS_MNT"

mount -o subvol=@,compress=zstd:3 "$P2" "$CHROOT_MNT"
mkdir -p "$CHROOT_MNT/home" "$CHROOT_MNT/var/cache/pacman/pkg" "$CHROOT_MNT/var/log" "$CHROOT_MNT/boot"
mount -o subvol=@home,compress=zstd:3 "$P2" "$CHROOT_MNT/home"
mount -o subvol=@pkg,compress=zstd:3 "$P2" "$CHROOT_MNT/var/cache/pacman/pkg"
mount -o subvol=@log,compress=zstd:3 "$P2" "$CHROOT_MNT/var/log"
mount "$P1" "$CHROOT_MNT/boot"

echo "[6/7] Installing isolated Hyprland profile & /boot inside VM..."
write_meta 6 "$COPY_EPOCH"
cp -a /boot/. "$CHROOT_MNT/boot/"

HOST_HOME="/home/$TARGET_USER"
VM_HOME="$CHROOT_MNT/home/$TARGET_USER"
mkdir -p "$VM_HOME/.config" "$VM_HOME/.local/bin" "$VM_HOME/.local/share/config-profiles" "$VM_HOME/.local/state"
if [[ -d "$HOST_HOME/.local/share/config-profiles/tymeconfig-v2" ]]; then
    cp -a "$HOST_HOME/.local/share/config-profiles/tymeconfig-v2" "$VM_HOME/.local/share/config-profiles/"
fi
if [[ -d "$HOST_HOME/.local/share/config-profiles/tymeconfigs/.config/fish" ]]; then
    mkdir -p "$VM_HOME/.local/share/config-profiles/tymeconfigs/.config"
    cp -a "$HOST_HOME/.local/share/config-profiles/tymeconfigs/.config/fish" "$VM_HOME/.local/share/config-profiles/tymeconfigs/.config/"
fi
for binf in tyme-config-switch tyme-palette tyme-v2-theme tyme-sfx-daemon tyme-sfx; do
    [[ -e "$HOST_HOME/.local/bin/$binf" ]] && cp -a "$HOST_HOME/.local/bin/$binf" "$VM_HOME/.local/bin/" || true
done
printf 'tymeconfig-v2\n' > "$VM_HOME/.local/state/tyme-config-profile"
[[ -f "$HOST_HOME/.local/state/tyme-theme-v2.json" ]] && cp -a "$HOST_HOME/.local/state/tyme-theme-v2.json" "$VM_HOME/.local/state/"
ln -sfn "/home/$TARGET_USER/.local/share/config-profiles/tymeconfig-v2/.config/hypr" "$VM_HOME/.config/hypr"
ln -sfn "/home/$TARGET_USER/.local/share/config-profiles/tymeconfig-v2/.config/tymeconfig" "$VM_HOME/.config/tymeconfig"
mkdir -p "$VM_HOME/.config/quickshell"
ln -sfn "/home/$TARGET_USER/.config/tymeconfig/quickshell" "$VM_HOME/.config/quickshell/tymeconfig"
[[ -d "$HOST_HOME/.config/kitty" ]] && cp -a "$HOST_HOME/.config/kitty" "$VM_HOME/.config/" || true
[[ -d "$VM_HOME/.local/share/config-profiles/tymeconfigs/.config/fish" ]] && ln -sfn "/home/$TARGET_USER/.local/share/config-profiles/tymeconfigs/.config/fish" "$VM_HOME/.config/fish" || true

# Ensure inner VM monitor works smoothly under QEMU DRM
if [[ -f "$VM_HOME/.local/share/config-profiles/tymeconfig-v2/.config/tymeconfig/conf/monitor.lua" ]]; then
    cat > "$VM_HOME/.local/share/config-profiles/tymeconfig-v2/.config/tymeconfig/conf/monitor.lua" <<'MON'
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})
MON
fi

HOST_UID="$(id -u "$TARGET_USER")"
HOST_GID="$(id -g "$TARGET_USER")"
chown -R "$HOST_UID:$HOST_GID" "$VM_HOME"
printf 'secret-hypr-vm\n' > "$CHROOT_MNT/etc/hostname"

# Patch VM fstab and boot UUIDs
if [[ -f "$CHROOT_MNT/etc/fstab" ]]; then
    sed -i "s|$HOST_ROOT_UUID|$NEW_ROOT_UUID|g" "$CHROOT_MNT/etc/fstab"
    [[ -n "$HOST_BOOT_UUID" ]] && sed -i "s|$HOST_BOOT_UUID|$NEW_BOOT_UUID|g" "$CHROOT_MNT/etc/fstab"
fi
for f in "$CHROOT_MNT/boot/loader/entries/"*.conf "$CHROOT_MNT/etc/kernel/cmdline"; do
    [[ -f "$f" ]] || continue
    sed -i "s|$HOST_ROOT_UUID|$NEW_ROOT_UUID|g" "$f"
done

echo "[7/7] Rebuilding VM initramfs with virtio + bochs/vmwgfx DRM..."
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
chroot "$CHROOT_MNT" /usr/bin/mkinitcpio -P

chown "$HOST_UID:$HOST_GID" "$IMG_FILE" "$LOG_FILE"
printf 'ok\n' > "$DONE_FILE"
chown "$HOST_UID:$HOST_GID" "$DONE_FILE"
echo "[DONE] Secret Hyprland VM ready!"
