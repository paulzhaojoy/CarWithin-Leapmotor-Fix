# CarWithin · 零跑专属版

**简体中文** · [English](README.en.md)

**iPhone → 零跑原厂 CarLink** · iOS 16+ · 社区适配版

基于 [Ztsdut/CarWithin-Leapmotor-Edition](https://github.com/Ztsdut/CarWithin-Leapmotor-Edition)（[官网与使用说明](https://ztsdut.github.io/CarWithin-Leapmotor-Edition/)），后者基于 [CarWithin iOS 1.3.0](https://github.com/xmz28/CarWithin/tree/v1.3.0) 的独立开源分支。本仓库由 paulzhaojoy 在源项目基础上继续改造。通过原厂 CarLink 显示 iPhone 本机 CarPlay 主屏，声音走车载蓝牙。目前仅零跑 A10 有实车反馈，其他零跑车型尚未验证，与零跑、Apple、小米均无官方关联。

[下载本仓库未签名 IPA](https://github.com/paulzhaojoy/CarWithin-Leapmotor-Fix/releases/latest) · [自行编译](SOURCE-BUILD.md) · [源项目官网](https://ztsdut.github.io/CarWithin-Leapmotor-Edition/) · [GitHub Actions](https://github.com/paulzhaojoy/CarWithin-Leapmotor-Fix/actions/workflows/build-unsigned-ipa.yml) · [许可证](LICENSE)

> **安装前请读**　公开 IPA 未签名，需自行签名。公开源码和安装包均不提供 MFi 证书或私钥。本机 CarPlay 需要使用者有权使用的有效 MFi 配件身份，应用签名不能替代配件身份。

## v0.0.3 · BLE 建链失败处理（错误码 14 / 15）

针对零跑 A10 原厂 CarLink 在第 3 步输入连接码后提示「BLE 连接失败」的问题：蓝牙建链阶段遇到 `CBError 15`（加密协商超时）时，应用会在同一次点击内自动重连同一车机（最多 2 次，复用本轮请求，不重新扫描）；遇到 `CBError 14`（车机已清除本机蓝牙配对记录）或重试耗尽时，状态栏会写明错误码，并弹出可操作的处理步骤（忽略此设备、删除车机侧旧记录、重开 CarLink 页面后重新扫描）。

若仍提示失败，请在 iPhone「设置 → 蓝牙」找到车机蓝牙（A10 通常为 `Leapmotor_BT`）点 ⓘ 选择「忽略此设备」，删除车机上本机的蓝牙记录，重新配对音频蓝牙并重开车机 ICCOA CarLink 页面后再扫描。日志仍只记录错误域与错误码。

## v0.0.2 · MFi 配件身份来源

零跑专属版的授权本地构建沿用 CarWithin iOS 1.3.0 发行包内的配件身份。根据[上游构建说明](https://github.com/xmz28/CarWithin/blob/v1.3.0/SOURCE-BUILD.md)，上游维护者沿用了 1.0.10 发行包的身份资源。上述说明用于标注来源，不代表 Apple 或零跑官方背书。

应用优先读取本机钥匙串里的有效身份，再尝试加载包内身份。源码和 GitHub Actions 构建产物均不含配件身份。iOS 安装签名与 MFi 配件认证相互独立。

## 在 A10 上连接

停车后操作。先将 iPhone 和车机的媒体蓝牙配对，确认手机音乐能由车内扬声器播放。

1. 在 CarWithin 的设置里选择「CarLink（实验）」输出，在「CarPlay」分组关闭「副屏纯地图」，以显示完整主屏。
2. 打开「设置 → 输出设置 → 原厂车机（实验）」，选择「零跑专属分辨率」和「零跑专属帧率」。首次建议用 **1280×600、30 FPS** 确认兼容性。
3. 点「蓝牙搜索并连接车机」，按提示请求热点、加入车机 Wi-Fi 并完成配对。车机会显示 **Xiaomi 14**，这是此版本发送的兼容名称。
4. 保持 iPhone 解锁、应用在前台，按 iOS 提示允许 CarPlay。如本机控制连接未建立，应用会尝试用本轮热点参数重试。
5. 在车机应用中心打开 CarWithin。若声音仍由手机播放，在 iPhone 控制中心选择车机蓝牙，并在车机切换到蓝牙音乐。

## 分辨率与帧率

A10 实车报告的投屏区域为 2560×1200。分辨率和帧率可独立选择，停止投屏后更改，重新连接生效。

| 模式 | 分辨率 | 适用情况 |
| --- | --- | --- |
| 兼容 | 1280×600 | 32∶15，优先排查黑屏、卡顿 |
| 高清 | 1920×900 | 默认分辨率，32∶15 |
| 原生（实验） | 2560×1200 | 匹配车机报告的投屏区域，负载最高 |
| 标准 2∶1 | 1280×640 | 保留 2∶1 画布供兼容性对照 |

**默认 30 FPS**。60 FPS 是实验选项。样车声明 H.264 Level 3.1，高清、原生及 60 FPS 组合超出该声明。已在 A10 实车观察到连接、主屏出画与蓝牙播放；未逐档完成实车验证。日志中的发送 FPS 不能代表车机实际刷新率。

## 反馈问题

请附车机系统版本、iOS 版本、所选分辨率和帧率，以及脱敏后的关键错误行。请勿公开原始日志、配对码、热点密码、设备标识、位置、证书或密钥。安装包内的上游更新提示和支持入口沿用 CarWithin，获取零跑专属版请以本仓库为准。

## 来源与许可

源项目 Ztsdut/CarWithin-Leapmotor-Edition 从 v0.0.1 开始独立版本管理，Ztsdut 于 2026-12-29 整理发布。本仓库基于源项目 v0.0.2 改造。修改涵盖 BLE 热点交接、CarLink 工作模式协商、横屏窗口与可见区域、本机 CarPlay 重试、视频规格和诊断。

感谢 [xmz28/CarWithin](https://github.com/xmz28/CarWithin)、tds-car-kit、[OpenXPlay-Stream](https://github.com/OpenXPlay/OpenXPlay-Stream) 和 [CarBridge](https://github.com/karllee830/CarBridge) 的开源工作。协议字段和窗口行为参考了 CarBridge。完整组合程序按 **AGPL-3.0-only** 发布，保留原作者和第三方各自的版权声明与许可。详见 [LICENSE](LICENSE)、[第三方声明](THIRD_PARTY_NOTICES.txt) 和 [上游说明](https://github.com/xmz28/CarWithin/blob/v1.3.0/README.md)。
