# BlissOS sources this file in initrd and calls post_detect after mounting Android.
if [ -z "$RCVRY" ] && [ -z "$INSTALL" ] && ! type post_detect >/dev/null 2>&1; then
    post_detect() (
        echo '<6>xbox-wireless: checking early USB driver table' > /dev/kmsg
        module_dir=/android/data/adb/modules/tv_xbox_wireless
        target="/android/system/lib/modules/$(uname -r)/modules.alias"
        xbox_alias='alias usb:v045Ep02E6d*dc*dsc*dp*ic*isc*ip*in* mt76x2u'
        [ -d "$module_dir" ] && [ ! -e "$module_dir/disable" ] && [ ! -e "$module_dir/remove" ] || return 0
        [ -s "$target" ] && [ -s "$module_dir/modules.alias" ] || return 0
        # Apply the prepared file only if this kernel's table differs by exactly the Xbox alias.
        grep -Fxq "$xbox_alias" "$target" || return 0
        grep -Fxv "$xbox_alias" "$target" | /android/data/adb/ksu/bin/busybox cmp -s - "$module_dir/modules.alias" || return 0
        if mount --bind "$module_dir/modules.alias" "$target"; then
            echo '<6>xbox-wireless: reserved 045e:02e6 before Android coldboot' > /dev/kmsg
        fi
        return 0
    )
fi
