import AppKit
import ApplicationServices
import os

/// 调べるときは `log stream --predicate 'subsystem == "io.kkweb.ocomenu"'` で見る。クリックの位置や他のアプリのことは残さない
let log = Logger(subsystem: "io.kkweb.ocomenu", category: "app")

// 与 Finder 的交互：读取用 AX，执行菜单栏项目也用 AX；选择列表通过 AppleScript 询问 Finder。

/// 光标下命中的东西
struct FinderHit {
    /// 右键点击的项目路径。不在项目上时为 nil
    var path: String?
    /// 该项目是否已选中
    var selected: Bool
    /// 项目所在的窗口。桌面为 nil
    var window: AXUIElement?
    /// 命中的 Finder 容器标识：ListView / IconView / ColumnView / GalleryView / Desktop
    var container: String?
    /// 命中项目的显示名称。macOS 27 的 AXURL 是无法直接解析的 file:///.file/id=… 引用，
    /// 用来判断光标是否在项目上，并作为取不到选择时的兜底
    var itemName: String?

    var isItem: Bool { path != nil || itemName != nil }
}

/// 从 Finder 的“服务”子菜单里读到的一项
struct FinderServiceItem {
    var title: String
    var enabled: Bool
    var isSeparator: Bool
    /// 可执行的服务项才有元素；分隔线等为 nil
    var element: AXUIElement?
}

@MainActor
enum FinderBridge {
    static let bundleID = "com.apple.finder"

    /// 各视图的容器标识。语言无关；侧边栏、工具栏不属于任何容器
    private static let contentViews: Set<String> = ["ListView", "IconView", "ColumnView", "GalleryView"]

    /// Finder 菜单栏中“服务”子菜单的占位项，不算可执行的服务
    private static let servicePlaceholderIDs: Set<String> = [
        "_noServicesApplyAction:", "_configureServicesMenu:",
    ]

