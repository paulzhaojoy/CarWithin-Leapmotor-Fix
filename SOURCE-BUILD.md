# 零跑专属 v0.0.4 · 源码构建

上游基线为 [CarWithin 1.3.0](https://github.com/xmz28/CarWithin/commit/5790f89c7afc321348d4b8f7f4501937c47c9b1f)。本仓库保留 iOS 工程及依赖，未包含 Android 工程。

## MFi 身份如何进入构建

从 v0.0.4 起，未签名构建默认内置 MFi 配件身份，安装后无需再导入。`Tools/stage_mfi_identity.sh` 在编译前检查 `App/BundledIdentity/`：为空时下载上游 `Ztsdut/CarWithin-Leapmotor-Edition` 的 `v0.0.2` 发行 IPA（`CarWithin-Leapmotor-Edition-v0.0.2-MFi-local-unsigned.ipa`），取出 `certificate.p7b`、`leaf.cer`、`private.x963`，逐个校验 SHA-256 后写入该目录；目录里已有完整三件套时直接沿用，不覆盖。随后 `Tools/generate_project.py` 把它们加入 Copy Bundle Resources，落到 app 根目录，由 `AccessoryIdentityStore.loadFromBundle()` 载入。

身份文件按上游约定不提交到 Git（`.gitignore` 忽略 `App/BundledIdentity/` 及 `*.p7b`、`*.cer`、`*.x963` 等扩展名）。`App/BundledIdentity/` 里放自己的身份时，构建脚本会优先使用它；想换回上游身份删掉该目录重新构建即可。

## GitHub Actions

Actions 工作流仅支持手动触发（`workflow_dispatch`），向 `main` 推送不再自动排队。打开 **CarWithin 零跑专属 v0.0.4 · Unsigned IPA**，选择 **Run workflow → main**。成功后下载 Artifacts 中的 `CarWithin-Leapmotor-Edition-v0.0.4-unsigned`，解压外层 ZIP，得到内置 MFi 身份的未签名 IPA。日常构建请优先用 Codemagic。

## 网站（GitHub Pages）

`site/` 目录由 `.github/workflows/pages.yml` 部署到 <https://paulzhaojoy.github.io/CarWithin-Leapmotor-Fix/>，推送到 `main` 且改动涉及 `site/**` 或 `pages.yml` 时自动触发。仓库需在 Settings → Pages 中把 Source 设为 **GitHub Actions**（已通过 API 启用，`build_type: workflow`）。发布过 Release 后工作流会把最新标签写入 `site/latest.json`；尚未发布 Release 时该文件会被省略，站点沿用静态下载链接，不再因此报错。

## Codemagic

仓库根目录的 `codemagic.yaml` 提供 `ios-unsigned-ipa` 工作流（`mac_mini_m2`、Xcode latest）：自动安装 Rust iOS 目标与 FFmpeg，构建两条 CarLink 原生库，运行 `swift test --filter CarLink` 与 cargo 测试，执行 `Tools/stage_mfi_identity.sh` 注入并校验 MFi 身份，生成 Xcode 工程并编译未签名 Release，产物为 `dist/CarWithin-Leapmotor-Edition-v0.0.4-unsigned.ipa`。在 Codemagic 中用 GitHub 账号连接 `paulzhaojoy/CarWithin-Leapmotor-Fix` 后即可手动开始构建，无需在仓库内保存任何签名证书或密钥。GitHub Actions 队列拥堵时可作为备选通道。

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
bash Tools/stage_mfi_identity.sh
python3 Tools/generate_project.py
xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit   -configuration Release -sdk iphoneos -destination 'generic/platform=iOS'   -derivedDataPath build/source ARCHS=arm64 CODE_SIGNING_ALLOWED=NO   CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS=""   TDS_WIFI_NAME_DETECTION=NO build
```

产物位于 `build/source/Build/Products/Release-iphoneos/TDSCarKit.app`，根目录应包含 `certificate.p7b`、`leaf.cer`、`private.x963`。签名安装和 MFi 配件认证是两个独立步骤。真机联调仅使用自己获授权的配件身份，参见 [Apple MFi Program](https://mfi.apple.com/)。仓库内不要提交身份资源，分发含身份的构建需有相应授权。
