import Foundation

/// 手机在本轮 Wi-Fi 交接中的状态：用来区分「真的切到了车机热点」和「仍停留在原来的网络」。
public enum CarLinkWiFiJoinState: Equatable {
    case noWiFi
    case unchanged(address: String)
    case joined(address: String)
}

/// 只比较本机 Wi-Fi 的 IPv4 地址，不读取 SSID，也不依赖 Wi-Fi 信息权限。
/// baseline 是收到车机网络参数时手机 Wi-Fi 的 IPv4 地址，nil 表示当时没有 Wi-Fi 地址。
public enum CarLinkWiFiJoinPolicy {
    /// 车机实测在交出热点参数约 20 秒后重置 GATT，提示文案据此提醒时间窗口。
    public static let handoverWindowHint = "车机通常只等约 20 秒"

    public static func classify(current: String?, baseline: String?) -> CarLinkWiFiJoinState {
        guard let current, !current.isEmpty else { return .noWiFi }
        if let baseline, !baseline.isEmpty, baseline == current { return .unchanged(address: current) }
        return .joined(address: current)
    }

    /// 回到应用时只有检测到新的 Wi-Fi 地址才自动继续，避免用户仍停留在原网络时误连到别的网关。
    public static func shouldAutoContinue(current: String?, baseline: String?) -> Bool {
        if case .joined = classify(current: current, baseline: baseline) { return true }
        return false
    }

    /// 尚未检测到车机 Wi-Fi 时的说明；检测到新地址时返回 nil，不需要警告。
    public static func warningMessage(for state: CarLinkWiFiJoinState, ssid: String) -> String? {
        switch state {
        case .joined:
            return nil
        case .noWiFi:
            return "手机当前没有连接任何 Wi-Fi。请打开系统「设置 → Wi-Fi」，加入车机热点「\(ssid)」（连接密码已复制到剪贴板），加入成功后再回来确认。\(handoverWindowHint)，建议先把「设置 → Wi-Fi」留在后台。"
        case .unchanged(let address):
            return "手机仍连在原来的 Wi-Fi（本机 IPv4 \(address)），还没有切换到车机热点「\(ssid)」。请到「设置 → Wi-Fi」选择它并加入（密码已复制）；如果当前连的确实就是车机热点，可选择「仍然继续」。"
        }
    }
}
