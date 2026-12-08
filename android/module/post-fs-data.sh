#!/system/bin/sh
# Leave the Xbox receiver for xow while keeping the Wi-Fi driver's other USB IDs.
module_dir=/data/adb/modules/tv_xbox_wireless
alias_file="/system/lib/modules/$(uname -r)/modules.alias"
xbox_alias='alias usb:v045Ep02E6d*dc*dsc*dp*ic*isc*ip*in* mt76x2u'
[ -f "$alias_file" ] && grep -Fxq "$xbox_alias" "$alias_file" || exit 0
umask 077
filtered="$module_dir/modules.alias"
grep -Fxv "$xbox_alias" "$alias_file" > "$filtered.new" || exit 1
chcon u:object_r:system_lib_file:s0 "$filtered.new" || exit 1
chmod 644 "$filtered.new" && mv "$filtered.new" "$filtered" && mount -o bind "$filtered" "$alias_file"
