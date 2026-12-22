import AppKit

// 自己的右键菜单。每次弹出时按当前场景的布局重建：
// 标准项通过按下 Finder 菜单栏执行，自定义项交给 Actions，动态项（打开方式/服务）在构建时生成子菜单。

/// 菜单项携带的数据：来源条目 id，以及动态生成的附加信息
final class MenuPayload: NSObject {
    let entryID: UUID
    let appPath: String?
    let openOther: Bool
    let serviceTitle: String?

    init(entryID: UUID, appPath: String? = nil, openOther: Bool = false, serviceTitle: String? = nil) {
        self.entryID = entryID
        self.appPath = appPath
        self.openOther = openOther
        self.serviceTitle = serviceTitle
    }
}

@MainActor
final class ContextMenu: NSObject {
    static let shared = ContextMenu()

    /// 弹出菜单的窗口。选中项目后先把它提到前面再执行
    private var window: AXUIElement?
    /// 当前打开的菜单
    private var openMenu: NSMenu?
    /// 打开期间是否有项目被选中
    private var chose = false

    private var pendingRequest: MenuRequest?
    /// 新的右键请求会递增，丢弃过期的等待/重试
    private var generation = 0

    // 构建菜单时捕获的上下文，供选中后执行使用
    private var currentContext: MenuContext?
    private var currentEntries: [MenuEntry] = []
    private var currentPaths: [String] = []
    private var currentFolder: String?

    /// 关闭当前菜单。Ocomenu 不是前台应用，点外面不会自动关闭
    func close() {
        openMenu?.cancelTracking()
    }

    /// 屏幕坐标（左上角为原点）上显示菜单
    func show(_ request: MenuRequest) {
        self.window = request.window
        pendingRequest = request
        generation += 1
        waitForFinder(until: Date().addingTimeInterval(0.5), waited: false, generation: generation)
    }

    /// 等 Finder 成为前台再读取可用的菜单栏项。切换应用后菜单栏启用状态可能稍有延迟，等过就多停一拍
    private func waitForFinder(until deadline: Date, waited: Bool, generation gen: Int) {
        guard gen == generation else { return }
        if FinderBridge.finder?.isActive == true || Date() >= deadline {
            DispatchQueue.main.asyncAfter(deadline: .now() + (waited ? 0.05 : 0)) { [weak self] in
                MainActor.assumeIsolated { self?.build(attempt: 0, generation: gen) }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            MainActor.assumeIsolated { self?.waitForFinder(until: deadline, waited: true, generation: gen) }
        }
    }

    private func build(attempt: Int = 0, generation gen: Int) {
        guard gen == generation, let request = pendingRequest else { return }
        let context = request.context

        let paths: [String]
        let folder: String?
        switch context {
        case .item:
            let selected = FinderBridge.selection()
            let name = request.itemName ?? ""
            var chosen = selected
            // 点选未选中的项目后 Finder 的选择可能还没更新；等它跟上再建菜单，避免用旧选择执行动作
            if !name.isEmpty, !selected.contains(where: { ($0 as NSString).lastPathComponent == name }) {
                if attempt < 8 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                        MainActor.assumeIsolated { self?.build(attempt: attempt + 1, generation: gen) }
                    }
                    return
                }
                if let clicked = request.clickedPath {
                    chosen = [clicked]
                } else {
                    let parent: String? =
                        request.window == nil ? FinderBridge.desktopFolderPath : FinderBridge.frontWindowFolder()
                    if let parent {
                        let candidate = (parent as NSString).appendingPathComponent(name)
                        if FileManager.default.fileExists(atPath: candidate) {
                            chosen = [candidate]
                        } else {
                            chosen = selected.isEmpty ? [] : selected
                        }
                    }
                    if chosen.isEmpty { chosen = selected }
                }
            }
            if chosen.isEmpty, let clicked = request.clickedPath { chosen = [clicked] }
            pendingRequest = nil
            paths = chosen
            folder = Self.workingDirectory(for: paths)
        case .background:
            pendingRequest = nil
            guard let current = FinderBridge.frontWindowFolder() else {
                log.error("could not resolve the front Finder window folder")
                NSSound.beep()
                return
            }
            folder = current
            paths = [current]
        case .desktop:
            pendingRequest = nil
            let desktop = FinderBridge.desktopFolderPath
            folder = desktop
            paths = [desktop]
        }

        currentContext = context
        currentPaths = paths
        currentFolder = folder

        let entries = Settings.layout(for: context)
        currentEntries = entries
        let services = FinderBridge.usableServices()
        let unavailable = FinderBridge.unavailableItems()

