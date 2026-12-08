# Xbox Wireless Adapter on Android TV

An Android NDK build of xow and a KernelSU module for the original Microsoft Xbox Wireless Adapter, USB ID `045e:02e6`. The module starts xow when the receiver is present. Previously paired controllers can reconnect after a reboot with the receiver still plugged in. [Русский](README.ru.md)

## Tested configuration

| Component | Hardware or software |
| --- | --- |
| Host | Lenovo ThinkCentre M710q, Intel x86_64 |
| OS | Android TV 14, BlissOS-style Android-x86 installation, Linux `6.18.18-zenith+`, KernelSU |
| USB receiver | Microsoft `045e:02e6`, one Xbox receiver connected |
| Gamepad | Xbox One Wireless Controller, reported by xow as product `02d1` |
| Build | Android NDK r28c (28.2.13676358), API 28 target, libusb v1.0.29 |

On the test box Android registered the gamepad about 14 seconds after an ordinary reboot. The USB receiver stayed in the same port. Button presses and releases, stick movement and trigger events were observed with `getevent`. The steps below target this boot layout. Compatibility with other Android firmware, ARM boxes and the slim receiver is unverified.

## Build on macOS or Linux x86_64

Install Git, the Android NDK r28c and Android SDK Platform-Tools. On macOS, the NDK uses its `darwin-x86_64` toolchain directory even on Apple Silicon. Set `ANDROID_NDK_HOME` to the NDK installation. Run these commands on the build computer.

```sh
git clone https://github.com/jazzymiles/xow.git
cd xow
mkdir -p android/out
git clone --branch v1.0.29 --depth 1 https://github.com/libusb/libusb.git android/out/libusb
export ANDROID_NDK_HOME="/path/to/ndk/28.2.13676358"
XOW_VERSION=d335d60 bash android/build.sh
```

The output is `android/out/xow`. The script pins libusb to commit `15a7ebb4d426c5ce196684347d2b7cafad862626`. With the above version string, the r28c build on macOS produced the same ELF file as the hardware-tested driver, SHA-256 `593de9397e3e5cecd754ed676ee42cd1e51557b76fc650742aac29a633e35e4f`. Omit `XOW_VERSION` when developing to identify your own commit in the log.

## Get the receiver firmware

The receiver runs Microsoft's `FW_ACC_00U.bin`. Obtain it from the official Windows Update driver package. The package is subject to Microsoft's terms. [Microsoft Terms of Use](https://www.microsoft.com/en-us/legal/terms-of-use)

```sh
curl -fL 'https://catalog.s.download.windowsupdate.com/c/msdownload/update/driver/drvs/2017/07/1cd6a87c-623f-4407-a52d-c31be49e925c_e19f60808bdcbfbd3c3df6be3e71ffc52e43261e.cab' -o android/out/driver.cab
bsdtar -xOf android/out/driver.cab FW_ACC_00U.bin > android/out/xow_dongle.bin
```

macOS provides `bsdtar`. On Linux, install the libarchive tools or use `cabextract -p -F FW_ACC_00U.bin android/out/driver.cab > android/out/xow_dongle.bin`. The installer verifies the firmware SHA-256, `48084d9fa53b9bb04358f3bb127b7495dc8f7bb0b3ca1437bd24ef2b6eabdf66`. Keep this proprietary file in the local build directory.

## Install on the TV

The target needs an authorized root ADB shell, KernelSU with its BusyBox, and `/dev/uinput`. The installer checks the root-install ext4 layout and inspects the active gzip/cpio initrd for the early-script hook. If starting with a fresh installation, leave the receiver unplugged until the first reboot completes.

```sh
adb devices -l
TV='replace-with-the-serial-from-adb-devices'
adb -s "$TV" shell id -u
sh android/install.sh "$TV" android/out/xow_dongle.bin
adb -s "$TV" reboot
```

For network ADB, run `adb connect HOST:PORT` first. The `id -u` check should print `0`. On a userdebug build, enable root debugging, run `adb -s "$TV" root` and reconnect. Wait for the home screen after reboot, then plug in the receiver and turn on the gamepad. For a new pairing use the pair button on the receiver and the pair button on the controller.

If the receiver was already running Wi-Fi firmware when you installed the module, shut the box down normally and disconnect power for 10 seconds before the first start. Some USB ports supply power through a warm reboot. This was needed once during driver recovery on the test box.

## Verify the result

Run the following after Android has started. Reconnect network ADB if necessary.

```sh
adb -s "$TV" shell 'dmesg | grep -F "reserved 045e:02e6 before Android coldboot"'
adb -s "$TV" shell 'pidof xow; tail -12 /data/adb/modules/tv_xbox_wireless/xow.log'
adb -s "$TV" shell 'grep -F "Xbox One Wireless Controller" /proc/bus/input/devices'
adb -s "$TV" shell getevent -pl
```

The kernel message confirms the early hook ran. Look for `Dongle initialized` and `Controller '1' connected` in the xow log. From the `getevent` listing, find the controller's current event number and run `adb -s "$TV" shell getevent -lt /dev/input/eventN`, substituting that number. Press and release a button to see `EV_KEY` events. Use Ctrl-C to finish.

## What changed

- **USB claim.** On Android, xow reads the active USB configuration after reset. It sets configuration 1 only when needed and enables libusb's automatic driver handoff before claiming interface 0. The regular Linux build uses the upstream USB initialization path.
- **Runtime dependencies.** The Android executable links libusb and the C++ runtime statically. Its dynamic dependencies are Android system libraries. A previous Termux build failed to start when it could not find `libusb-1.0.so`.
- **Wi-Fi driver at boot.** The stock kernel matched the receiver to `mt76x2u` and loaded Wi-Fi firmware before the late KernelSU service ran. The installer generates a table for the installed kernel by excluding just the receiver's exact alias and places a symlink at `scripts/90-xbox-wireless` on the installation filesystem. At `post_detect`, the early hook compares the prepared table with the current kernel's table and bind-mounts it before Android starts driver discovery. The system image and initrd are read-only during this operation. The test box's built-in Wi-Fi uses `iwlwifi`. If a separate adapter has already loaded `mt76x2u`, alias filtering alone cannot prevent that loaded driver from probing the receiver.
- **Service lifetime.** A lock keeps one xow supervisor running. It waits while xow owns the device and resumes discovery when xow exits. An earlier local worker tried to unbind the active USB driver every five seconds, which could interrupt an established gamepad connection.

If the early marker is missing, check whether another early script defines `post_detect`. This module yields to an existing definition. After a kernel upgrade, rerun the installer to regenerate the alias table. If the log reports `Firmware reset timed out`, cold-start the receiver as described above.

## Remove

Disable or remove **Xbox Wireless Adapter for Android TV** in KernelSU, then reboot. The early hook honors KernelSU's disable/remove flags. After removal the boot loader skips the dangling link. The original kernel alias table is visible again on boot.
