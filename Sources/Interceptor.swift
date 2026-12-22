import AppKit

// 拦截 Finder 的右键：用事件点击在 Finder 收到之前截住 control+点击与右击，
// 再弹出自己的菜单。ClickDecision 决定如何处置，这里只做事件转发与按下/松开记录。

/// 一次右键请求：位置、窗口、场景、点到的项目路径
struct MenuRequest {
    var location: CGPoint
    var window: AXUIElement?
    var context: MenuContext
    /// 项目场景下点到的项目；空白处/桌面为 nil
    var clickedPath: String?
    /// 命中的 Finder 容器标识（便于调试）
    var container: String?
    /// 点到的项目显示名称；AXURL 不可解析时用来兜底
    var itemName: String?
}

@MainActor
final class Interceptor {
    static let shared = Interceptor()

    /// 确定要在哪里出菜单后调用
    var onMenuRequest: ((MenuRequest) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    /// 改成普通点击交给 Finder 的按下；配对的松开也改写后再出菜单
    private var converted: MenuRequest?

    var isRunning: Bool { tap != nil }

    /// 打开自己的菜单期间为真，用于点击外部时关闭
    var menuIsOpen = false

    /// 安装事件点击。没有辅助功能权限时失败返回 false
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        var mask: CGEventMask = 0
        for type: CGEventType in [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp] {
            mask |= CGEventMask(1) << type.rawValue
        }
        guard
            let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, _ in
                    // 事件点击挂在主运行循环上，回调在主线程；CGEvent 非 Sendable，只带回是否放行
                    let passes = MainActor.assumeIsolated { Interceptor.shared.handle(type, event) }
                    return passes ? Unmanaged.passUnretained(event) : nil
                }, userInfo: nil)
        else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        // 菜单打开期间也要接收事件，所以挂在 .common 模式
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    /// 拆掉当前的事件监听，供“重新刷新”重建
    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            CFMachPortInvalidate(tap)
        }
        tap = nil
        source = nil
        converted = nil
        menuIsOpen = false
    }

    /// 光标下的元素是否属于自己（菜单 / 设置窗口）
    private func isOwnElement(at point: CGPoint) -> Bool {
        var hit: AXUIElement?
        guard
            AXUIElementCopyElementAtPosition(
                AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
            let hit
        else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(hit, &pid)
        return pid == getpid()
    }

    /// 可能会改写事件内容，但只有拦截时才返回 false
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let pass = true

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // 回调太慢会被系统暂停，这里重新启用
            log.error("event tap was disabled (\(type.rawValue)); re-enabling")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass

        case .leftMouseUp, .rightMouseUp:
            guard let pending = converted else { return pass }
            converted = nil
            event.flags.remove(.maskControl)
            if type == .rightMouseUp {
                event.type = .leftMouseUp
                event.setIntegerValueField(.mouseEventButtonNumber, value: 0)
            }
            // 等 Finder 完成选中后再出菜单；松开之后出不会让 Finder 卡在按下状态
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.onMenuRequest?(pending) }
            }
            return pass

        case .leftMouseDown, .rightMouseDown:
            // 菜单打开时点外面：关闭菜单。普通点击只关闭不往下传；右键则关闭后重新出菜单
            if menuIsOpen, !isOwnElement(at: event.location) {
                ContextMenu.shared.close()
                guard type == .rightMouseDown || event.flags.contains(.maskControl) else { return false }
            }
            guard type == .rightMouseDown || event.flags.contains(.maskControl) else { return pass }
            guard Settings.isEnabled, let element = FinderBridge.finderElement(at: event.location) else {
                return pass
            }
            guard let hit = FinderBridge.inspect(element) else { return pass }

            // 位于排除文件夹内时与按住 ⌘ 一样放行，显示 Finder 原始菜单。
            // AXURL 可能无法解析成路径，这时用桌面路径或当前窗口的文件夹判断
            var excluded = false
            if let path = hit.path {
                excluded = FolderExclusion.contains(path, in: Settings.excludedFolders)
            } else if hit.isItem, !Settings.excludedFolders.isEmpty {
                if hit.container == "Desktop" {
                    excluded = FolderExclusion.contains(FinderBridge.desktopFolderPath, in: Settings.excludedFolders)
                } else if FinderBridge.isFrontWindow(hit.window),
                    let folder = FinderBridge.frontWindowFolder()
                {
                    excluded = FolderExclusion.contains(folder, in: Settings.excludedFolders)
                }
            }
            let commandHeld = event.flags.contains(.maskCommand)
            let bypass = commandHeld || excluded
            let decision = ClickDecision.decide(
                onItem: hit.isItem, selected: hit.selected,
                frontWindow: FinderBridge.isFrontWindow(hit.window), bypass: bypass, container: hit.container)

            switch decision {
            case .pass:
                // ⌘ 只是放行信号，不传给 Finder
                if commandHeld { event.flags.remove(.maskCommand) }
                return pass
            case .swallow:
                let request = MenuRequest(
                    location: event.location, window: hit.window, context: .item, clickedPath: hit.path,
                    container: hit.container, itemName: hit.itemName)
                DispatchQueue.main.async { [weak self] in
                    MainActor.assumeIsolated { self?.onMenuRequest?(request) }
                }
                return false
            case .select:
                event.flags.remove(.maskControl)
                // 避免与上一次点击组成双击而打开项目
                event.setIntegerValueField(.mouseEventClickState, value: 1)
                if type == .rightMouseDown {
                    event.type = .leftMouseDown
                    event.setIntegerValueField(.mouseEventButtonNumber, value: 0)
                }
                converted = MenuRequest(
                    location: event.location, window: hit.window, context: .item, clickedPath: hit.path,
                    container: hit.container, itemName: hit.itemName)
                return pass
            case .background(let context):
                // 空白处/桌面：吞掉点击并显示对应菜单。若 Finder 或窗口不在前面，先提到前面，
                // 后面要用 Finder 最前面窗口的路径来组装菜单与执行动作
                let isFront = FinderBridge.finder?.isActive == true && FinderBridge.isFrontWindow(hit.window)
                if !isFront { FinderBridge.bringToFront(hit.window) }
                let request = MenuRequest(
                    location: event.location, window: hit.window, context: context, clickedPath: nil,
                    container: hit.container, itemName: nil)
                DispatchQueue.main.async { [weak self] in
                    MainActor.assumeIsolated { self?.onMenuRequest?(request) }
                }
                return false
            }

        default:
            return pass
        }
    }
}