        let menu = NSMenu()
        menu.autoenablesItems = false
        let items = buildItems(
            entries: entries, context: context, paths: paths, folder: folder, unavailable: unavailable,
            services: services)
        for item in items { menu.addItem(item) }
        guard !menu.items.isEmpty else { return }

        popUp(menu, at: request.location, window: window)
    }

    /// 递归把条目变成菜单项；隐藏、条件不符、不可用、空子菜单都会被跳过，并清理多余分隔线
    private func buildItems(
        entries: [MenuEntry], context: MenuContext, paths: [String], folder: String?,
        unavailable: Set<BuiltinItem>, services: [FinderServiceItem]
    ) -> [NSMenuItem] {
        var result: [NSMenuItem] = []

        func addSeparator() {
            guard let last = result.last, !last.isSeparatorItem else { return }
            result.append(.separator())
        }

        for entry in entries where !entry.hidden {
            if let condition = entry.condition, !condition.matches(paths: paths, context: context) {
                continue
            }

            switch entry.content {
            case .separator:
                addSeparator()

            case .builtin(let item):
                if unavailable.contains(item) { continue }
                if item == .services {
                    let usable = services.filter { !$0.isSeparator && $0.enabled && !$0.title.isEmpty }
                    guard !usable.isEmpty else { continue }
                    let submenu = NSMenu()
                    submenu.autoenablesItems = false
                    for service in usable {
                        let item = NSMenuItem(
                            title: service.title, action: #selector(chooseService(_:)), keyEquivalent: "")
                        item.target = self
                        item.representedObject = MenuPayload(entryID: entry.id, serviceTitle: service.title)
                        submenu.addItem(item)
                    }
                    result.append(parentItem(title: item.label, image: image(for: entry), submenu: submenu))
                } else {
                    result.append(
                        makeItem(
                            title: item.label, image: image(for: entry),
                            payload: MenuPayload(entryID: entry.id)))
                }

            case .custom(let action):
                if action.kind == .openWithMenu {
                    guard let submenu = openWithSubmenu(entry: entry, paths: paths) else { continue }
                    result.append(parentItem(title: action.displayTitle, image: image(for: entry), submenu: submenu))
                } else {
                    result.append(
                        makeItem(
                            title: action.displayTitle, image: image(for: entry),
                            payload: MenuPayload(entryID: entry.id)))
                }

            case .submenu(let title, let children):
                let subItems = buildItems(
                    entries: children, context: context, paths: paths, folder: folder, unavailable: unavailable,
                    services: services)
                guard !subItems.isEmpty else { continue }
                let submenu = NSMenu()
                submenu.autoenablesItems = false
                for subItem in subItems { submenu.addItem(subItem) }
                let display = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? L.t("サブメニュー", "Submenu", "子菜单") : title
                result.append(parentItem(title: display, image: image(for: entry), submenu: submenu))
            }
        }

        while let last = result.last, last.isSeparatorItem { result.removeLast() }
        return result
    }

    /// 动态“打开方式”子菜单
    private func openWithSubmenu(entry: MenuEntry, paths: [String]) -> NSMenu? {
        let apps = FinderBridge.applications(forOpening: paths)
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for app in apps {
            let title = app.deletingPathExtension().lastPathComponent
            let icon = NSWorkspace.shared.icon(forFile: app.path)
            icon.size = NSSize(width: 16, height: 16)
            let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.image = icon
            item.representedObject = MenuPayload(entryID: entry.id, appPath: app.path)
            submenu.addItem(item)
        }
        if !apps.isEmpty { submenu.addItem(.separator()) }
        let other = NSMenuItem(title: L.otherApplication, action: #selector(choose(_:)), keyEquivalent: "")
        other.target = self
        other.representedObject = MenuPayload(entryID: entry.id, openOther: true)
        submenu.addItem(other)
        return submenu
    }

    private func makeItem(title: String, image: NSImage?, payload: MenuPayload) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = payload
        item.image = image
        return item
    }

    private func parentItem(title: String, image: NSImage?, submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = image
        item.submenu = submenu
        return item
    }

    /// 菜单弹出的锚点：不激活应用也能接收键盘输入（Esc / 方向键）
    private lazy var anchor: NSPanel = {
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }()

    private func popUp(_ menu: NSMenu, at location: CGPoint, window: AXUIElement?) {
        // AppKit 坐标原点在左下角，用主屏高度翻转
        let height = NSScreen.screens.first?.frame.height ?? 0
        let point = NSPoint(x: location.x, y: height - location.y)
        anchor.setFrameOrigin(point)
        anchor.makeKeyAndOrderFront(nil)
        defer { anchor.orderOut(nil) }
        openMenu = menu
        chose = false
        Interceptor.shared.menuIsOpen = true
        log.info("showing the menu, \(menu.items.count) rows")
        menu.popUp(positioning: nil, at: .zero, in: anchor.contentView)
        log.info("menu closed, chose=\(self.chose)")
        Interceptor.shared.menuIsOpen = false
        openMenu = nil
    }

    @objc private func choose(_ sender: NSMenuItem) {
        chose = true
        guard
            let payload = sender.representedObject as? MenuPayload,
            let entry = currentEntries.compactMap({ $0.findEntry(payload.entryID) }).first,
            let context = currentContext
        else { return }

        switch entry.content {
        case .builtin(let item):
            FinderBridge.bringToFront(window)
            // 等窗口真正到前面再按，否则菜单栏项还是禁用状态
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                if !FinderBridge.press(item) {
                    log.error("could not press \(item.rawValue, privacy: .public)")
                    NSSound.beep()
                }
            }

        case .custom(let action):
            FinderBridge.bringToFront(window)
            if action.kind == .openWithMenu {
                if payload.openOther {
                    Actions.openWithOther(paths: currentPaths)
                } else if let appPath = payload.appPath {
                    let open = CustomAction(kind: .openWith, title: action.displayTitle, value: appPath)
                    Actions.run(open, on: currentPaths, context: context, folder: currentFolder)
                }
            } else {
                log.info("custom item chosen, \(self.currentPaths.count) paths")
                Actions.run(action, on: currentPaths, context: context, folder: currentFolder)
            }

        case .submenu, .separator:
            break
        }
    }

    @objc private func chooseService(_ sender: NSMenuItem) {
        chose = true
        guard let payload = sender.representedObject as? MenuPayload, let title = payload.serviceTitle else {
            return
        }
        FinderBridge.bringToFront(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if !FinderBridge.pressService(titled: title) {
                log.error("could not press service")
                NSSound.beep()
            }
        }
    }

    // MARK: - 图标

    private func image(for entry: MenuEntry) -> NSImage? {
        if let icon = entry.icon, !icon.isEmpty,
            let image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        {
            return image
        }
        switch entry.content {
        case .builtin(let item):
            return NSImage(systemSymbolName: Self.symbol(item), accessibilityDescription: nil)
        case .custom(let action):
            if action.kind == .openWith, !action.value.isEmpty {
                let icon = NSWorkspace.shared.icon(forFile: action.value)
                icon.size = NSSize(width: 16, height: 16)
                return icon
            }
            return NSImage(systemSymbolName: Self.symbol(action.kind), accessibilityDescription: nil)
        case .submenu:
            return NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        case .separator:
            return nil
        }
    }

    /// 接近 Finder 右键菜单的图标
    static func symbol(_ item: BuiltinItem) -> String {
        switch item {
        case .open: return "arrow.up.forward.app"
        case .openInNewTab: return "plus.square.on.square"
        case .moveToTrash: return "trash"
        case .getInfo: return "info.circle"
        case .rename: return "pencil"
        case .compress: return "archivebox"
        case .duplicate: return "doc.on.doc"
        case .makeAlias: return "arrowshape.turn.up.right"
        case .quickLook: return "eye"
        case .copy: return "doc.on.clipboard"
        case .copyPath: return "link"
        case .share: return "square.and.arrow.up"
        case .newFolder: return "folder.badge.plus"
        case .newFolderWithSelection: return "folder.badge.plus"
        case .pasteItem: return "doc.on.clipboard"
        case .showViewOptions: return "slider.horizontal.3"
        case .services: return "gearshape.2"
        }
    }

    static func symbol(_ kind: CustomAction.Kind) -> String {
        switch kind {
        case .script: return "terminal"
        case .openWith: return "app"
        case .copyTo: return "folder.badge.plus"
        case .moveTo: return "folder"
        case .openWithMenu: return "arrow.up.forward.app"
        case .openInTerminal: return "terminal"
        case .newFile: return "doc.badge.plus"
        case .copyText: return "doc.on.clipboard"
        }
    }

    /// 项目所在的工作目录：文件夹取自身，文件取父目录
    static func workingDirectory(for paths: [String]) -> String? {
        guard let first = paths.first else { return nil }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: first, isDirectory: &isDirectory), isDirectory.boolValue {
            return first
        }
        return (first as NSString).deletingLastPathComponent
    }
}

/// 无边框面板默认不能成为按键窗口
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
