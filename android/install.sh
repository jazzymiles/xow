#!/bin/sh
# Install the x86_64 BlissOS port on one explicitly selected ADB device.
set -eu

usage() {
    echo "Usage: sh android/install.sh [--reboot] [ADB_SERIAL [FIRMWARE_FILE [XOW_BINARY]]]"
    echo "With one ADB device connected, omit ADB_SERIAL. The target needs root ADB and KernelSU."
    echo "Missing default firmware is fetched from Microsoft and cached in android/out/xow_dongle.bin."
    echo "The default binary is android/out/xow. Use --reboot to reboot after installation."
}
die() { echo "$*" >&2; exit 1; }
reboot=no
case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    --reboot) reboot=yes; shift ;;
esac
[ "$#" -le 3 ] || { usage >&2; exit 2; }
case "${1:-}" in -*) usage >&2; exit 2 ;; esac
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
firmware=${2-"$here/out/xow_dongle.bin"}
xow=${3:-"$here/out/xow"}
expected=48084d9fa53b9bb04358f3bb127b7495dc8f7bb0b3ca1437bd24ef2b6eabdf66
[ -s "$xow" ] || die "Missing xow binary: $xow"
command -v adb >/dev/null || die "Install Android SDK Platform-Tools and put adb on PATH."
if [ "$#" -eq 0 ]; then
    serial=$(adb get-serialno) || die "Connect one authorized TV or pass an ADB serial from 'adb devices -l'."
    case "$serial" in ''|unknown) die "Cannot select a TV. Pass an ADB serial from 'adb devices -l'." ;; esac
else
    serial=$1
    [ -n "$serial" ] || die "An ADB serial is required."
fi

hash_file() {
    if command -v sha256sum >/dev/null; then sha256sum < "$1"; else shasum -a 256 < "$1"; fi
}
check_firmware() {
    digest=$(hash_file "$1")
    [ "${digest%% *}" = "$expected" ] || die "Firmware SHA-256 differs from the Microsoft image used by xow: $1"
}
download_firmware() (
    url='https://catalog.s.download.windowsupdate.com/c/msdownload/update/driver/drvs/2017/07/1cd6a87c-623f-4407-a52d-c31be49e925c_e19f60808bdcbfbd3c3df6be3e71ffc52e43261e.cab'
    command -v curl >/dev/null || die "Install curl to download the Microsoft receiver firmware."
    if command -v bsdtar >/dev/null; then extractor=bsdtar
    elif command -v cabextract >/dev/null; then extractor=cabextract
    else die "Install bsdtar (libarchive tools) or cabextract to extract the Microsoft receiver firmware."
    fi
    # Keep temporary files on the same filesystem so only verified, complete firmware becomes visible.
    mkdir -p "$here/out"
    work=$(mktemp -d "$here/out/.xow-firmware.XXXXXX")
    trap 'rm -rf "$work"' EXIT
    trap 'exit 1' HUP INT TERM
    echo "Downloading Xbox receiver firmware from Microsoft..."
    curl --disable --proto '=https' --proto-redir '=https' --fail --location --silent --show-error \
        --retry 2 --connect-timeout 15 --max-time 120 --output "$work/driver.cab" "$url"
    case "$extractor" in
        bsdtar) bsdtar -xOf "$work/driver.cab" FW_ACC_00U.bin > "$work/firmware" ;;
        cabextract) cabextract -p -F FW_ACC_00U.bin "$work/driver.cab" > "$work/firmware" ;;
    esac
    check_firmware "$work/firmware"
    mv -f "$work/firmware" "$firmware"
)

if [ "$#" -lt 2 ] && [ ! -e "$firmware" ] && [ ! -L "$firmware" ]; then
    download_firmware
fi
[ -f "$firmware" ] || die "Missing firmware file: $firmware"
check_firmware "$firmware"
digest=$(hash_file "$xow")
binary_sha=${digest%% *}
target() { adb -s "$serial" "$@"; }

[ "$(target shell -T id -u)" = 0 ] || die "Enable root ADB on the target, run adb -s SERIAL root and reconnect."
stage=$(target shell -T 'test -x /data/adb/ksu/bin/busybox && mktemp -d /data/adb/.xow-install.XXXXXX') ||
    die "KernelSU BusyBox and write access to /data/adb are required."
case "$stage" in /data/adb/.xow-install.??????) ;; *) die "Unexpected ADB staging directory." ;; esac
# Only this installer owns the directory returned by mktemp.
trap 'target shell -T rm -r "$stage" >/dev/null || echo "Staging directory remains on target: $stage" >&2' EXIT
trap 'exit 1' HUP INT TERM
target push "$here/module/module.prop" "$here/module/skip_mount" "$here/module/service.sh" \
    "$here/module/early-boot.sh" "$here/module/post-fs-data.sh" "$stage/"
target push "$xow" "$stage/xow"
target push "$firmware" "$stage/xow_dongle.bin"

target shell -T /data/adb/ksu/bin/busybox unshare -m /system/bin/sh -s "$stage" "$binary_sha" "$expected" <<'DEVICE'
set -eu
die() { echo "$*" >&2; exit 1; }
stage=$1
bb=/data/adb/ksu/bin/busybox
cd "$stage"
umask 077
printf '%s  xow\n%s  xow_dongle.bin\n' "$2" "$3" | "$bb" sha256sum -c -
[ "$(uname -m)" = x86_64 ] || die "This build requires Android x86_64."
[ -c /dev/uinput ] || die "The kernel must provide /dev/uinput."
"$bb" mount --make-rprivate /

