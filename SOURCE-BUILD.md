# 零跑专属 v0.0.3 · 源码构建

上游基线为 [CarWithin 1.3.0](https://github.com/xmz28/CarWithin/commit/5790f89c7afc321348d4b8f7f4501937c47c9b1f)。本仓库保留 iOS 工程及依赖，未包含 Android 工程。

## GitHub Actions

Fork 后启用 Actions，打开 **CarWithin 零跑专属 v0.0.3 · Unsigned IPA**，选择 **Run workflow → main**。仅向 `main` 分支推送会自动构建，发布标签不会重复触发。成功后下载 Artifacts 中的 `CarWithin-Leapmotor-Edition-v0.0.3-unsigned`，解压外层 ZIP，得到未签名 IPA。

## Codemagic

仓库根目录的 `codemagic.yaml` 提供 `ios-unsigned-ipa` 工作流（`mac_mini_m2`、Xcode latest）：自动安装 Rust iOS 目标与 FFmpeg，构建两条 CarLink 原生库，运行 `swift test --filter CarLink` 与 cargo 测试，生成 Xcode 工程并编译未签名 Release，产物为 `dist/CarWithin-Leapmotor-Edition-v0.0.3-unsigned.ipa`。在 Codemagic 中用 GitHub 账号连接 `paulzhaojoy/CarWithin-Leapmotor-Fix` 后即可手动开始构建，无需在仓库内保存任何签名证书或密钥。GitHub Actions 队列拥堵时可作为备选通道。

## 本地构建

使用安装了 Xcode、Python 3、Rustup 和带 libx264 的 FFmpeg 的 macOS。脚本会下载固定版本的 OpenXPlay-Stream 和 Cargo 依赖。完整测试、打包和校验步骤以[构建工作流](.github/workflows/build-unsigned-ipa.yml)为准。

```bash
set -euo pipefail
rustup toolchain install stable --profile minimal --target aarch64-apple-ios
export RUSTUP_TOOLCHAIN=stable
export TDS_BUNDLE_IDENTIFIER=com.hanlinzhou.SameDeviceCarPlayPoC
bash Tools/build_carlink_direct.sh
FFMPEG="$(command -v ffmpeg)" bash Tools/build_carlink_vehicle.sh
swift test --filter CarLink
cargo test --locked --manifest-path Native/CarLinkVehicle/Cargo.toml --lib -- a10_ a07_ response_observation
python3 Tools/generate_project.py
xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit   -configuration Release -sdk iphoneos -destination 'generic/platform=iOS'   -derivedDataPath build/source ARCHS=arm64 CODE_SIGNING_ALLOWED=NO   CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS=""   TDS_WIFI_NAME_DETECTION=NO build
```

产物位于 `build/source/Build/Products/Release-iphoneos/TDSCarKit.app`。签名安装和 MFi 配件认证是两个独立步骤。真机联调仅使用自己获授权的配件身份，参见 [Apple MFi Program](https://mfi.apple.com/)。常规构建不包含身份材料。请勿将身份资源提交到 Git 或 Actions，分发含身份的构建需有相应授权。
