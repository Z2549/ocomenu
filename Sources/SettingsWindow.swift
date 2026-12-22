import AppKit
import UniformTypeIdentifiers

// 设置窗口。使用纯 AppKit 构建，不依赖 SwiftUI 宏插件，只用 Command Line Tools 也能编译。

private let formWidth: CGFloat = 532

// MARK: - 小工具

@MainActor
private func makeLabel(_ text: String, font: NSFont = .systemFont(ofSize: 13), color: NSColor = .labelColor)
    -> NSTextField
{
    let field = NSTextField(labelWithString: text)
    field.font = font
    field.textColor = color
    field.lineBreakMode = .byWordWrapping
    field.maximumNumberOfLines = 0
    field.translatesAutoresizingMaskIntoConstraints = false
    return field
}

@MainActor
private func makeCaption(_ text: String) -> NSTextField {
    makeLabel(text, font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
}

@MainActor
private func makeButton(_ title: String, target: AnyObject?, action: Selector) -> NSButton {
    let button = NSButton(title: title, target: target, action: action)
    button.bezelStyle = .rounded
    button.translatesAutoresizingMaskIntoConstraints = false
    return button
}

@MainActor
private func makeVStack(_ views: [NSView], spacing: CGFloat = 8, alignment: NSLayoutConstraint.Attribute = .leading)
    -> NSStackView
{
    let stack = NSStackView(views: views)
    stack.orientation = .vertical
    stack.alignment = alignment
    stack.spacing = spacing
    stack.translatesAutoresizingMaskIntoConstraints = false
    return stack
}

@MainActor
private func makeHStack(
    _ views: [NSView], spacing: CGFloat = 8, alignment: NSLayoutConstraint.Attribute = .centerY
) -> NSStackView {
    let stack = NSStackView(views: views)
    stack.orientation = .horizontal
    stack.alignment = alignment
    stack.spacing = spacing
    stack.translatesAutoresizingMaskIntoConstraints = false
    return stack
}

@MainActor
private func wrappedCaption(_ text: String, width: CGFloat) -> NSTextField {
    let field = makeCaption(text)
    field.maximumNumberOfLines = 0
    field.lineBreakMode = .byWordWrapping
    field.preferredMaxLayoutWidth = width
    field.widthAnchor.constraint(equalToConstant: width).isActive = true
    return field
}

@MainActor
private func showErrorAlert(_ message: String) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = message
    alert.addButton(withTitle: "OK")
    alert.runModal()
}

/// 管理附加在某个窗口上的 sheet 控制器，避免控制器被提前释放
@MainActor
private enum SheetHost {
    private static var active: [(UUID, NSWindowController)] = []

    static func present(_ controller: NSWindowController, on host: NSWindow) {
        guard let panel = controller.window else { return }
        let token = UUID()
        active.append((token, controller))
        host.beginSheet(panel) { _ in
            active.removeAll { $0.0 == token }
        }
    }
}

// MARK: - 窗口

@MainActor
final class SettingsWindowController: NSWindowController {
    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = L.settingsTitle
        window.minSize = NSSize(width: 820, height: 620)
        window.isReleasedWhenClosed = false
        window.contentView = SettingsRootView(hostWindow: window)
        self.init(window: window)
    }

    func show() {
        window?.center()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        // 前台化可能被拒绝，窗口本身一定提到最前
        window?.orderFrontRegardless()
        _ = Activation.check()
    }
}

@MainActor
private final class SettingsRootView: NSView {
    private let statusIcon = NSImageView()
    private let statusTitleLabel = makeLabel("", font: .systemFont(ofSize: 13, weight: .semibold))
    private let statusDetailLabel = makeCaption("")
    private var statusTimer: Timer?

    init(hostWindow: NSWindow) {
        super.init(frame: .zero)
        let tabView = NSTabView()
        tabView.translatesAutoresizingMaskIntoConstraints = false
        tabView.tabViewType = .topTabsBezelBorder

        let menuItem = NSTabViewItem(identifier: "menu")
        menuItem.label = L.menuTab
        menuItem.view = MenuTabView(hostWindow: hostWindow)

        let systemItem = NSTabViewItem(identifier: "system")
        systemItem.label = L.systemTab
        systemItem.view = SystemTabView()

        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = L.generalTab
        generalItem.view = GeneralTabView()

        tabView.addTabViewItem(menuItem)
        tabView.addTabViewItem(systemItem)
        tabView.addTabViewItem(generalItem)

        statusIcon.translatesAutoresizingMaskIntoConstraints = false
        statusIcon.imageScaling = .scaleProportionallyUpOrDown
        statusIcon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        statusIcon.heightAnchor.constraint(equalToConstant: 22).isActive = true
        statusTitleLabel.lineBreakMode = .byTruncatingTail
        statusDetailLabel.lineBreakMode = .byTruncatingMiddle
        statusTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusDetailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let texts = makeVStack([statusTitleLabel, statusDetailLabel], spacing: 2)
        let checkButton = makeButton(L.activationCheck, target: self, action: #selector(checkPressed))
        let refreshButton = makeButton(L.activationRefresh, target: self, action: #selector(refreshPressed))
        let buttons = makeHStack([checkButton, refreshButton], spacing: 8)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let bar = makeHStack([statusIcon, texts, spacer, buttons], spacing: 10)

        addSubview(bar)
        addSubview(tabView)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            tabView.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 10),
            tabView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            tabView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            tabView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])

        updateStatus()
        NotificationCenter.default.addObserver(
            self, selector: #selector(activationChanged), name: .activationChanged, object: nil)
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateStatus() }
        }
        RunLoop.main.add(timer, forMode: .common)
        statusTimer = timer
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateStatus() {
        let status = Activation.status()
        statusIcon.image = NSImage(systemSymbolName: status.symbolName, accessibilityDescription: nil)
        statusIcon.contentTintColor = status.color
        statusTitleLabel.stringValue = status.title
        statusTitleLabel.textColor = status.color
        statusDetailLabel.stringValue = status.detail
        statusDetailLabel.toolTip = status.detail
    }

    @objc private func activationChanged() {
        updateStatus()
    }

    @objc private func checkPressed() {
        _ = Activation.check()
        updateStatus()
    }

    @objc private func refreshPressed() {
        _ = Activation.refresh()
        updateStatus()
    }
}

// MARK: - 菜单编辑

