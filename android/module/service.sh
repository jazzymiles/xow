#!/system/bin/sh
module_dir=/data/adb/modules/tv_xbox_wireless
umask 077
if [ "$1" != "--watch" ]; then
    nohup /data/adb/ksu/bin/busybox flock -n "$module_dir/service.lock" /system/bin/sh "$module_dir/service.sh" --watch </dev/null >/dev/null 2>&1 &
    exit 0
fi

receiver_ready() {
    for device in /sys/bus/usb/devices/*; do
        [ -r "$device/idVendor" ] || continue
        read -r vendor < "$device/idVendor" || continue
        [ "$vendor" = 045e ] || continue
        read -r product < "$device/idProduct" || continue
        [ "$product" = 02e6 ] || continue
        iface="${device}:1.0"
        [ -d "$iface" ] || continue
        if [ -L "$iface/driver" ]; then
            driver=$(readlink "$iface/driver")
            [ "${driver##*/}" = mt76x2u ] || continue
        fi
        read -r devnum < "$device/devnum" || continue
        plug="$device/$devnum"
        [ "$plug" != "$failed_plug" ] || continue
        return 0
    done
    return 1
}

failed_plug=""
while [ -d "$module_dir" ] && [ ! -e "$module_dir/disable" ] && [ ! -e "$module_dir/remove" ]; do
    if [ -c /dev/uinput ] && receiver_ready; then
        [ ! -f "$module_dir/xow.log" ] || mv -f "$module_dir/xow.log" "$module_dir/xow.previous.log"
        (ulimit -c 0; ulimit -f 2048; exec "$module_dir/xow") > "$module_dir/xow.log" 2>&1
        if grep -Fq 'Firmware reset timed out' "$module_dir/xow.log"; then
            # The receiver must lose power to discard previously loaded Wi-Fi firmware.
            failed_plug="$plug"
            if [ "$(basename "$(readlink "$iface/driver")")" = mt76x2u ]; then
                echo "${iface##*/}" > "$iface/driver/unbind"
            fi
            set -- /sys/bus/usb/drivers/mt76x2u/*:*
            if [ -d /sys/module/mt76x2u ] && [ ! -e "$1" ]; then
                rmmod mt76x2u
            fi
        fi
    fi
    sleep 5
done
