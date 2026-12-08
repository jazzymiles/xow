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

For the prebuilt driver, extract the release archive and go straight to [Install on the TV](#install-on-the-tv). [Download v1.0.1](https://github.com/jazzymiles/xow/releases/download/v1.0.1/xow-android-tv-x86_64-v1.0.1.tar.gz)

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

The installer looks for `android/out/xow_dongle.bin` on the computer. If the file is missing, it uses `curl` to download the official Microsoft Windows Update driver package and extracts `FW_ACC_00U.bin` using `bsdtar` or `cabextract`. macOS includes `bsdtar`. On Linux, install one of these extractors before the first download. [Microsoft driver package](https://catalog.s.download.windowsupdate.com/c/msdownload/update/driver/drvs/2017/07/1cd6a87c-623f-4407-a52d-c31be49e925c_e19f60808bdcbfbd3c3df6be3e71ffc52e43261e.cab) · [Microsoft Terms of Use](https://www.microsoft.com/en-us/legal/terms-of-use)

The installer checks the extracted firmware against SHA-256 `48084d9fa53b9bb04358f3bb127b7495dc8f7bb0b3ca1437bd24ef2b6eabdf66` before caching it. Later installs verify and reuse that copy offline. To use your own copy, pass its path after the serial, for example `sh android/install.sh --reboot SERIAL /path/to/xow_dongle.bin`.

## Install on the TV

The target needs an authorized root ADB shell, KernelSU with its BusyBox, and `/dev/uinput`. The installer checks the root-install ext4 layout and inspects the active gzip/cpio initrd for the early-script hook. For the first installation, leave the receiver unplugged until the TV reboots.

Connect the TV to ADB on the computer. For wireless debugging with a known endpoint, run `adb connect HOST:PORT` first. From the extracted release directory (or your compiled checkout), run:

```sh
sh android/install.sh --reboot
```

With multiple devices, append the TV's serial from `adb devices -l`, for example `sh android/install.sh --reboot SERIAL`. Omit `--reboot` to restart the TV yourself. On a userdebug build, you can enable root debugging, run `adb -s SERIAL root` and reconnect. After the home screen appears, plug in the receiver and turn on the gamepad. For a new pairing use the pair button on both devices.

If the receiver was already running Wi-Fi firmware when you installed the module, shut the box down normally and disconnect power for 10 seconds before the first start. Some USB ports supply power through a warm reboot. This was needed once during driver recovery on the test box.

## Verify the result

Run the following after Android has started, setting `TV` to the serial from `adb devices -l`. Reconnect network ADB if necessary.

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