    static var finder: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }

    /// 最近一次与访达的自动化通信结果；nil 表示尚未确认
    static var automationState: Bool?

    private static func noteAutomationSuccess() {
        automationState = true
    }

    private static func noteAutomationError(_ error: NSDictionary?) {
        guard let error else { return }
        if (error[NSAppleScript.errorNumber] as? Int) == -1743 {
            automationState = false
        }
    }

    /// 辅助功能权限。没有时按需弹出系统设置引导
    @discardableResult
    static func ensureTrusted(prompt: Bool) -> Bool {
        let key = "AXTrustedCheckOptionPrompt"
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    // MARK: - 光标下

    /// 光标下的元素属于 Finder 时返回该元素
    static func finderElement(at point: CGPoint) -> AXUIElement? {
        var hit: AXUIElement?
        guard
            AXUIElementCopyElementAtPosition(
                AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
            let hit
        else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(hit, &pid)
        guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == bundleID else { return nil }
        return hit
    }

    /// 从光标下的元素向上找到容器与窗口，读取项目路径、是否选中、所在窗口和容器标识。
    /// 找不到容器（侧边栏、工具栏、窗口边缘等）时返回 nil
    static func inspect(_ element: AXUIElement) -> FinderHit? {
        var current: AXUIElement? = element
        var path: String?
        var itemName: String?
        var markedSelected = false
        var container: String?
        var window: AXUIElement?

        for _ in 0..<12 {
            guard let e = current else { break }
            let role = string(e, kAXRoleAttribute)

            if let id = string(e, "AXIdentifier"), contentViews.contains(id) {
                container = id
            } else if role == kAXScrollAreaRole,
                parent(e).flatMap({ string($0, kAXRoleAttribute) }) == kAXApplicationRole
            {
                // 桌面没有窗口，滚动区域直接在应用下面
                container = "Desktop"
                break
            }

            if container == nil {
                if path == nil { path = url(e) }
                // 列表和分栏视图的行没有路径，行里的名称字段才有
                if path == nil, role == kAXRowRole { path = urlInside(e) }
                if itemName == nil {
                    let name = projectName(e, role: role ?? "")
                    if !name.isEmpty { itemName = name }
                }
                if bool(e, kAXSelectedAttribute) == true { markedSelected = true }
            }
            if role == kAXWindowRole {
                window = e
                break
            }
            current = parent(e)
        }

        guard let container else { return nil }
        guard path != nil || itemName != nil else {
            return FinderHit(path: nil, selected: false, window: window, container: container)
        }

        // 分栏视图里父列的文件夹也会带选中标记；真正的选择问 Finder
        let selected: Bool
        if container == "ColumnView", let path {
            selected = selection().contains(path)
        } else {
            selected = markedSelected
        }
        return FinderHit(
            path: path, selected: selected, window: window, container: container, itemName: itemName)
    }

    /// 项目的显示名称。取字段的值；单元格或图标本身偶尔带标题
    private static func projectName(_ e: AXUIElement, role: String) -> String {
        if role == kAXTextFieldRole || role == kAXStaticTextRole {
            return string(e, kAXValueAttribute) ?? string(e, kAXTitleAttribute) ?? ""
        }
        if role == kAXCellRole || role == kAXImageRole {
            return string(e, kAXTitleAttribute) ?? ""
        }
        return ""
    }

    /// 该窗口是否是 Finder 最前面的窗口。桌面在 Finder 激活时视为前面
    static func isFrontWindow(_ window: AXUIElement?) -> Bool {
        guard let finder, finder.isActive else { return false }
        guard let window else { return true }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        guard let focused = element(app, kAXFocusedWindowAttribute) else { return false }
        return CFEqual(focused, window)
    }

    /// 桌面的物理路径（永远是 ~/Desktop）
    static var desktopFolderPath: String {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop").path
    }

    // MARK: - 选择

    private static let selectionScript: NSAppleScript? = {
        let script = NSAppleScript(
            source: """
                tell application "Finder"
                  set out to ""
                  repeat with i in (get selection)
                    set out to out & POSIX path of (i as alias) & linefeed
                  end repeat
                  return out
                end tell
                """)
        script?.compileAndReturnError(nil)
        return script
    }()

    private static let folderScript: NSAppleScript? = {
        let script = NSAppleScript(
            source: """
                tell application "Finder"
                  try
                    return POSIX path of (target of front window as alias)
                  on error
                    return ""
                  end try
                end tell
                """)
        script?.compileAndReturnError(nil)
        return script
    }()

    /// 探测是否可以控制访达（自动化权限）。需要时由系统弹出授权提示
    private static let probeScript: NSAppleScript? = {
        let script = NSAppleScript(source: "tell application \"Finder\" to get name of startup disk")
        script?.compileAndReturnError(nil)
        return script
    }()

    @discardableResult
    static func probeAutomation() -> Bool {
        var error: NSDictionary?
        guard let result = probeScript?.executeAndReturnError(&error), error == nil,
            !(result.stringValue ?? "").isEmpty
        else {
            log.error("automation probe failed: \(String(describing: error), privacy: .public)")
            automationState = false
            return false
        }
        noteAutomationSuccess()
        return true
    }

    /// Finder 中选中项目的路径（去掉末尾 /）。首次连接 Finder 约 100ms，启动时 warmUp 预热
    static func selection() -> [String] {
        var error: NSDictionary?
        guard let result = selectionScript?.executeAndReturnError(&error), error == nil else {
            log.error("selection failed: \(String(describing: error), privacy: .public)")
            noteAutomationError(error)
            return []
        }
        noteAutomationSuccess()
        return (result.stringValue ?? "")
            .split(separator: "\n")
            .map { $0.count > 1 && $0.hasSuffix("/") ? String($0.dropLast()) : String($0) }
    }

    /// Finder 最前面窗口当前显示的文件夹路径；失败返回 nil
    static func frontWindowFolder() -> String? {
        var error: NSDictionary?
        guard let result = folderScript?.executeAndReturnError(&error), error == nil else {
            log.error("front window folder failed: \(String(describing: error), privacy: .public)")
            noteAutomationError(error)
            return nil
        }
        noteAutomationSuccess()
        let raw = (result.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        return raw.count > 1 && raw.hasSuffix("/") ? String(raw.dropLast()) : raw
    }

    /// 初次向 Finder 询问会慢，启动时预热，同时触发自动化授权
    static func warmUp() {
        _ = selection()
        _ = frontWindowFolder()
    }

    // MARK: - 把所选路径交给应用

    /// 能打开这些路径的应用列表（按名称排序、去重）。用于动态生成“打开方式”子菜单
    static func applications(forOpening paths: [String]) -> [URL] {
        guard let first = paths.first else { return [] }
        let url = URL(fileURLWithPath: first)
        var seen = Set<String>()
        let apps = NSWorkspace.shared.urlsForApplications(toOpen: url).filter {
            seen.insert($0.standardizedFileURL.path).inserted
        }
        return apps.sorted {
            $0.deletingPathExtension().lastPathComponent.localizedStandardCompare(
                $1.deletingPathExtension().lastPathComponent) == .orderedAscending
        }
    }

    // MARK: - 菜单栏

    /// 按下 Finder 菜单栏里的标准项目。失败返回 false
    @discardableResult
    static func press(_ item: BuiltinItem) -> Bool {
        let items = menuBarItems()
        guard let index = MenuMatch.find(item, in: items.map(\.entry)), items[index].entry.enabled else {
            return false
        }
        return AXUIElementPerformAction(items[index].element, kAXPressAction as CFString) == .success
    }

    /// 当前选择下不可用的标准项目。菜单栏里找不到的项目不隐藏（按下去提示比悄悄消失好）
    static func unavailableItems() -> Set<BuiltinItem> {
        let entries = menuBarItems().map(\.entry)
        var result = Set<BuiltinItem>()
        for item in BuiltinItem.allCases {
            if item == .services {
                if usableServices().isEmpty { result.insert(item) }
                continue
            }
            guard let index = MenuMatch.find(item, in: entries) else { continue }
            if !entries[index].enabled { result.insert(item) }
        }
        return result
    }

    /// 读 Finder 的“服务”子菜单。返回的列表含分隔线与占位过滤后的项目
    static func serviceMenuItems() -> [FinderServiceItem] {
        guard let finder else { return [] }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        guard let bar = element(app, kAXMenuBarAttribute) else { return [] }

        // 找“服务”菜单项：位于 Finder 的应用菜单里，标识符语言无关
        var servicesItem: AXUIElement?
        outer: for top in children(bar).dropFirst() {
            for item in topLevelItems(of: top) {
                let id = string(item, "AXIdentifier") ?? ""
                let title = string(item, kAXTitleAttribute) ?? ""
                if id == "_NS:1101" || BuiltinItem.services.names.contains(title) {
                    servicesItem = item
                    break outer
                }
            }
        }
        guard let servicesItem else { return [] }

        let submenu = children(servicesItem).first { string($0, kAXRoleAttribute) == kAXMenuRole }
        let rawItems = submenu.map { children($0) } ?? children(servicesItem)

        var result: [FinderServiceItem] = []
        for child in rawItems {
            let role = string(child, kAXRoleAttribute) ?? ""
            let title = string(child, kAXTitleAttribute) ?? ""
            let id = string(child, "AXIdentifier") ?? ""

            if servicePlaceholderIDs.contains(id) {
                continue
            }
            if role != kAXMenuItemRole {
                // 分隔线等
                if role == "AXSeparator" || role == "AXMenuSeparator" {
                    result.append(FinderServiceItem(title: "", enabled: true, isSeparator: true, element: nil))
                }
                continue
            }
            if title.isEmpty {
                result.append(FinderServiceItem(title: "", enabled: true, isSeparator: true, element: nil))
                continue
            }
            let enabled = bool(child, kAXEnabledAttribute) ?? true
            result.append(FinderServiceItem(title: title, enabled: enabled, isSeparator: false, element: child))
        }
        return result
    }

    /// 当前真正可执行的服务项
    static func usableServices() -> [FinderServiceItem] {
        serviceMenuItems().filter { !$0.isSeparator && $0.enabled && !$0.title.isEmpty }
    }

    /// 按下指定标题的服务项
    @discardableResult
    static func pressService(titled title: String) -> Bool {
        guard let item = usableServices().first(where: { $0.title == title }), let element = item.element else {
            return false
        }
        return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }

    // MARK: - AX 読み出し

    private static let menuItemAttributes =
        [
            "AXIdentifier", kAXTitleAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdGlyphAttribute,
            kAXMenuItemCmdModifiersAttribute, kAXEnabledAttribute,
        ] as CFArray

    /// 一个顶层菜单的直接项目
    private static func topLevelItems(of top: AXUIElement) -> [AXUIElement] {
        children(top).flatMap { string($0, kAXRoleAttribute) == kAXMenuRole ? children($0) : [$0] }
    }

    /// 按顺序读出菜单栏全部菜单的项目。不按父菜单名称筛选，避免语言依赖
    private static func menuBarItems() -> [(element: AXUIElement, entry: MenuBarEntry)] {
        guard let finder else { return [] }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        guard let bar = element(app, kAXMenuBarAttribute) else { return [] }
        return children(bar).dropFirst()
            .flatMap { topLevelItems(of: $0) }
            .map { item in
                var raw: CFArray?
                AXUIElementCopyMultipleAttributeValues(item, menuItemAttributes, [], &raw)
                let values = (raw as? [AnyObject]) ?? []
                func at(_ i: Int) -> AnyObject? { i < values.count ? values[i] : nil }
                let char = at(2) as? String
                let glyph = at(3) as? Int
                return (
                    item,
                    MenuBarEntry(
                        identifier: at(0) as? String,
                        title: (at(1) as? String) ?? "",
                        cmdChar: char?.isEmpty == false ? char : nil,
                        cmdGlyph: glyph == 0 ? nil : glyph,
                        cmdModifiers: (at(4) as? Int) ?? 0,
                        enabled: (at(5) as? Bool) == true
                    )
                )
            }
    }

    /// 把窗口提到前面并激活 Finder。菜单栏项目作用于最前面的窗口
    static func bringToFront(_ window: AXUIElement?) {
        guard let finder else { return }
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        // macOS 14 之后要先交还自己持有的前台权
        NSApp.yieldActivation(to: finder)
        finder.activate()
    }

    // MARK: - AX 小工具

    private static func value(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    private static func string(_ e: AXUIElement, _ name: String) -> String? {
        value(e, name) as? String
    }

    private static func bool(_ e: AXUIElement, _ name: String) -> Bool? {
        value(e, name) as? Bool
    }

    private static func element(_ e: AXUIElement, _ name: String) -> AXUIElement? {
        guard let v = value(e, name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private static func parent(_ e: AXUIElement) -> AXUIElement? {
        element(e, kAXParentAttribute)
    }

    private static func children(_ e: AXUIElement) -> [AXUIElement] {
        (value(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }

    /// AXURL 是文件引用形式（file:///.file/id=…），转为路径
    private static func url(_ e: AXUIElement) -> String? {
        guard let v = value(e, kAXURLAttribute) as? NSURL else { return nil }
        return v.filePathURL?.path
    }

    /// 行内字段向下看两层，取第一个路径
    private static func urlInside(_ row: AXUIElement) -> String? {
        for cell in children(row) {
            if let path = url(cell) { return path }
            for field in children(cell) {
                if let path = url(field) { return path }
            }
        }
        return nil
    }
}
