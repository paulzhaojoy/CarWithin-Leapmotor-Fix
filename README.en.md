# CarWithin · Leapmotor Edition

[简体中文](README.md) · **English**

**iPhone → built-in Leapmotor CarLink** · iOS 16+ · Community edition

This repository continues [Ztsdut/CarWithin-Leapmotor-Edition](https://github.com/Ztsdut/CarWithin-Leapmotor-Edition) ([website and guide](https://ztsdut.github.io/CarWithin-Leapmotor-Edition/)), an independent fork of [CarWithin for iOS 1.3.0](https://github.com/xmz28/CarWithin/tree/v1.3.0). It sends the iPhone’s local CarPlay display to the vehicle over CarLink. Audio uses Bluetooth. Only the **Leapmotor A10** has been tested in a vehicle. Other Leapmotor models remain unverified. This project is unaffiliated with Leapmotor, Apple and Xiaomi.

[Download unsigned IPA](https://github.com/paulzhaojoy/CarWithin-Leapmotor-Fix/releases/latest) · [Fork website](https://paulzhaojoy.github.io/CarWithin-Leapmotor-Fix/) · [Build instructions](SOURCE-BUILD.md) · [Upstream website](https://ztsdut.github.io/CarWithin-Leapmotor-Edition/) · [GitHub Actions](https://github.com/paulzhaojoy/CarWithin-Leapmotor-Fix/actions/workflows/build-unsigned-ipa.yml) · [License](LICENSE)

> **Before installing**　Sign the public IPA yourself. The source repository stores no MFi certificates or private keys; the unsigned builds from this repository bundle the MFi accessory identity carried by the upstream v0.0.2 release (see below). Local CarPlay also requires a valid MFi accessory identity that you are authorized to use. App signing and accessory authentication are separate steps, and distributing or using a build that contains an identity requires the corresponding authorization.

## v0.0.5 · Wi-Fi handoff: confirm the phone joined the vehicle hotspot

Fixes the case seen in the field log where, after the hotspot parameters arrived, the phone never joined the vehicle hotspot, tapping confirm waited 15 seconds and timed out reading the address, and the head unit dropped Bluetooth right after. The old flow could not tell whether the phone had actually changed networks: tapping "确认已加入本页 Wi-Fi 并继续" while still on the previous Wi-Fi waited the full 15 seconds, and the head unit usually keeps Bluetooth only about 20 seconds after handing over the hotspot, so the link was gone by the time the phone came back.

- New `CarLinkWiFiJoinPolicy`: records the phone's Wi-Fi IPv4 when the network parameters arrive; when the app returns to the foreground, a different IPv4 (or the first IPv4) means the phone joined the vehicle hotspot and the app reads the address and continues automatically without another tap. It only compares IPv4, without reading the SSID or needing Wi-Fi permission.
- Tapping confirm now classifies first: already on a new network continues; no Wi-Fi at all shows a direct prompt to join the hotspot in Settings instead of waiting 15 seconds; still on the previous Wi-Fi shows a dialog to verify, with "仍然继续" (continue anyway) or "去加入" (go join).
- The copy-password message, background/foreground transitions and step 2 footer now all describe the roughly 20-second window, opening Settings → Wi-Fi beforehand, and automatic continuation on return.
- The system hotspot-join API is still not called automatically: unsigned or self-signed installs lack the entitlement and the call would not be reliable; joining the vehicle hotspot stays a manual step in Settings.

How to do it: when the head unit's CarLink page shows the hotspot name and code, open "Settings → Wi-Fi" first and leave it in the background, tap "复制连接密码" in the app, select the hotspot in Settings, paste the password and join, then return to CarWithin and it continues automatically. If Bluetooth still drops, follow the v0.0.3 steps to ignore the device, reopen the head unit CarLink page and try again.

## v0.0.4 · Bundled MFi identity in builds

Fixes a self-built IPA that shows "需要导入 MFi 身份" after launch and "请检查车机组件和本机身份配置。" when tapping "蓝牙搜索并连接车机". The unsigned IPA contained no `certificate.p7b`, `leaf.cer` or `private.x963`, so `identity` stayed `nil` and `openVehicleSetup()` refused to continue.

- New `Tools/stage_mfi_identity.sh`: when `App/BundledIdentity/` is empty, it fetches those three files from the upstream `Ztsdut/CarWithin-Leapmotor-Edition` `v0.0.2` release IPA (`CarWithin-Leapmotor-Edition-v0.0.2-MFi-local-unsigned.ipa`), verifies each SHA-256 and copies them into `App/BundledIdentity/`. Existing complete files are used as-is and never overwritten.
- `Tools/generate_project.py` adds `App/BundledIdentity/*` to Copy Bundle Resources (copied to the app root) and fails on an incomplete identity set.
- Both `codemagic.yaml` and the GitHub Actions workflow run a "Stage MFi identity" step before compiling and assert the three files exist in the built app.
- At launch the app still checks the Keychain first and then `AccessoryIdentityStore.loadFromBundle()`, showing "可以开始连接" once an identity loads. Importing your own identity via `Documents/IdentityImport` or `--import-mfi-identity` still works.

Following the upstream convention, identity files are not committed to Git (`.gitignore` ignores `App/BundledIdentity/` and the related extensions); they are injected only during the build.

## v0.0.3 · Handling BLE link failures (CBError 14 / 15)

Fixes the "BLE 连接失败" error reported on Leapmotor A10 after entering the pairing code in step 3. When the BLE link fails with `CBError 15` (encryption timed out), the app now retries the same head unit automatically within the same tap (up to 2 retries, reusing the same request without rescanning). When it fails with `CBError 14` (the head unit removed the pairing information) or retries are exhausted, the status line names the error code and a dialog lists the recovery steps (ignore the device in iPhone Settings, remove the phone from the vehicle's Bluetooth list, reopen CarLink and scan again).

If it still fails, open iPhone **Settings → Bluetooth**, tap ⓘ next to the head unit (usually `Leapmotor_BT`) and choose **Ignore This Device**, delete the phone from the vehicle's Bluetooth list, re-pair the audio Bluetooth, reopen the ICCOA CarLink page and scan again. Logs still contain only error domains and codes.

## v0.0.2 · MFi accessory identity provenance

The authorized local build uses the accessory identity bundled with the CarWithin iOS 1.3.0 release. The [upstream build notes](https://github.com/xmz28/CarWithin/blob/v1.3.0/SOURCE-BUILD.md) trace those resources to the 1.0.10 release. This attribution does not imply endorsement by Apple or Leapmotor.

The app checks the device Keychain for a valid identity before loading the bundled identity. The source repository contains no accessory identity; since v0.0.4 the Codemagic and GitHub Actions workflows fetch it from the upstream v0.0.2 release IPA, verify its hashes and embed it in the app, so their artifacts do bundle it. iOS app signing and MFi authentication are separate.

## Connect an A10

Park before setup. Pair the iPhone with the vehicle for Bluetooth media and check that music plays through the car speakers.

1. Select **CarLink (experimental)** in CarWithin. Under CarPlay, turn off **Map only on secondary display** (副屏纯地图) to see the full CarPlay interface.
2. Open **Settings → Output settings → Factory head unit (experimental)**. Choose the Leapmotor resolution and frame rate. For the first connection, try **1280×600 at 30 FPS**.
3. Select **Scan and connect via Bluetooth**. Follow the prompts to request the hotspot, join the vehicle Wi-Fi and complete pairing. The head unit displays **Xiaomi 14**, the compatibility name sent by this build. The head unit usually keeps Bluetooth only about 20 seconds after handing over the hotspot: leave **Settings → Wi-Fi** open in the background first, tap **复制连接密码**, join the hotspot in Settings and return to the app, which continues automatically (see v0.0.5).
4. Keep the iPhone unlocked and CarWithin in the foreground. Accept any CarPlay prompts. If the local control connection does not start, the app retries with the current hotspot parameters.
5. Open CarWithin in the vehicle’s app center. For audio, select the car in iPhone Control Center and Bluetooth music on the head unit.

## Display settings

The tested A10 reported a 2560×1200 projection area. Stop projection before changing either setting. Reconnect to apply.

| Mode | Resolution | When to use it |
| --- | --- | --- |
| Compatibility | 1280×600 | 32:15. Try this if the screen is blank or video stutters. |
| HD | 1920×900 | Default resolution, 32:15. |
| Native (experimental) | 2560×1200 | Matches the reported projection area. Highest decoding load. |
| Standard | 1280×640 | Alternative 2:1 aspect ratio. |

**30 FPS is the default.** The 60 FPS option is experimental. HD, native and 60 FPS exceed the test vehicle’s advertised H.264 Level 3.1. Connection, main-screen projection and Bluetooth audio have worked on the A10. The full set of profiles has yet to be verified in a vehicle. Logged transmit FPS does not measure the panel refresh rate.

## Feedback

Include the head unit software version, iOS version, resolution, frame rate and relevant redacted errors. Keep raw logs, pairing codes, hotspot passwords, device identifiers, location, certificates and keys private. In-app support and update links still refer to upstream CarWithin. Use this repository for Leapmotor Edition releases.

## Credits and license

Ztsdut published the source edition on 2026-12-29, starting at 0.0.1 (build 1). This repository is based on source v0.0.2. Changes cover BLE handoff, CarLink work modes, landscape display bounds, local CarPlay retries, video profiles and diagnostics.

Thanks to [xmz28/CarWithin](https://github.com/xmz28/CarWithin), tds-car-kit, [OpenXPlay-Stream](https://github.com/OpenXPlay/OpenXPlay-Stream) and [CarBridge](https://github.com/karllee830/CarBridge). CarBridge informed the protocol fields and window handling. The combined program is distributed under **AGPL-3.0-only**. Third-party components retain their own notices and licenses. See [LICENSE](LICENSE), [third-party notices](THIRD_PARTY_NOTICES.txt) and the [upstream README](https://github.com/xmz28/CarWithin/blob/v1.3.0/README.en.md).
