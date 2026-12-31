# CarWithin · 零跑专属版

**简体中文** · [English](README.en.md)

**iPhone → 零跑原厂 CarLink** · iOS 16+ · 社区适配版

基于 [Ztsdut/CarWithin-Leapmotor-Edition](https://github.com/Ztsdut/CarWithin-Leapmotor-Edition)（[官网与使用说明](https://ztsdut.github.io/CarWithin-Leapmotor-Edition/)），后者基于 [CarWithin iOS 1.3.0](https://github.com/xmz28/CarWithin/tree/v1.3.0) 的独立开源分支。本仓库由 paulzhaojoy 在源项目基础上继续改造。通过原厂 CarLink 显示 iPhone 本机 CarPlay 主屏，声音走车载蓝牙。目前仅零跑 A10 有实车反馈，其他零跑车型尚未验证，与零跑、Apple、小米均无官方关联。

[下载本仓库未签名 IPA](https://github.com/paulzhaojoy/CarWithin-Leapmotor-Fix/releases/latest) · [本仓库网站](https://paulzhaojoy.github.io/CarWithin-Leapmotor-Fix/) · [自行编译](SOURCE-BUILD.md) · [源项目官网](https://ztsdut.github.io/CarWithin-Leapmotor-Edition/) · [GitHub Actions](https://github.com/paulzhaojoy/CarWithin-Leapmotor-Fix/actions/workflows/build-unsigned-ipa.yml) · [许可证](LICENSE)

> **安装前请读**　公开 IPA 未签名，需自行签名。源码仓库本身不保存 MFi 证书或私钥；本仓库的未签名构建产物内置上游 v0.0.2 发行包携带的 MFi 配件身份（见下）。本机 CarPlay 需要使用者有权使用的有效 MFi 配件身份，应用签名不能替代配件身份；分发或使用含身份的构建需有相应授权。

## v0.0.5 · Wi-Fi 交接：确认手机已加入车机热点

修复实测日志中「收到网络参数后手机始终没有加入车机热点，点确认后 15 秒提示读取网络地址超时，紧接着蓝牙被车机断开」的问题。旧流程无法判断手机是否真的换了网络：手机仍连在原 Wi-Fi 上时点「确认已加入本页 Wi-Fi 并继续」也会等满 15 秒；而车机交出热点参数后通常只保持约 20 秒蓝牙，等手机切回来时连接已被回收。

- 新增 `CarLinkWiFiJoinPolicy`：收到网络参数时记下手机 Wi-Fi 当时的 IPv4；回到前台时若 IPv4 变了（或手机此时才有 Wi-Fi 地址），就判定已加入车机热点，自动开始读取地址并继续，不必再手动点确认。只比较 IPv4，不读 SSID，也不依赖 Wi-Fi 权限。
- 点「确认已加入本页 Wi-Fi 并继续」时先判断：已换网直接继续；手机没有 Wi-Fi 时直接提示先到系统设置加入该热点，不再空等 15 秒；仍连在原 Wi-Fi 上时弹窗请核对，可点「仍然继续」或「去加入」。
- 复制连接密码、切到后台、回到前台以及第 2 步页脚都改为围绕「约 20 秒窗口、预先打开设置 → Wi-Fi、返回后自动继续」的提示。
- 仍不自动调用系统热点入网接口：未签名/自签安装缺少对应授权，调用也不可靠，这一步需要在系统设置里手动加入车机热点。

正确操作：车机 CarLink 页显示热点名与连接码时，先打开「设置 → Wi-Fi」留在后台，回到应用点「复制连接密码」，再切到「设置 → Wi-Fi」选中该热点粘贴密码加入，切回 CarWithin 会自动继续。若仍提示蓝牙断开，按 v0.0.3 的步骤忽略设备、退出重开车机 CarLink 页面后再试。

## v0.0.4 · 构建内置 MFi 身份

修复自行构建的 IPA 启动后显示「需要导入 MFi 身份」、点「蓝牙搜索并连接车机」后提示「请检查车机组件和本机身份配置。」的问题（原因是未签名 IPA 里没有 `certificate.p7b`、`leaf.cer`、`private.x963`，`identity` 为空被 `openVehicleSetup()` 拦截）。

- 新增 `Tools/stage_mfi_identity.sh`：`App/BundledIdentity/` 为空时从上游 `Ztsdut/CarWithin-Leapmotor-Edition` 的 `v0.0.2` 发行 IPA（`CarWithin-Leapmotor-Edition-v0.0.2-MFi-local-unsigned.ipa`）取回上述三个文件，逐个校验 SHA-256 后放入 `App/BundledIdentity/`；目录里已有完整三件套时直接使用，不覆盖。
- `Tools/generate_project.py` 把 `App/BundledIdentity/` 下的文件加入 Copy Bundle Resources（落到 app 根目录），并对缺文件的半成品身份直接报错。
- `codemagic.yaml` 与 GitHub Actions 工作流在编译前增加「Stage MFi identity」步骤，打包时断言 app 根目录存在这三个文件。
- 应用启动时仍先读钥匙串，再 `AccessoryIdentityStore.loadFromBundle()` 读取包内身份；成功即显示「可以开始连接」。也可继续用 `Documents/IdentityImport` 或 `--import-mfi-identity` 导入自己的身份。

身份文件按上游约定不提交到 Git（`.gitignore` 忽略 `App/BundledIdentity/` 与相关扩展名），只在构建时注入。

## v0.0.3 · BLE 建链失败处理（错误码 14 / 15）

针对零跑 A10 原厂 CarLink 在第 3 步输入连接码后提示「BLE 连接失败」的问题：蓝牙建链阶段遇到 `CBError 15`（加密协商超时）时，应用会在同一次点击内自动重连同一车机（最多 2 次，复用本轮请求，不重新扫描）；遇到 `CBError 14`（车机已清除本机蓝牙配对记录）或重试耗尽时，状态栏会写明错误码，并弹出可操作的处理步骤（忽略此设备、删除车机侧旧记录、重开 CarLink 页面后重新扫描）。

若仍提示失败，请在 iPhone「设置 → 蓝牙」找到车机蓝牙（A10 通常为 `Leapmotor_BT`）点 ⓘ 选择「忽略此设备」，删除车机上本机的蓝牙记录，重新配对音频蓝牙并重开车机 ICCOA CarLink 页面后再扫描。日志仍只记录错误域与错误码。

## v0.0.2 · MFi 配件身份来源

零跑专属版的授权本地构建沿用 CarWithin iOS 1.3.0 发行包内的配件身份。根据[上游构建说明](https://github.com/xmz28/CarWithin/blob/v1.3.0/SOURCE-BUILD.md)，上游维护者沿用了 1.0.10 发行包的身份资源。上述说明用于标注来源，不代表 Apple 或零跑官方背书。

应用优先读取本机钥匙串里的有效身份，再尝试加载包内身份。源码仓库本身不含配件身份；v0.0.4 起，Codemagic 与 GitHub Actions 工作流会在构建时从上游 v0.0.2 发行 IPA 取回身份并校验哈希后打入 app，产物因此内置配件身份。iOS 安装签名与 MFi 配件认证相互独立。

## 在 A10 上连接

停车后操作。先将 iPhone 和车机的媒体蓝牙配对，确认手机音乐能由车内扬声器播放。

1. 在 CarWithin 的设置里选择「CarLink（实验）」输出，在「CarPlay」分组关闭「副屏纯地图」，以显示完整主屏。
2. 打开「设置 → 输出设置 → 原厂车机（实验）」，选择「零跑专属分辨率」和「零跑专属帧率」。首次建议用 **1280×600、30 FPS** 确认兼容性。
3. 点「蓝牙搜索并连接车机」，按提示请求热点、加入车机 Wi-Fi 并完成配对。车机会显示 **Xiaomi 14**，这是此版本发送的兼容名称。车机给出热点参数后只保持约 20 秒蓝牙：建议先把「设置 → Wi-Fi」留在后台，点「复制连接密码」后切过去加入车机热点，切回应用会自动继续（见 v0.0.5）。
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
