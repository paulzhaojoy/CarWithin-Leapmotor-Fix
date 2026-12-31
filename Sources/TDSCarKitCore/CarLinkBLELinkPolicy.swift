import Foundation

/// 蓝牙建链阶段的 CoreBluetooth 错误分类；只解析错误域与整数错误码，不读取描述或 userInfo。
/// 不引用 CoreBluetooth，便于在核心测试目标中直接验证。
enum CarLinkBLELinkFailure: Equatable {
    /// 错误码 14（Peer removed pairing information）：车机已不再保留本机的配对密钥。
    case pairingLost
    /// 错误码 15（Encryption timed out / Insufficient encryption）：链路加密协商未完成。
    case encryptionFailed
    /// 其余错误：保留域和错误码用于诊断，不自动重试。
    case other(domain: String, code: Int)

    init(error: Error?) {
        guard let error else {
            self = .other(domain: "", code: 0)
            return
        }
        let failure = error as NSError
        let bluetooth = failure.domain == "CBErrorDomain" || failure.domain == "CBATTErrorDomain"
        switch (bluetooth, failure.code) {
        case (true, 14): self = .pairingLost
        case (true, 15): self = .encryptionFailed
        default: self = .other(domain: failure.domain, code: failure.code)
        }
    }

    /// 是否说明两端蓝牙配对状态不一致；普通超时、取消或断连不归入此类。
    var isPairingRelated: Bool { self == .pairingLost || self == .encryptionFailed }
}

/// 蓝牙建链失败后的重试与提示策略；与 CoreBluetooth 回调解耦，便于单元测试。
enum CarLinkBLELinkPolicy {
    /// 单次点击内加密超时后最多自动重连的次数（不含首次连接）。
    static let maxEncryptionRetries = 2
    /// 再次发起连接前的等待秒数；让系统结束上一轮加密流程，避免复用未完成的会话。
    static let retryDelay: TimeInterval = 0.35
    /// 清理旧配对的操作步骤；固定文案，只用于界面说明与日志，不包含真实设备名或标识。
    static let recoverySteps = "iPhone「设置 → 蓝牙」找到车机蓝牙（A10 通常为 Leapmotor_BT），点右侧 ⓘ 选择「忽略此设备」；如列表中有同名条目一并忽略。如车机蓝牙列表仍有本机记录一并删除；随后重新配对车机音频蓝牙，退出并重新打开车机 ICCOA CarLink 页面，再回本页点「扫描车机」。"

    /// 只有加密超时且未达上限才自动重试；配对已被车机移除时重试不会成功，不自动重连。
    static func shouldRetry(_ failure: CarLinkBLELinkFailure, retries: Int) -> Bool {
        failure == .encryptionFailed && retries < maxEncryptionRetries
    }

    /// 重试等待期间显示的状态；nextAttempt 从 2 开始，totalAttempts 为单次点击内的总尝试数。
    static func retryStatus(nextAttempt: Int, totalAttempts: Int) -> String {
        "蓝牙加密超时，正在自动重连（第 \(nextAttempt)/\(totalAttempts) 次尝试）…"
    }

    /// 不再重试时状态栏的一句话原因；详细步骤见 guidance(for:) 或建链页弹窗。
    static func finalStatus(for failure: CarLinkBLELinkFailure) -> String {
        switch failure {
        case .pairingLost:
            return "BLE 连接失败：车机已清除本机的蓝牙配对记录（错误码 14），需在 iPhone 设置→蓝牙 忽略该车机后重新配对。"
        case .encryptionFailed:
            return "BLE 连接失败：蓝牙加密协商超时（错误码 15）。请确认车机停在 CarLink 页面；仍失败时在 iPhone 设置→蓝牙 忽略该车机后重试。"
        case .other(let domain, let code):
            return domain.isEmpty ? "BLE 连接失败（未返回系统错误码）" : "BLE 连接失败（\(domain) \(code)）"
        }
    }

    /// 需要用户处理的失败对应的弹窗说明；普通错误返回 nil。
    static func guidance(for failure: CarLinkBLELinkFailure) -> String? {
        switch failure {
        case .pairingLost:
            return "车机已不再保留本机的蓝牙配对密钥（CBError 14），iOS 出于安全不会自动重新配对。请按顺序处理：\n1. 在 iPhone「设置 → 蓝牙」找到车机蓝牙（A10 通常为 Leapmotor_BT），点右侧 ⓘ 选择「忽略此设备」；有同名条目时一并忽略；\n2. 如车机蓝牙列表里仍有本机记录，一并删除；\n3. 重新配对车机音频蓝牙，退出并重新打开 ICCOA CarLink 页面；\n4. 回到本页点「重新扫描」连接。\n如果蓝牙列表里找不到该车机，可尝试「设置 → 通用 → 传输或还原 iPhone → 还原 → 还原网络设置」（会清除已保存的 Wi-Fi 密码和蓝牙配对）。"
        case .encryptionFailed:
            return "蓝牙加密协商连续超时（CBError 15）。请确认：\n1. 车机停在 ICCOA CarLink 配对页面，手机靠近车机；\n2. 关闭再打开 iPhone 蓝牙后重试；\n3. 仍失败时清理旧配对：iPhone「设置 → 蓝牙」→ 该车机 ⓘ → 忽略此设备，再重开车机 CarLink 页面点「重新扫描」。"
        case .other:
            return nil
        }
    }
}