id=tv_xbox_wireless
base=/data/adb/modules
module=$base/$id
updates=/data/adb/modules_update
pending=$updates/$id
alias_file="/system/lib/modules/$(uname -r)/modules.alias"
xbox_alias='alias usb:v045Ep02E6d*dc*dsc*dp*ic*isc*ip*in* mt76x2u'
link_target=../data/adb/modules/tv_xbox_wireless/early-boot.sh
[ -s "$alias_file" ] || die "Cannot find this kernel's text modules.alias."

# BlissOS bind-mounts the installation filesystem's boot directory at /boot.
number=$(awk '$4=="/boot" && $5=="/boot" {print $3; exit}' /proc/self/mountinfo)
[ -n "$number" ] || die "This layout has no BlissOS /boot bind mount."
device=/dev/block/$(basename "$(readlink -f "/sys/dev/block/$number")")
[ -b "$device" ] || die "Cannot resolve the boot filesystem block device."
mkdir disk
"$bb" mount -t ext4 -o rw,noatime "$device" "$stage/disk"
[ -f disk/fstab.android ] && [ -d disk/data/adb ] &&
    [ "$(stat -c '%d:%i' disk/data/adb)" = "$(stat -c '%d:%i' /data/adb)" ] ||
    die "The root-install ext4 layout with a shared data/adb directory is required."

slot=
for option in $(cat /proc/cmdline); do
    case "$option" in
        androidboot.slot_suffix=*) slot=${option#*=} ;;
        SRC=|SRC=/) ;;
        SRC=*) die "This installation uses a non-root SRC directory." ;;
    esac
done
case "$slot" in ''|_a|_b) ;; *) die "Unrecognized boot slot suffix." ;; esac
initrd="$stage/disk/initrd${slot}.img"
[ -f "$initrd" ] || die "Cannot locate the active BlissOS initrd."
mkdir inspect
# Extract only the startup script; never execute or modify the initrd.
(cd inspect && "$bb" gzip -dc "$initrd" 2>/dev/null | "$bb" cpio -i './init' 'init' 2>/dev/null) ||
    die "Cannot read the startup script from the gzip/cpio initrd."
[ -f inspect/init ] && grep -Fq '/mnt/"$SRC"/scripts/*' inspect/init &&
    grep -Eq '^[[:space:]]*post_detect[[:space:]]*$' inspect/init ||
    die "The active initrd does not have the tested scripts directory and post_detect hook."

link=disk/scripts/90-xbox-wireless
[ ! -L disk/scripts ] || die "The boot scripts directory is a symbolic link."
if [ -e "$link" ] || [ -L "$link" ]; then
    [ "$(readlink "$link")" = "$link_target" ] || die "Another boot script already occupies $link."
fi
if awk -v file="$alias_file" '$4=="/data/adb/modules/tv_xbox_wireless/modules.alias" && $5==file {found=1} END {exit !found}' /proc/self/mountinfo; then
    "$bb" umount "$alias_file"   # Inspect the underlying table in this private namespace.
fi

grep -Fxq "$xbox_alias" "$alias_file" ||
    die "The kernel has a different USB driver table; the tested mt76x2u alias for 045e:02e6 is missing."
mkdir candidate
grep -Fxv "$xbox_alias" "$alias_file" > candidate/modules.alias
[ -s candidate/modules.alias ] || die "Failed to prepare this kernel's module table."
files='module.prop skip_mount early-boot.sh post-fs-data.sh service.sh xow xow_dongle.bin'
for f in $files; do mv "$f" "candidate/$f"; done
chmod 700 candidate candidate/xow candidate/post-fs-data.sh candidate/service.sh
chmod 644 candidate/early-boot.sh candidate/modules.alias
chmod 600 candidate/module.prop candidate/skip_mount candidate/xow_dongle.bin
chown -R 0:0 candidate
chcon u:object_r:adb_data_file:s0 candidate candidate/*
chcon u:object_r:system_lib_file:s0 candidate/modules.alias

same_module() {
    for f in $files modules.alias; do "$bb" cmp -s "candidate/$f" "$1/$f" || return 1; done
}
[ ! -L "$module" ] && [ ! -L "$pending" ] || die "Unexpected module symlink."
dest=$module
if [ -e "$module" ]; then
    [ ! -e "$module/disable" ] && [ ! -e "$module/remove" ] || die "Resolve the module's disabled/removal state in KernelSU first."
    grep -Fxq 'id=tv_xbox_wireless' "$module/module.prop" || die "Module ID mismatch."
    if same_module "$module"; then dest=; else dest=$pending; fi
fi
if [ -e "$pending" ]; then
    [ -d "$module" ] && same_module "$pending" || die "A different KernelSU update is already pending."
    dest=
fi
[ -d "$base" ] || mkdir -m 755 "$base"
if [ "$dest" = "$pending" ] && [ ! -d "$updates" ]; then mkdir -m 700 "$updates"; fi
[ -d disk/scripts ] || mkdir -m 755 disk/scripts
[ -L "$link" ] || ln -s "$link_target" "$link"
if [ -n "$dest" ]; then "$bb" mv -T candidate "$dest"; fi
if [ -d "$pending" ]; then touch "$module/update"; fi
"$bb" cmp -s "$link" "$module/early-boot.sh" || die "Cannot verify the early boot link."
sync
echo "xow and its early boot hook are installed. Reboot to activate the module."
DEVICE

if [ "$reboot" = yes ]; then
    # A cleanup via EXIT would lose its ADB connection after reboot.
    target shell -T rm -r "$stage"
    trap - EXIT
    echo "Rebooting $serial to activate xow."
    target reboot
fi