@MainActor
private final class MenuTabView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private weak var hostWindow: NSWindow?
    private let contextControl = NSSegmentedControl()
    private let hintLabel: NSTextField
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private var context: MenuContext = .item
    private var entries: [MenuEntry] = []
    private var editButton: NSButton!
    private var duplicateButton: NSButton!
    private var deleteButton: NSButton!
    private var upButton: NSButton!
    private var downButton: NSButton!

    init(hostWindow: NSWindow) {
        self.hostWindow = hostWindow
        hintLabel = wrappedCaption(L.menuTabHint, width: 760)
        super.init(frame: .zero)
        buildUI()
        reload()
        NotificationCenter.default.addObserver(
            self, selector: #selector(layoutsChangedExternally), name: .layoutsImported, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func layoutsChangedExternally() {
        reload()
    }

    private func buildUI() {
        contextControl.segmentCount = MenuContext.allCases.count
        for (index, context) in MenuContext.allCases.enumerated() {
            contextControl.setLabel(context.label, forSegment: index)
        }
        contextControl.trackingMode = .selectOne
        contextControl.selectedSegment = 0
        contextControl.target = self
        contextControl.action = #selector(contextChanged)
        contextControl.translatesAutoresizingMaskIntoConstraints = false

        let top = makeHStack([contextControl], spacing: 8)
        hintLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 46
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.allowsMultipleSelection = false
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(editSelected)
        tableView.style = .inset

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder
        scrollView.documentView = tableView

        let addItem = makeButton(L.addItem, target: self, action: #selector(addItemPressed))
        let addSubmenu = makeButton(L.addSubmenu, target: self, action: #selector(addSubmenuPressed))
        let addSeparator = makeButton(L.addSeparator, target: self, action: #selector(addSeparatorPressed))
        editButton = makeButton(L.edit, target: self, action: #selector(editSelected))
        duplicateButton = makeButton(L.duplicateItem, target: self, action: #selector(duplicateSelected))
        deleteButton = makeButton(L.remove, target: self, action: #selector(deleteSelected))
        upButton = makeButton(L.moveUp, target: self, action: #selector(moveUpPressed))
        downButton = makeButton(L.moveDown, target: self, action: #selector(moveDownPressed))
        let resetButton = makeButton(L.resetToDefaults, target: self, action: #selector(resetPressed))

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let buttons = makeHStack(
            [
                addItem, addSubmenu, addSeparator, editButton, duplicateButton, deleteButton, upButton, downButton,
                spacer, resetButton,
            ], spacing: 6)
        buttons.distribution = .fill

        let stack = makeVStack([top, hintLabel, scrollView, buttons], spacing: 10)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            hintLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 220),
        ])
    }

    private func reload() {
        contextControl.selectedSegment = MenuContext.allCases.firstIndex(of: context) ?? 0
        entries = Settings.layout(for: context)
        tableView.reloadData()
        updateButtons()
    }

    private func persist() {
        Settings.setLayout(entries, for: context)
        tableView.reloadData()
        updateButtons()
    }

    private func select(entryID: UUID?) {
        guard let entryID, let index = entries.firstIndex(where: { $0.id == entryID }) else {
            tableView.deselectAll(nil)
            updateButtons()
            return
        }
        tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        tableView.scrollRowToVisible(index)
        updateButtons()
    }

    private func selectedIndex() -> Int? {
        let row = tableView.selectedRow
        guard row >= 0, row < entries.count else { return nil }
        return row
    }

    private func updateButtons() {
        guard let index = selectedIndex() else {
            editButton.isEnabled = false
            duplicateButton.isEnabled = false
            deleteButton.isEnabled = false
            upButton.isEnabled = false
            downButton.isEnabled = false
            return
        }
        let entry = entries[index]
        switch entry.content {
        case .builtin:
            editButton.isEnabled = false
            duplicateButton.isEnabled = false
            deleteButton.isEnabled = false
        case .separator:
            editButton.isEnabled = false
            duplicateButton.isEnabled = false
            deleteButton.isEnabled = true
        case .custom, .submenu:
            editButton.isEnabled = true
            duplicateButton.isEnabled = true
            deleteButton.isEnabled = true
        }
        upButton.isEnabled = index > 0
        downButton.isEnabled = index < entries.count - 1
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = entries[row]
        let view = EntryRowView(entry: entry)
        view.onToggle = { [weak self] isOn in
            self?.setHidden(!isOn, entryID: entry.id)
        }
        return view
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }

    // MARK: 操作

    @objc private func contextChanged() {
        let index = contextControl.selectedSegment
        guard index >= 0, index < MenuContext.allCases.count else { return }
        context = MenuContext.allCases[index]
        tableView.deselectAll(nil)
        reload()
    }

    private func setHidden(_ hidden: Bool, entryID: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else { return }
        entries[index].hidden = hidden
        persist()
        select(entryID: entryID)
    }

    @objc private func addItemPressed() {
        let entry = MenuEntry(.custom(CustomAction(kind: .script)))
        guard let hostWindow else { return }
        let controller = ActionEditorController(entry: entry, context: context, isNew: true) { [weak self] saved in
            guard let self else { return }
            self.entries.append(saved)
            self.persist()
            self.select(entryID: saved.id)
        }
        SheetHost.present(controller, on: hostWindow)
    }

    @objc private func addSubmenuPressed() {
        let entry = MenuEntry(.submenu(title: "", children: []))
        guard let hostWindow else { return }
        let controller = SubmenuEditorController(entry: entry, context: context, isNew: true) { [weak self] saved in
            guard let self else { return }
            self.entries.append(saved)
            self.persist()
            self.select(entryID: saved.id)
        }
        SheetHost.present(controller, on: hostWindow)
    }

    @objc private func addSeparatorPressed() {
        let entry = MenuEntry(.separator)
        entries.append(entry)
        persist()
        select(entryID: entry.id)
    }

    @objc private func editSelected() {
        guard let index = selectedIndex(), let hostWindow else { return }
        let entry = entries[index]
        switch entry.content {
        case .custom:
            let controller = ActionEditorController(entry: entry, context: context, isNew: false) {
                [weak self] saved in
                guard let self, let index = self.entries.firstIndex(where: { $0.id == saved.id }) else { return }
                self.entries[index] = saved
                self.persist()
                self.select(entryID: saved.id)
            }
            SheetHost.present(controller, on: hostWindow)
        case .submenu:
            let controller = SubmenuEditorController(entry: entry, context: context, isNew: false) {
                [weak self] saved in
                guard let self, let index = self.entries.firstIndex(where: { $0.id == saved.id }) else { return }
                self.entries[index] = saved
                self.persist()
                self.select(entryID: saved.id)
            }
            SheetHost.present(controller, on: hostWindow)
        case .builtin, .separator:
            NSSound.beep()
        }
    }

    @objc private func duplicateSelected() {
        guard let index = selectedIndex() else { return }
        let entry = entries[index]
        switch entry.content {
        case .custom, .submenu:
            let copy = entry.duplicated()
            entries.insert(copy, at: index + 1)
            persist()
            select(entryID: copy.id)
        case .builtin, .separator:
            NSSound.beep()
        }
    }

    @objc private func deleteSelected() {
        guard let index = selectedIndex() else { return }
        if case .builtin = entries[index].content {
            NSSound.beep()
            return
        }
        entries.remove(at: index)
        persist()
        tableView.deselectAll(nil)
        updateButtons()
    }

    @objc private func moveUpPressed() {
        guard let index = selectedIndex(), index > 0 else { return }
        let id = entries[index].id
        entries.swapAt(index, index - 1)
        persist()
        select(entryID: id)
    }

    @objc private func moveDownPressed() {
        guard let index = selectedIndex(), index < entries.count - 1 else { return }
        let id = entries[index].id
        entries.swapAt(index, index + 1)
        persist()
        select(entryID: id)
    }

    @objc private func resetPressed() {
        entries = MenuLayout.reset(entries, context: context)
        persist()
        tableView.deselectAll(nil)
        updateButtons()
    }
}

/// 设置界面里菜单图标
@MainActor
private func iconImage(for entry: MenuEntry) -> NSImage? {
    if let icon = entry.icon, !icon.isEmpty, let image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) {
        return image
    }
    switch entry.content {
    case .builtin(let item):
        return NSImage(systemSymbolName: ContextMenu.symbol(item), accessibilityDescription: nil)
    case .custom(let action):
        if action.kind == .openWith, !action.value.isEmpty {
            let icon = NSWorkspace.shared.icon(forFile: action.value)
            icon.size = NSSize(width: 18, height: 18)
            return icon
        }
        return NSImage(systemSymbolName: ContextMenu.symbol(action.kind), accessibilityDescription: nil)
    case .submenu:
        return NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
    case .separator:
        return NSImage(systemSymbolName: "minus", accessibilityDescription: nil)
    }
}

@MainActor
private func entrySubtitle(for entry: MenuEntry) -> String {
    var parts: [String] = []
    switch entry.content {
    case .builtin:
        parts.append(L.builtinSubtitle)
    case .custom(let action):
        parts.append(L.kindLabel(action.kind))
        if action.kind == .openWith, !action.value.isEmpty {
            parts.append((action.value as NSString).lastPathComponent)
        }
        if action.kind == .newFile, !action.value.isEmpty {
            parts.append((action.value as NSString).lastPathComponent)
        }
    case .submenu(_, let children):
        parts.append(L.submenuSummary(children.count))
    case .separator:
        break
    }
    if let condition = entry.condition, !condition.isEmpty {
        parts.append(L.conditionTitle + " · " + condition.summary)
    }
    return parts.joined(separator: " · ")
}

@MainActor
private final class EntryRowView: NSView {
    var onToggle: ((Bool) -> Void)?
    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)

    init(entry: MenuEntry) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.image = iconImage(for: entry)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.widthAnchor.constraint(equalToConstant: 20).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 20).isActive = true

        let titleLabel = makeLabel(entry.displayTitle, font: .systemFont(ofSize: 13))
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        let subtitleLabel = makeCaption(entrySubtitle(for: entry))
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.maximumNumberOfLines = 1
        let textStack = makeVStack([titleLabel, subtitleLabel], spacing: 1)

        checkbox.state = entry.hidden ? .off : .on
        checkbox.target = self
        checkbox.action = #selector(toggled)
        checkbox.translatesAutoresizingMaskIntoConstraints = false
        if case .separator = entry.content {
            checkbox.isHidden = true
        }
        NSLayoutConstraint.activate([
            checkbox.widthAnchor.constraint(equalToConstant: 18),
        ])

        let row = makeHStack([checkbox, iconView, textStack], spacing: 8)
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            row.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 2),
            textStack.widthAnchor.constraint(greaterThanOrEqualToConstant: 100),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func toggled() {
        onToggle?(checkbox.state == .on)
    }
}

/// 仅用于子菜单子项列表的行
@MainActor
private final class ChildRowView: NSView {
    init(entry: MenuEntry) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let iconView = NSImageView()
        iconView.image = iconImage(for: entry)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.widthAnchor.constraint(equalToConstant: 18).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 18).isActive = true
        let titleLabel = makeLabel(entry.displayTitle, font: .systemFont(ofSize: 13))
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        let subtitleLabel = makeCaption(entrySubtitle(for: entry))
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.maximumNumberOfLines = 1
        let textStack = makeVStack([titleLabel, subtitleLabel], spacing: 1)
        let row = makeHStack([iconView, textStack], spacing: 8)
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            row.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 2),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - 显示条件表单

@MainActor
private final class ConditionFormView: NSView {
    private let onlyFilesCheck: NSButton
    private let onlyFoldersCheck: NSButton
    private let extensionsField = NSTextField()
    private let minField = NSTextField()
    private let maxField = NSTextField()

    init(condition: MenuCondition?, width: CGFloat) {
        onlyFilesCheck = NSButton(checkboxWithTitle: L.onlyFiles, target: nil, action: nil)
        onlyFoldersCheck = NSButton(checkboxWithTitle: L.onlyFolders, target: nil, action: nil)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let current = condition ?? MenuCondition()
        onlyFilesCheck.state = current.kinds.contains(.file) ? .on : .off
        onlyFoldersCheck.state = current.kinds.contains(.folder) ? .on : .off

        for field in [extensionsField, minField, maxField] {
            field.translatesAutoresizingMaskIntoConstraints = false
            field.controlSize = .regular
        }
        extensionsField.stringValue = MenuCondition.formatExtensions(current.extensions)
        extensionsField.placeholderString = "zip, txt, pdf"
        minField.stringValue = current.minCount.map(String.init) ?? ""
        maxField.stringValue = current.maxCount.map(String.init) ?? ""
        minField.placeholderString = L.t("制限なし", "Any", "不限")
        maxField.placeholderString = L.t("制限なし", "Any", "不限")
        NSLayoutConstraint.activate([
            extensionsField.widthAnchor.constraint(equalToConstant: width),
            minField.widthAnchor.constraint(equalToConstant: 70),
            maxField.widthAnchor.constraint(equalToConstant: 70),
        ])

        let heading = makeLabel(L.conditionTitle, font: .systemFont(ofSize: 12, weight: .semibold))
        let hint = wrappedCaption(L.conditionHint, width: width)
        let checks = makeHStack([onlyFilesCheck, onlyFoldersCheck], spacing: 16)
        let countRow = makeHStack(
            [makeCaption(L.minCountLabel), minField, makeCaption(L.maxCountLabel), maxField], spacing: 8)

        let stack = makeVStack(
            [heading, hint, checks, makeCaption(L.extensionsLabel), extensionsField, countRow], spacing: 6)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            widthAnchor.constraint(equalToConstant: width),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func read() -> (condition: MenuCondition?, error: String?) {
        var kinds = Set<MenuCondition.ItemKind>()
        if onlyFilesCheck.state == .on { kinds.insert(.file) }
        if onlyFoldersCheck.state == .on { kinds.insert(.folder) }
        let extensions = MenuCondition.parseExtensions(extensionsField.stringValue)
        var minCount: Int?
        var maxCount: Int?
        let minText = minField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let maxText = maxField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !minText.isEmpty {
            guard let value = Int(minText), value >= 0 else { return (nil, L.invalidNumber) }
            minCount = value
        }
        if !maxText.isEmpty {
            guard let value = Int(maxText), value >= 0 else { return (nil, L.invalidNumber) }
            maxCount = value
        }
        let condition = MenuCondition(
            kinds: kinds, extensions: extensions, minCount: minCount, maxCount: maxCount)
        return (condition.isEmpty ? nil : condition, nil)
    }
}

/// 图标选择器。返回当前选中的 SF Symbol，默认项为 nil
@MainActor
private final class IconPicker {
    let popup = NSPopUpButton()
    private var symbols: [String?] = []

    init(current: String?) {
        popup.translatesAutoresizingMaskIntoConstraints = false
        symbols = IconCatalog.choices.map(\.symbol)
        for (index, choice) in IconCatalog.choices.enumerated() {
            popup.addItem(withTitle: choice.label)
            if let symbol = choice.symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
                image.size = NSSize(width: 16, height: 16)
                popup.item(at: index)?.image = image
            }
        }
        if let current, !current.isEmpty, !symbols.contains(where: { $0 == current }) {
            symbols.append(current)
            popup.addItem(withTitle: current)
            if let image = NSImage(systemSymbolName: current, accessibilityDescription: nil) {
                image.size = NSSize(width: 16, height: 16)
                popup.item(at: symbols.count - 1)?.image = image
            }
        }
        if let current, let index = symbols.firstIndex(where: { $0 == current }) {
            popup.selectItem(at: index)
        } else {
            popup.selectItem(at: 0)
        }
    }

    var selected: String? {
        let index = popup.indexOfSelectedItem
        guard index >= 0, index < symbols.count else { return nil }
        return symbols[index]
    }
}

// MARK: - 自定义项目编辑器

@MainActor
private final class ActionEditorController: NSWindowController {
    private let originalEntry: MenuEntry
    private let context: MenuContext
    private let isNew: Bool
    private let onSave: (MenuEntry) -> Void

    private let kindPopup = NSPopUpButton()
    private let titleField = NSTextField()
    private let iconPicker: IconPicker
    private let valueStack = NSStackView()
    private let errorLabel: NSTextField
    private var conditionForm: ConditionFormView?
    private var scriptView: NSTextView?
    private var runInTerminalCheck: NSButton?
    private var textValueField: NSTextField?
    private var pathLabel: NSTextField?

    private var currentKind: CustomAction.Kind
    private var currentPath: String
    private var currentRunInTerminal: Bool
    private var chooserDirectories = false
    private var chooserApplicationsOnly = false
    private var rootStack: NSStackView!

    init(entry: MenuEntry, context: MenuContext, isNew: Bool, onSave: @escaping (MenuEntry) -> Void) {
        self.originalEntry = entry
        self.context = context
        self.isNew = isNew
        self.onSave = onSave
        var action = CustomAction(kind: .script)
        if case .custom(let stored) = entry.content { action = stored }
        currentKind = action.kind
        currentPath = action.value
        currentRunInTerminal = action.runInTerminal
        iconPicker = IconPicker(current: entry.icon)
        errorLabel = makeLabel("", font: .systemFont(ofSize: 12), color: .systemRed)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 600), styleMask: [.titled],
            backing: .buffered, defer: false)
        panel.title = isNew ? L.editorNewItem : L.editorEditItem
        panel.isReleasedWhenClosed = false
        super.init(window: panel)
        buildUI(initialAction: action)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildUI(initialAction: CustomAction) {
        guard let panel = window else { return }

        for kind in CustomAction.Kind.allCases {
            kindPopup.addItem(withTitle: L.kindLabel(kind))
        }
        kindPopup.selectItem(at: CustomAction.Kind.allCases.firstIndex(of: currentKind) ?? 0)
        kindPopup.target = self
        kindPopup.action = #selector(kindChanged(_:))
        titleField.stringValue = initialAction.title
        titleField.placeholderString = L.title

        valueStack.orientation = .vertical
        valueStack.alignment = .leading
        valueStack.spacing = 8
        valueStack.translatesAutoresizingMaskIntoConstraints = false
        valueStack.widthAnchor.constraint(equalToConstant: formWidth).isActive = true

        errorLabel.maximumNumberOfLines = 2
        errorLabel.widthAnchor.constraint(equalToConstant: formWidth).isActive = true

        var sections: [NSView] = [
            fieldRow(L.kind, kindPopup),
            fieldRow(L.title, titleField),
            fieldRow(L.iconLabel, iconPicker.popup),
            valueStack,
        ]
        if context == .item {
            let form = ConditionFormView(condition: originalEntry.condition, width: formWidth)
            conditionForm = form
            sections.append(form)
        }
        sections.append(errorLabel)

        let cancel = makeButton(L.cancel, target: self, action: #selector(cancelPressed))
        let save = makeButton(L.save, target: self, action: #selector(savePressed))
        cancel.keyEquivalent = "\u{1b}"
        save.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let buttonRow = makeHStack([spacer, cancel, save], spacing: 8)
        buttonRow.distribution = .fill
        buttonRow.widthAnchor.constraint(equalToConstant: formWidth).isActive = true
        sections.append(buttonRow)

        rootStack = makeVStack(sections, spacing: 12)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 580, height: 600))
        container.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            rootStack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 24),
            rootStack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -24),
            rootStack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -20),
        ])
        rootStack.detachesHiddenViews = true
        panel.contentView = container

        rebuildValueControls(initialValue: initialAction.value)
        resizeToFit()
    }

    private func fieldRow(_ title: String, _ control: NSView) -> NSStackView {
        let heading = makeCaption(title)
        control.translatesAutoresizingMaskIntoConstraints = false
        control.widthAnchor.constraint(equalToConstant: formWidth).isActive = true
        return makeVStack([heading, control], spacing: 4)
    }

    private func resizeToFit() {
        guard let panel = window, let container = panel.contentView else { return }
        container.layoutSubtreeIfNeeded()
        let fit = rootStack.fittingSize
        panel.setContentSize(NSSize(width: 580, height: max(260, fit.height + 40)))
    }

    private func clearValueStack() {
        for view in valueStack.arrangedSubviews {
            valueStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        scriptView = nil
        runInTerminalCheck = nil
        textValueField = nil
        pathLabel = nil
    }

    private func rebuildValueControls(initialValue: String) {
        clearValueStack()
        switch currentKind {
        case .script:
            currentPath = initialValue
            valueStack.addArrangedSubview(wrappedCaption(L.scriptHint, width: formWidth))
            valueStack.addArrangedSubview(wrappedCaption(L.placeholderHint, width: formWidth))

            let scroll = NSScrollView()
            scroll.translatesAutoresizingMaskIntoConstraints = false
            scroll.hasVerticalScroller = true
            scroll.borderType = .bezelBorder
            let textView = NSTextView()
            textView.isRichText = false
            textView.allowsUndo = true
            textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            textView.isVerticallyResizable = true
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            textView.textContainerInset = NSSize(width: 4, height: 4)
            textView.minSize = NSSize(width: 0, height: 0)
            textView.maxSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.containerSize = NSSize(
                width: formWidth, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.widthTracksTextView = true
            textView.string = initialValue
            scroll.documentView = textView
            NSLayoutConstraint.activate([
                scroll.widthAnchor.constraint(equalToConstant: formWidth),
                scroll.heightAnchor.constraint(equalToConstant: 170),
            ])
            valueStack.addArrangedSubview(scroll)
            scriptView = textView

            let check = NSButton(checkboxWithTitle: L.runInTerminal, target: nil, action: nil)
            check.state = currentRunInTerminal ? .on : .off
            runInTerminalCheck = check
            valueStack.addArrangedSubview(check)
            currentPath = ""

        case .openWith:
            chooserDirectories = false
            chooserApplicationsOnly = true
            currentPath = initialValue
            valueStack.addArrangedSubview(wrappedCaption(L.t("アプリケーションを選択してください", "Choose an application.", "请选择应用程序。"), width: formWidth))
            valueStack.addArrangedSubview(pathChooserRow())

        case .copyTo, .moveTo:
            chooserDirectories = true
            chooserApplicationsOnly = false
            currentPath = initialValue
            valueStack.addArrangedSubview(wrappedCaption(L.folder, width: formWidth))
            valueStack.addArrangedSubview(pathChooserRow())

        case .newFile:
            chooserDirectories = false
            chooserApplicationsOnly = false
            currentPath = initialValue
            valueStack.addArrangedSubview(wrappedCaption(L.newFileHint, width: formWidth))
            valueStack.addArrangedSubview(pathChooserRow(chooseTitle: L.templateLabel))

        case .copyText:
            currentPath = ""
            valueStack.addArrangedSubview(wrappedCaption(L.copyTextHint, width: formWidth))
            let field = NSTextField()
            field.translatesAutoresizingMaskIntoConstraints = false
            field.stringValue = initialValue
            field.widthAnchor.constraint(equalToConstant: formWidth).isActive = true
            textValueField = field
            valueStack.addArrangedSubview(makeCaption(L.copyTextLabel))
            valueStack.addArrangedSubview(field)

        case .openWithMenu:
            currentPath = ""
            valueStack.addArrangedSubview(wrappedCaption(L.openWithMenuHint, width: formWidth))

        case .openInTerminal:
            currentPath = ""
            valueStack.addArrangedSubview(wrappedCaption(L.openInTerminalHint, width: formWidth))
        }
    }

    private func pathChooserRow(chooseTitle: String = L.choose) -> NSView {
        let label = makeLabel(currentPath.isEmpty ? L.notSet : currentPath, font: .systemFont(ofSize: 12))
        label.textColor = currentPath.isEmpty ? .secondaryLabelColor : .labelColor
        label.lineBreakMode = .byTruncatingMiddle
        label.maximumNumberOfLines = 1
        label.cell?.truncatesLastVisibleLine = true
        label.toolTip = currentPath
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        pathLabel = label

        let choose = makeButton(chooseTitle, target: self, action: #selector(choosePath(_:)))
        let row = makeHStack([label, choose], spacing: 8)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.widthAnchor.constraint(equalToConstant: formWidth).isActive = true
        return row
    }

    private func updateError(_ message: String?) {
        errorLabel.stringValue = message ?? ""
        if message != nil { resizeToFit() }
    }

    @objc private func kindChanged(_ sender: NSPopUpButton) {
        let index = sender.indexOfSelectedItem
        guard index >= 0, index < CustomAction.Kind.allCases.count else { return }
        currentKind = CustomAction.Kind.allCases[index]
        currentPath = ""
        currentRunInTerminal = false
        rebuildValueControls(initialValue: "")
        updateError(nil)
        resizeToFit()
    }

    @objc private func choosePath(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = chooserDirectories
        panel.canChooseFiles = !chooserDirectories
        panel.allowsMultipleSelection = false
        if chooserApplicationsOnly {
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.allowedContentTypes = [.application]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        currentPath = url.path
        pathLabel?.stringValue = url.path
        pathLabel?.textColor = .labelColor
        pathLabel?.toolTip = url.path
        if titleField.stringValue.trimmingCharacters(in: .whitespaces).isEmpty {
            switch currentKind {
            case .openWith:
                titleField.stringValue = url.deletingPathExtension().lastPathComponent
            case .copyTo, .moveTo:
                titleField.stringValue = L.kindLabel(currentKind) + ": " + url.lastPathComponent
            default:
                break
            }
        }
        updateError(nil)
    }

    @objc private func cancelPressed() {
        closeSheet()
    }

    @objc private func savePressed() {
        let title = titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var value = ""
        var runInTerminal = false

        switch currentKind {
        case .script:
            value = scriptView?.string ?? ""
            runInTerminal = runInTerminalCheck?.state == .on
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                updateError(L.valueRequired)
                return
            }
        case .openWith, .copyTo, .moveTo:
            value = currentPath
            if value.isEmpty {
                updateError(L.valueRequired)
                return
            }
        case .newFile:
            value = currentPath
            if value.isEmpty {
                updateError(L.templateMissing)
                return
            }
        case .copyText:
            value = textValueField?.stringValue ?? ""
            if value.isEmpty {
                updateError(L.valueRequired)
                return
            }
        case .openWithMenu, .openInTerminal:
            value = ""
        }

        var condition: MenuCondition?
        if let conditionForm {
            let parsed = conditionForm.read()
            if let message = parsed.error {
                updateError(message)
                return
            }
            condition = parsed.condition
        }

        let action = CustomAction(kind: currentKind, title: title, value: value, runInTerminal: runInTerminal)
        let saved = MenuEntry(
            id: originalEntry.id, .custom(action), hidden: originalEntry.hidden, icon: iconPicker.selected,
            condition: condition)
        onSave(saved)
        closeSheet()
    }

    private func closeSheet() {
        guard let panel = window else { return }
        if let parent = panel.sheetParent {
            parent.endSheet(panel)
        } else {
            panel.close()
        }
    }
}

// MARK: - 子菜单编辑器

@MainActor
private final class SubmenuEditorController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let originalEntry: MenuEntry
    private let context: MenuContext
    private let isNew: Bool
    private let onSave: (MenuEntry) -> Void

    private let titleField = NSTextField()
    private let iconPicker: IconPicker
    private let errorLabel: NSTextField
    private var conditionForm: ConditionFormView?
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private var editButton: NSButton!
    private var deleteButton: NSButton!
    private var upButton: NSButton!
    private var downButton: NSButton!
    private var children: [MenuEntry] = []
    private var rootStack: NSStackView!

    init(entry: MenuEntry, context: MenuContext, isNew: Bool, onSave: @escaping (MenuEntry) -> Void) {
        self.originalEntry = entry
        self.context = context
        self.isNew = isNew
        self.onSave = onSave
        var title = ""
        if case .submenu(let storedTitle, let storedChildren) = entry.content {
            title = storedTitle
            children = storedChildren
        }
        iconPicker = IconPicker(current: entry.icon)
        errorLabel = makeLabel("", font: .systemFont(ofSize: 12), color: .systemRed)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 620), styleMask: [.titled],
            backing: .buffered, defer: false)
        panel.title = isNew ? L.editorNewSubmenu : L.editorEditSubmenu
        panel.isReleasedWhenClosed = false
        super.init(window: panel)
        titleField.stringValue = title
        titleField.placeholderString = L.submenuTitleLabel
        buildUI()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildUI() {
        guard let panel = window else { return }
        let width: CGFloat = 572

        titleField.translatesAutoresizingMaskIntoConstraints = false
        titleField.widthAnchor.constraint(equalToConstant: width).isActive = true
        iconPicker.popup.widthAnchor.constraint(equalToConstant: width).isActive = true

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("child"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 46
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.allowsMultipleSelection = false
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(editChild)
        tableView.style = .inset

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.documentView = tableView
        scrollView.widthAnchor.constraint(equalToConstant: width).isActive = true
        scrollView.heightAnchor.constraint(equalToConstant: 210).isActive = true

        let addChild = makeButton(L.addChild, target: self, action: #selector(addChild))
        editButton = makeButton(L.edit, target: self, action: #selector(editChild))
        deleteButton = makeButton(L.remove, target: self, action: #selector(deleteChild))
        upButton = makeButton(L.moveUp, target: self, action: #selector(moveChildUp))
        downButton = makeButton(L.moveDown, target: self, action: #selector(moveChildDown))
        let childButtons = makeHStack(
            [addChild, editButton, deleteButton, upButton, downButton], spacing: 6)
        childButtons.widthAnchor.constraint(equalToConstant: width).isActive = true

        errorLabel.maximumNumberOfLines = 2
        errorLabel.widthAnchor.constraint(equalToConstant: width).isActive = true

        var sections: [NSView] = [
            fieldRow(L.submenuTitleLabel, titleField, width: width),
            fieldRow(L.iconLabel, iconPicker.popup, width: width),
        ]
        if context == .item {
            let form = ConditionFormView(condition: originalEntry.condition, width: width)
            conditionForm = form
            sections.append(form)
        }
        sections.append(makeCaption(L.submenuChildrenLabel))
        sections.append(scrollView)
        sections.append(childButtons)
        sections.append(errorLabel)

        let cancel = makeButton(L.cancel, target: self, action: #selector(cancelPressed))
        let save = makeButton(L.save, target: self, action: #selector(savePressed))
        cancel.keyEquivalent = "\u{1b}"
        save.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let buttonRow = makeHStack([spacer, cancel, save], spacing: 8)
        buttonRow.widthAnchor.constraint(equalToConstant: width).isActive = true
        sections.append(buttonRow)

        rootStack = makeVStack(sections, spacing: 10)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 620, height: 620))
        container.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            rootStack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 24),
            rootStack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -24),
            rootStack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -20),
        ])
        panel.contentView = container
        resizeToFit()
        updateButtons()
    }

    private func fieldRow(_ title: String, _ control: NSView, width: CGFloat) -> NSStackView {
        let heading = makeCaption(title)
        return makeVStack([heading, control], spacing: 4)
    }

    private func resizeToFit() {
        guard let panel = window, let container = panel.contentView else { return }
        container.layoutSubtreeIfNeeded()
        let fit = rootStack.fittingSize
        panel.setContentSize(NSSize(width: 620, height: max(320, fit.height + 40)))
    }

    private func updateError(_ message: String?) {
        errorLabel.stringValue = message ?? ""
        if message != nil { resizeToFit() }
    }

    private func updateButtons() {
        let row = tableView.selectedRow
        let hasSelection = row >= 0 && row < children.count
        editButton.isEnabled = hasSelection
        deleteButton.isEnabled = hasSelection
        upButton.isEnabled = hasSelection && row > 0
        downButton.isEnabled = hasSelection && row < children.count - 1
    }

    private func selectChild(id: UUID?) {
        guard let id, let index = children.firstIndex(where: { $0.id == id }) else {
            tableView.deselectAll(nil)
            updateButtons()
            return
        }
        tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        tableView.scrollRowToVisible(index)
        updateButtons()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { children.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        ChildRowView(entry: children[row])
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }

    @objc private func addChild() {
        guard let panel = window else { return }
        let entry = MenuEntry(.custom(CustomAction(kind: .script)))
        let controller = ActionEditorController(entry: entry, context: context, isNew: true) { [weak self] saved in
            guard let self else { return }
            self.children.append(saved)
            self.tableView.reloadData()
            self.selectChild(id: saved.id)
            self.resizeToFit()
        }
        SheetHost.present(controller, on: panel)
    }

    @objc private func editChild() {
        let row = tableView.selectedRow
        guard row >= 0, row < children.count, let panel = window else { return }
        let entry = children[row]
        let controller = ActionEditorController(entry: entry, context: context, isNew: false) {
            [weak self] saved in
            guard let self, let index = self.children.firstIndex(where: { $0.id == saved.id }) else { return }
            self.children[index] = saved
            self.tableView.reloadData()
            self.selectChild(id: saved.id)
        }
        SheetHost.present(controller, on: panel)
    }

    @objc private func deleteChild() {
        let row = tableView.selectedRow
        guard row >= 0, row < children.count else { return }
        children.remove(at: row)
        tableView.reloadData()
        tableView.deselectAll(nil)
        updateButtons()
    }

    @objc private func moveChildUp() {
        let row = tableView.selectedRow
        guard row > 0, row < children.count else { return }
        let id = children[row].id
        children.swapAt(row, row - 1)
        tableView.reloadData()
        selectChild(id: id)
    }

    @objc private func moveChildDown() {
        let row = tableView.selectedRow
        guard row >= 0, row < children.count - 1 else { return }
        let id = children[row].id
        children.swapAt(row, row + 1)
        tableView.reloadData()
        selectChild(id: id)
    }

    @objc private func cancelPressed() {
        guard let panel = window else { return }
        if let parent = panel.sheetParent {
            parent.endSheet(panel)
        } else {
            panel.close()
        }
    }

    @objc private func savePressed() {
        guard !children.isEmpty else {
            updateError(L.t("サブメニューには項目が1つ以上必要です", "A submenu needs at least one item.", "子菜单至少需要一个项目"))
            return
        }
        var condition: MenuCondition?
        if let conditionForm {
            let parsed = conditionForm.read()
            if let message = parsed.error {
                updateError(message)
                return
            }
            condition = parsed.condition
        }
        let title = titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = MenuEntry(
            id: originalEntry.id, .submenu(title: title, children: children), hidden: originalEntry.hidden,
            icon: iconPicker.selected, condition: condition)
        onSave(saved)
        guard let panel = window else { return }
        if let parent = panel.sheetParent {
            parent.endSheet(panel)
        } else {
            panel.close()
        }
    }
}

// MARK: - 系统项

@MainActor
private final class SystemTabView: NSView {
    private let extensionsStack = NSStackView()
    private let quickActionsStack = NSStackView()
    private let servicesStack = NSStackView()
    private let errorLabel: NSTextField

    override init(frame frameRect: NSRect) {
        errorLabel = makeLabel("", font: .systemFont(ofSize: 12), color: .systemRed)
        super.init(frame: frameRect)
        buildUI()
        reloadAll()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildUI() {
        for stack in [extensionsStack, quickActionsStack, servicesStack] {
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 4
            stack.translatesAutoresizingMaskIntoConstraints = false
        }
        let refresh = makeButton(L.refresh, target: self, action: #selector(refreshPressed))
        let header = makeHStack(
            [makeLabel(L.finderExtensions, font: .systemFont(ofSize: 13, weight: .semibold)), refresh], spacing: 8)
        let extHint = wrappedCaption(L.finderExtensionsHint, width: 780)
        let quickHeader = makeLabel(L.quickActions, font: .systemFont(ofSize: 13, weight: .semibold))
        let quickHint = wrappedCaption(L.quickActionsHint, width: 780)
        let serviceHeader = makeLabel(L.services, font: .systemFont(ofSize: 13, weight: .semibold))
        let serviceHint = wrappedCaption(L.servicesHint, width: 780)

        let stack = makeVStack(
            [
                header, extHint, extensionsStack,
                quickHeader, quickHint, quickActionsStack,
                serviceHeader, serviceHint, servicesStack,
                errorLabel,
            ], spacing: 8)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -16),
            errorLabel.widthAnchor.constraint(equalToConstant: 780),
        ])
    }

    private func clear(_ stack: NSStackView) {
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func reloadAll() {
        errorLabel.stringValue = ""
        reloadExtensions()
        reloadQuickActions()
        reloadServices()
    }

    private func reloadExtensions() {
        clear(extensionsStack)
        let extensions = SystemIntegration.finderExtensions()
        if extensions.isEmpty {
            extensionsStack.addArrangedSubview(makeCaption(L.noFinderExtensions))
            return
        }
        for ext in extensions {
            let check = NSButton(checkboxWithTitle: "", target: self, action: #selector(extensionToggled(_:)))
            check.state = ext.enabled ? .on : .off
            check.identifier = NSUserInterfaceItemIdentifier(ext.bundleIdentifier)
            check.translatesAutoresizingMaskIntoConstraints = false
            let name = makeLabel(ext.name, font: .systemFont(ofSize: 13))
            let detail = makeCaption(
                ext.version.isEmpty ? ext.bundleIdentifier : "\(ext.bundleIdentifier) · \(ext.version)")
            let texts = makeVStack([name, detail], spacing: 0)
            let row = makeHStack([check, texts], spacing: 8)
            row.widthAnchor.constraint(equalToConstant: 780).isActive = true
            extensionsStack.addArrangedSubview(row)
        }
    }

    private func reloadQuickActions() {
        clear(quickActionsStack)
        let actions = SystemIntegration.quickActions()
        if actions.isEmpty {
            quickActionsStack.addArrangedSubview(makeCaption(L.noQuickActions))
            return
        }
        for action in actions {
            let check = NSButton(checkboxWithTitle: action.title, target: self, action: #selector(quickActionToggled(_:)))
            check.state = action.enabled ? .on : .off
            check.identifier = NSUserInterfaceItemIdentifier(action.key)
            check.translatesAutoresizingMaskIntoConstraints = false
            quickActionsStack.addArrangedSubview(check)
        }
    }

    private func reloadServices() {
        clear(servicesStack)
        let services = FinderBridge.usableServices()
        if services.isEmpty {
            servicesStack.addArrangedSubview(makeCaption(L.noServices))
            return
        }
        for service in services {
            servicesStack.addArrangedSubview(makeLabel("• " + service.title, font: .systemFont(ofSize: 12)))
        }
    }

    @objc private func refreshPressed() {
        reloadAll()
    }

    @objc private func extensionToggled(_ sender: NSButton) {
        guard let identifier = sender.identifier?.rawValue else { return }
        if let error = SystemIntegration.setFinderExtension(identifier: identifier, enabled: sender.state == .on) {
            errorLabel.stringValue = L.toggleFailed(error)
        } else {
            errorLabel.stringValue = ""
        }
        reloadExtensions()
    }

    @objc private func quickActionToggled(_ sender: NSButton) {
        guard let key = sender.identifier?.rawValue else { return }
        if let error = SystemIntegration.setQuickAction(key: key, enabled: sender.state == .on) {
            errorLabel.stringValue = L.toggleFailed(error)
        } else {
            errorLabel.stringValue = ""
        }
        reloadQuickActions()
    }
}

// MARK: - 通用

@MainActor
private final class GeneralTabView: NSView {
    private let foldersStack = NSStackView()
    private let messageLabel: NSTextField
    private let backupMessageLabel: NSTextField
    private var launchCheck: NSButton!
    private var iconCheck: NSButton!
    private var folders: [String] = []

    override init(frame frameRect: NSRect) {
        messageLabel = makeLabel("", font: .systemFont(ofSize: 11), color: .systemRed)
        backupMessageLabel = makeLabel("", font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        super.init(frame: frameRect)
        folders = Settings.excludedFolders
        buildUI()
        rebuildFolders()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildUI() {
        launchCheck = NSButton(checkboxWithTitle: L.launchAtLogin, target: self, action: #selector(launchToggled(_:)))
        launchCheck.state = Settings.launchesAtLogin ? .on : .off
        launchCheck.translatesAutoresizingMaskIntoConstraints = false

        iconCheck = NSButton(checkboxWithTitle: L.showMenuBarIcon, target: self, action: #selector(iconToggled(_:)))
        iconCheck.state = Settings.showsMenuBarIcon ? .on : .off
        iconCheck.translatesAutoresizingMaskIntoConstraints = false
        let iconHint = wrappedCaption(L.menuBarIconHint, width: 780)

        let folderHeader = makeLabel(L.excludedFolders, font: .systemFont(ofSize: 13, weight: .semibold))
        let folderHint = wrappedCaption(L.excludedFoldersHint, width: 780)
        foldersStack.orientation = .vertical
        foldersStack.alignment = .leading
        foldersStack.spacing = 4
        foldersStack.translatesAutoresizingMaskIntoConstraints = false

        let addFolder = makeButton("＋", target: self, action: #selector(addFolderPressed))
        addFolder.toolTip = L.addExcludedFolder

        let backupHeader = makeLabel(L.layoutBackup, font: .systemFont(ofSize: 13, weight: .semibold))
        let backupHint = wrappedCaption(L.layoutBackupHint, width: 780)
        let exportButton = makeButton(L.exportLayouts, target: self, action: #selector(exportLayoutsPressed))
        let importButton = makeButton(L.importLayouts, target: self, action: #selector(importLayoutsPressed))
        let backupRow = makeHStack([exportButton, importButton], spacing: 8)

        let languageRow = makeHStack([makeLabel(L.language), makeLanguagePopup()], spacing: 12)
        let updates = makeButton(L.checkForUpdates, target: self, action: #selector(checkUpdatesPressed))

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let versionLabel = makeCaption("Ocomenu \(version)")

        let stack = makeVStack(
            [
                launchCheck, messageLabel, iconCheck, iconHint,
                folderHeader, folderHint, foldersStack, addFolder,
                backupHeader, backupHint, backupRow, backupMessageLabel,
                languageRow, updates, versionLabel,
            ], spacing: 10)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -16),
        ])
    }

    private func makeLanguagePopup() -> NSPopUpButton {
        let popup = NSPopUpButton()
        popup.translatesAutoresizingMaskIntoConstraints = false
        for language in Language.allCases {
            popup.addItem(withTitle: language.label)
        }
        if let index = Language.allCases.firstIndex(of: Settings.language) {
            popup.selectItem(at: index)
        }
        popup.target = self
        popup.action = #selector(languageChanged(_:))
        return popup
    }

    private func rebuildFolders() {
        for view in foldersStack.arrangedSubviews {
            foldersStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        if folders.isEmpty {
            foldersStack.addArrangedSubview(makeCaption(L.noExcludedFolders))
            return
        }
        for folder in folders {
            let icon = NSImageView()
            icon.image = NSWorkspace.shared.icon(forFile: folder)
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 18).isActive = true
            let name = makeLabel((folder as NSString).lastPathComponent, font: .systemFont(ofSize: 13))
            let path = makeCaption(folder)
            path.lineBreakMode = .byTruncatingMiddle
            path.maximumNumberOfLines = 1
            let texts = makeVStack([name, path], spacing: 0)
            let remove = makeButton("−", target: self, action: #selector(removeFolderPressed(_:)))
            remove.toolTip = L.delete
            remove.controlSize = .small
            remove.identifier = NSUserInterfaceItemIdentifier(folder)
            let row = makeHStack([icon, texts, remove], spacing: 8)
            row.widthAnchor.constraint(equalToConstant: 780).isActive = true
            foldersStack.addArrangedSubview(row)
        }
    }

    private func saveFolders() {
        Settings.excludedFolders = folders
        rebuildFolders()
    }

    @objc private func launchToggled(_ sender: NSButton) {
        if let error = Settings.setLaunchesAtLogin(sender.state == .on) {
            messageLabel.stringValue = L.launchToggleFailed(error)
        } else {
            messageLabel.stringValue = ""
        }
        launchCheck.state = Settings.launchesAtLogin ? .on : .off
    }

    @objc private func iconToggled(_ sender: NSButton) {
        Settings.showsMenuBarIcon = sender.state == .on
    }

    @objc private func addFolderPressed() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            let path = url.resolvingSymlinksInPath().path
            if !folders.contains(path) { folders.append(path) }
        }
        saveFolders()
    }

    @objc private func removeFolderPressed(_ sender: NSButton) {
        guard let folder = sender.identifier?.rawValue else { return }
        folders.removeAll { $0 == folder }
        saveFolders()
    }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        let index = sender.indexOfSelectedItem
        guard index >= 0, index < Language.allCases.count else { return }
        Settings.language = Language.allCases[index]
    }

    @objc private func checkUpdatesPressed() {
        Updater.shared.checkNow()
    }

    @objc private func exportLayoutsPressed() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "ocomenu-layouts.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(Settings.layouts)
            try data.write(to: url, options: .atomic)
            backupMessageLabel.textColor = .secondaryLabelColor
            backupMessageLabel.stringValue = L.exportSucceeded(url.lastPathComponent)
        } catch {
            backupMessageLabel.textColor = .systemRed
            backupMessageLabel.stringValue = error.localizedDescription
        }
    }

    @objc private func importLayoutsPressed() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let decoded = try JSONDecoder().decode(MenuLayoutSet.self, from: Data(contentsOf: url))
            Settings.layouts = decoded.normalized()
            NotificationCenter.default.post(name: .layoutsImported, object: nil)
            backupMessageLabel.textColor = .secondaryLabelColor
            backupMessageLabel.stringValue = L.importSucceeded(url.lastPathComponent)
        } catch {
            backupMessageLabel.textColor = .systemRed
            backupMessageLabel.stringValue = L.importFailed(error.localizedDescription)
        }
    }
}
