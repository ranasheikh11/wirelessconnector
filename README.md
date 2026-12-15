# WirelessConnect

See your Android phone on your Mac, Windows or Linux computer, control it with the mouse and keyboard, take screenshots and move files. Over Wi-Fi or USB.

**Website and troubleshooting guide:** https://ranasheikh11.github.io/wirelessconnector/

## Download

Latest release: https://github.com/ranasheikh11/wirelessconnector/releases/latest

| System | File |
|---|---|
| macOS (Apple silicon and Intel) | `WirelessConnect-macOS.dmg` |
| Windows 10+ (64-bit) | `WirelessConnect-Windows.zip` |
| Linux (x86_64, GTK 3) | `WirelessConnect-Linux.tar.gz` |

Each release also has `SHA256SUMS.txt`.

macOS one-line install (checks the checksum for you):

```bash
curl -fsSL https://raw.githubusercontent.com/ranasheikh11/wirelessconnector/main/install.sh | bash
```

On first launch the app offers to download scrcpy and adb (about 10 to 18 MB) from scrcpy's official release. It asks first and verifies a pinned SHA-256 before using the file.

## Connect a phone

1. On the phone: Settings, About phone, tap **Build number** 7 times. Then Developer options, **Wireless debugging** on.
2. In the app press **Add device**, choose **Pair device with QR code** on the phone and scan.
3. Or plug in a USB cable and tap **Allow** on the phone.

If Wi-Fi pairing does nothing, your router may be isolating Wi-Fi devices. Use a USB cable or the phone's hotspot. More in the [troubleshooting guide](https://ranasheikh11.github.io/wirelessconnector/#help).

## Privacy

No accounts, no analytics. The only network request the app makes is the optional scrcpy download. The activity log stays in memory and on your computer until you copy or save it.

## Build from source

```bash
flutter pub get
flutter run -d macos     # or windows, linux
flutter test
```

Releases are built by GitHub Actions: push a tag such as `v1.1.0` and `.github/workflows/release.yml` builds all three apps and publishes them. The website in `web/` is deployed by `deploy-pages.yml` (enable Pages with source "GitHub Actions" in the repository settings).
