import AppKit

// 生效检测与重新刷新。
// 综合总开关、辅助功能权限、右键监听、访达是否运行和访达自动化权限，给出当前是否能接管右键。

/// 当前生效状态
struct ActivationStatus {
    var enabled: Bool
    var trusted: Bool
    var tapRunning: Bool
    var finderRunning: Bool
    /// nil = 尚未确认，true/false = 已确认能/不能控制访达
    var automation: Bool?

    /// 右键菜单接管是否已生效。自动化权限尚未确认时先按已生效显示，确认失败后转为部分生效
    var isEffective: Bool {
        enabled && trusted && tapRunning && finderRunning && automation != false
    }

    var symbolName: String {
        if !enabled { return "pause.circle.fill" }
        if !trusted || !tapRunning || !finderRunning { return "exclamationmark.triangle.fill" }
        if automation == false { return "exclamationmark.triangle.fill" }
        return "checkmark.circle.fill"
    }

    var color: NSColor {
        if !enabled { return .secondaryLabelColor }
        if !trusted || !tapRunning || !finderRunning { return .systemRed }
        if automation == false { return .systemOrange }
        return .systemGreen
    }

    var title: String {
        if !enabled { return L.activationPaused }
        if !trusted { return L.activationNoAccessibility }
        if !finderRunning { return L.activationNoFinder }
        if !tapRunning { return L.activationNoTap }
        if automation == false { return L.activationNoAutomation }
        return L.activationEffective
    }

    var detail: String {
        if !enabled { return L.activationPausedHint }
        if !trusted { return L.activationNoAccessibilityHint }
        if !finderRunning { return L.activationNoFinderHint }
        if !tapRunning { return L.activationNoTapHint }
        if automation == false { return L.activationNoAutomationHint }
        return L.activationEffectiveHint
    }
}

@MainActor
enum Activation {
    /// 只读取当前状态，不弹系统授权提示
    static func status() -> ActivationStatus {
        ActivationStatus(
            enabled: Settings.isEnabled,
            trusted: FinderBridge.ensureTrusted(prompt: false),
            tapRunning: Interceptor.shared.isRunning,
            finderRunning: FinderBridge.finder != nil,
            automation: FinderBridge.automationState)
    }

    /// 重新检测：探测访达自动化权限（必要时触发系统授权提示）
    @discardableResult
    static func check() -> ActivationStatus {
        _ = FinderBridge.ensureTrusted(prompt: false)
        if FinderBridge.finder != nil {
            _ = FinderBridge.probeAutomation()
        }
        NotificationCenter.default.post(name: .activationChanged, object: nil)
        return status()
    }

    /// 重新刷新：关闭残留菜单，重建右键监听并重新预热访达；总开关关闭时一并打开
    @discardableResult
    static func refresh() -> ActivationStatus {
        ContextMenu.shared.close()
        Interceptor.shared.stop()
        if !Settings.isEnabled { Settings.isEnabled = true }
        if FinderBridge.ensureTrusted(prompt: true) {
            Interceptor.shared.start()
            FinderBridge.warmUp()
            if FinderBridge.finder != nil {
                _ = FinderBridge.probeAutomation()
            }
        }
        NotificationCenter.default.post(name: .activationChanged, object: nil)
        NotificationCenter.default.post(name: .settingsChanged, object: nil)
        return status()
    }
}
