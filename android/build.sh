#!/usr/bin/env bash
# Build the Android x86_64 executable using the NDK and a local libusb checkout.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/android/out"
ndk=${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to the Android NDK directory (tested with r28c)}
case "$(uname -s)" in
    Darwin) host=darwin-x86_64 ;;
    Linux)  host=linux-x86_64 ;;
    *) echo "Use a macOS or Linux NDK host." >&2; exit 1 ;;
esac
bin=$(cd "$ndk/toolchains/llvm/prebuilt/$host/bin" && pwd)
cc="$bin/x86_64-linux-android28-clang"
cxx="$bin/x86_64-linux-android28-clang++"

libusb=${LIBUSB_SRC:-"$out/libusb"}
revision=15a7ebb4d426c5ce196684347d2b7cafad862626
if [ ! -f "$libusb/android/config.h" ] || [ "$(git -C "$libusb" rev-parse HEAD)" != "$revision" ]; then
    echo "Set LIBUSB_SRC to a libusb v1.0.29 checkout ($revision)." >&2
    exit 1
fi
libusb=$(cd "$libusb" && pwd)

cd "$root"
mkdir -p "$out"
work=$(mktemp -d "$out/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/include/libusb-1.0" "$work/objects"
cp "$libusb/libusb/libusb.h" "$work/include/libusb-1.0/"

# Same Linux USBFS/netlink sources and Android config as libusb's android/jni/libusb.mk.
for source in core descriptor hotplug io sync strerror os/linux_usbfs os/events_posix os/threads_posix os/linux_netlink; do
    "$cc" -O2 -fPIC -pthread "-ffile-prefix-map=$libusb=libusb" \
        -I"$libusb/android" -I"$libusb/libusb" -I"$libusb/libusb/os" \
        -c "$libusb/libusb/$source.c" -o "$work/objects/${source##*/}.o"
done
"$bin/llvm-ar" rcs "$work/libusb.a" "$work"/objects/*.o

# XOW_VERSION=d335d60 reproduces the version string of the hardware-tested build.
version=${XOW_VERSION:-$(git rev-parse --short HEAD)}
"$cxx" -std=c++11 -Wall -Wpedantic -O3 -static-libstdc++ \
    -isystem "$work/include" "-DVERSION=\"$version\"" \
    '-DFIRMWARE="/data/adb/modules/tv_xbox_wireless/xow_dongle.bin"' \
    xow.cpp controller/*.cpp dongle/*.cpp utils/*.cpp "$work/libusb.a" -llog \
    -o "$work/xow"
"$bin/llvm-strip" -o "$work/xow.stripped" "$work/xow"
mv "$work/xow.stripped" "$out/xow"
printf 'Built %s\n' "$out/xow"
