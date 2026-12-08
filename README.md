# Xbox Wireless Adapter on Android TV

**[Download the prebuilt xow driver and ADB installer (v1.0.1)](https://github.com/jazzymiles/xow/releases/download/v1.0.1/xow-android-tv-x86_64-v1.0.1.tar.gz)** · [Release notes](https://github.com/jazzymiles/xow/releases/tag/v1.0.1)

Extract the archive on macOS or Linux. Connect your rooted Android TV x86_64 box over ADB, open a terminal in the extracted folder and run this one command. The target needs KernelSU and a supported BlissOS boot layout.

```sh
sh android/install.sh --reboot
```

The installer uses the firmware in `android/out/xow_dongle.bin` if present. Otherwise it downloads the receiver firmware from Microsoft, extracts it and checks its SHA-256. It installs xow over ADB and reboots the selected TV on success. For the first download, the computer needs `curl` and either `bsdtar` or `cabextract`. With multiple ADB devices, append the TV’s serial from `adb devices -l`. [English guide](android/README.md#install-on-the-tv) · [Инструкция на русском](android/README.ru.md)

## How the Android TV fix works

This update to xow lets a paired Xbox One controller reconnect after reboot with the Microsoft USB receiver (`045e:02e6`) left in the Android TV box.

**What went wrong.** During boot, the kernel matched the receiver to the `mt76x2u` Wi-Fi driver. The adapter appeared as `wlan1` and had already loaded Wi-Fi firmware by the time xow started. An earlier startup script could also disconnect a working controller by unbinding its USB interface every five seconds.

**How the fix works.** A BlissOS boot script filters the one `modules.alias` entry that matches this receiver before Android discovers devices. Other Wi-Fi adapters keep their driver entries. On Android, xow checks the active USB configuration and uses libusb to claim interface 0. A KernelSU service starts one instance of xow and waits for it to exit before trying again, so it leaves an active connection alone.

**Tested on hardware.** Lenovo ThinkCentre M710q (Intel x86_64), Android TV 14 with a BlissOS-style boot layout, kernel `6.18.18-zenith+`, KernelSU, and an Xbox One Wireless Controller (product `02d1`). After a normal reboot, Android registered the paired controller about 14 seconds into startup. With the receiver in the same USB port, `adb shell getevent` recorded button presses and releases, stick movement and trigger input.

**Installing or updating.** The guides cover the Android NDK build, Microsoft firmware, ADB installation and verification. After updating the TV's kernel, rerun the installer to regenerate the driver table for that kernel, then reboot. [English guide](android/README.md) · [Инструкция на русском](android/README.ru.md)

## Original xow project for Linux

This fork is based on [medusalix/xow at `d335d60`](https://github.com/medusalix/xow/tree/d335d6024f8380f52767a7de67727d9b2f867871). The original project's badges, screenshots and Linux installation guide follow.

<p align="center">
    <img src="assets/logo.png" alt="Logo">
</p>

<p align="center">
    <a href="https://github.com/medusalix/xow/actions">
        <img src="https://img.shields.io/github/workflow/status/medusalix/xow/Continuous%20Integration" alt="Build Badge">
    </a>
    <a href="https://github.com/medusalix/xow/releases/latest">
        <img src="https://img.shields.io/github/v/release/medusalix/xow" alt="Release Badge">
    </a>
    <a href="https://discord.gg/FDQxwWk">
        <img src="https://img.shields.io/discord/733964971842732042" alt="Discord Badge">
    </a>
</p>

<p align="center">
  <img src="assets/screenshot.png" alt="Screenshot">
</p>

## Upstream maintenance status

Upgrading to [xone](https://github.com/medusalix/xone) is *highly recommended*!

## About

xow is a Linux user mode driver for the Xbox One wireless dongle.
It communicates with the dongle via `libusb` and provides joystick input through the `uinput` kernel module.
The input mapping is based on existing kernel drivers like [xpad](https://github.com/paroj/xpad).

## Supported devices

xow supports both versions of the wireless dongle (slim and bulky one) and the Surface Book 2's built-in adapter.
The following Xbox One controllers are currently compatible with the driver:

| Model number | Year | Additional information    | Status       |
|--------------|------|---------------------------|--------------|
| 1537         | 2013 | Original controller       | **Working**  |
| 1697         | 2015 | Audio jack                | **Working**  |
| 1698         | 2015 | Elite controller          | **Working**  |
| 1708         | 2016 | Bluetooth connectivity    | **Working**  |
| 1797         | 2019 | Elite controller series 2 | **Working**  |
| 1914         | 2020 | Share button and USB-C    | **Untested** |

## Releases

### Linux distributions

[![Packaging status](https://repology.org/badge/vertical-allrepos/xow.svg)](https://repology.org/project/xow/versions)

- [RPM packaging instructions](https://gitlab.com/yajoman/xow-rpm) (for distributions like Fedora)

### Third-party hardware

- EmuELEC (starting with [version 3.3](https://github.com/EmuELEC/EmuELEC/releases/tag/v3.3))
- Steam Link (starting with [build 747](https://steamcommunity.com/app/353380/discussions/0/1735510154204276395))

Feel free to package xow for any Linux distribution or hardware you like.
Any issues regarding the packaging should be reported to the respective maintainers.

## Installation

### Prerequisites

- Linux (kernel 4.5 or newer)
- curl (for proprietary driver download)
- cabextract (for firmware extraction)
- libusb (libusb-1.0-0-dev for Debian)
- systemd (version 232 or newer)

### Guide

1. Clone the repository:

```
git clone https://github.com/medusalix/xow
```

2. Build and install xow:

```
cd xow
make BUILD=RELEASE
sudo make install
```

**NOTE:** Please use `BUILD=DEBUG` when asked for your debug logs.

3. Download the firmware for the wireless dongle:

```
sudo xow-get-firmware.sh
```

**NOTE:** The `--skip-disclaimer` flag might be useful for scripting purposes.

4. Enable and start the `systemd` service (runs xow at boot time):

```
sudo systemctl enable xow
sudo systemctl start xow
```

**NOTE:** Running xow manually is **strongly discouraged**. A reboot might be required for xow to work correctly.

### Updating

Make sure to completely uninstall xow before updating:

```
sudo systemctl stop xow
sudo systemctl disable xow
sudo make uninstall
```

## Interoperability

You can enable the dongle's pairing mode by sending the `SIGUSR1` signal to xow:

```
sudo systemctl kill -s SIGUSR1 xow
```

**NOTE:** Signals are only handled *after* a dongle has been plugged in. The default behavior for `SIGUSR1` is to terminate the process.

## Troubleshooting

### Error messages

- `InputException`: No such file or directory
    - The `/dev/uinput` device has to be available. The `uinput` kernel module needs to be loaded.
- `InputException`: Permission denied
    - The permissions for `/dev/uinput` have to allow read and write access. The `udev` rules need to be installed and any conflicts with existing rules have to be resolved.
- `Mt76Exception`: Failed to load firmware
    - Another driver might have already loaded the dongle's firmware. The dongle needs to be unplugged to reset its internal memory, followed by a restart of xow's `systemd` service.
- `LIBUSB_ERROR_TIMEOUT`
    - See the [USB incompatibilities](#usb-incompatibilities) section.
- `LIBUSB_ERROR_BUSY` or `LIBUSB_ERROR_NO_DEVICE`
    - Only a single program can communicate with the dongle at once. Any existing drivers that might interfere with xow need to be disabled. This includes running multiple instances of xow.
- `LIBUSB_ERROR_ACCESS`
    - The permissions for the dongle's USB device have to be set correctly. This is also handled by the `udev` rules.

Using an outdated version of `libusb` can cause various issues. Make sure to update `libusb` to the latest version.

### Pairing problems

The controller only remembers the *last* device it was connected to. It will not automatically establish a connection to the dongle if it was previously plugged into a USB port or paired via bluetooth, even if the same computer was used.

### Configuration issues

- Certain games do not detect wireless controllers
    - Enable the *compatibility mode* in the service configuration, reload the `systemd` daemon and restart the service.
    Controllers connected to the dongle will appear as Xbox 360 controllers.
- Buttons/triggers/sticks are mapped incorrectly
    - Try the options listed on [this page](https://wiki.archlinux.org/index.php/Gamepad#Setting_up_deadzones_and_calibration) to remap your inputs.
- Input from the sticks is jumping around
    - Try the options listed on [this page](https://wiki.archlinux.org/index.php/Gamepad#Setting_up_deadzones_and_calibration) to set your deadzones.

### USB incompatibilities

Some USB controllers are known to cause issues with xow. Plugging your dongle into a USB port that uses an `ASMedia` controller will lead to problems. Most `Intel` USB controllers work well with xow.
Power management issues can arise when using a USB 3 controller. These can lead to timeouts of the USB communication. The use of a USB hub can mitigate these problems.

### Other problems

In case of any other problems, please open an issue with all the relevant details (dongle version, controller version, logs, captures, etc.).

**NOTE:** Please refrain from creating issues concerning input remapping, deadzones or game compatibility as these topics are outside the scope of this project.

## How it works

The dongle's wireless chip (MT76xx) handles the WLAN connection with individual controllers.
The packet format follows Microsoft's undisclosed GIP (Game Input Protocol) specification.
Most of the reverse engineering was done by capturing the communication between the dongle and a Windows PC using [`Wireshark`](https://www.wireshark.org).
As no datasheets for this chip are publicly available, I have used datasheets of similar wireless radios for assistance.
Special thanks to the authors of OpenWrt's [`mt76`](https://github.com/openwrt/mt76) kernel driver.
It would have been impossible for me to create this driver without `mt76`'s source code.
If anyone has a greater understanding of the GIP or the weird quirks I had to add to make the driver work, please contact me.

## License

xow is released under the [GNU General Public License, Version 2](LICENSE).

```
Copyright (C) 2019 Medusalix

This program is free software; you can redistribute it and/or
modify it under the terms of the GNU General Public License
as published by the Free Software Foundation; either version 2
of the License, or (at your option) any later version.
```
