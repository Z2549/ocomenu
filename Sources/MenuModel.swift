import Foundation

// 菜单条目的数据模型：不接触界面与 AX，便于自测。

/// 右键菜单出现的场景。文件和文件夹共用 item，另分窗口空白处与桌面空白处。
enum MenuContext: String, CaseIterable, Codable, Sendable {
    case item
    case background
    case desktop

    var label: String {
        switch self {
        case .item: return L.t("ファイルとフォルダ", "Files & Folders", "文件与文件夹")
        case .background: return L.t("ウインドウの余白", "Window Background", "窗口空白处")
        case .desktop: return L.t("デスクトップ", "Desktop", "桌面")
        }
    }
}

/// Finder 的视图容器标识与菜单场景的对应关系。画廊视图的空白处不接管（会挡住预览区）
enum FinderContainer {
    static let windowViews: Set<String> = ["IconView", "ListView", "ColumnView"]

    static func context(for identifier: String) -> MenuContext? {
        if identifier == "Desktop" { return .desktop }
        if windowViews.contains(identifier) { return .background }
        return nil
    }
}

/// Finder 的菜单栏里可以按到的标准项目（以及动态的“服务”子菜单）
enum BuiltinItem: String, CaseIterable, Codable, Sendable {
    case open, openInNewTab, moveToTrash, getInfo, rename, compress, duplicate, makeAlias
    case quickLook, copy, copyPath, share
    case newFolder, newFolderWithSelection, pasteItem, showViewOptions, services

    /// 各场景可用的标准项目
    static func builtins(for context: MenuContext) -> [BuiltinItem] {
        switch context {
        case .item:
            return [
                .open, .openInNewTab, .moveToTrash, .getInfo, .rename, .compress, .duplicate, .makeAlias,
                .quickLook, .copy, .copyPath, .share, .newFolderWithSelection, .services,
            ]
        case .background, .desktop:
            return [.newFolder, .pasteItem, .showViewOptions]
        }
    }

    /// 菜单栏项目的标识符。语言无关，取自 macOS 27 的 Finder；版本变化时回退到快捷键与项目名
    var identifiers: [String] {
        switch self {
        case .open: return ["_NS:728"]
        case .openInNewTab: return ["_NS:571"]
        case .moveToTrash: return ["_NS:616"]
        case .getInfo: return ["_NS:715"]
        case .rename: return ["_NS:929"]
        // “压缩”在名称含项目名时会出现两个项目，按选择不同启用其中一个
        case .compress: return ["_NS:938", "_NS:586"]
        case .duplicate: return ["_NS:695"]
        case .makeAlias: return ["_NS:676"]
        case .quickLook: return ["_NS:577"]
        case .copy: return ["_NS:8"]
        case .copyPath: return ["_NS:956"]
        case .share: return ["_NS:977"]
        case .newFolder: return ["_NS:685"]
        case .newFolderWithSelection: return ["_NS:734"]
        case .pasteItem: return ["_NS:740"]
        case .showViewOptions: return ["_NS:159"]
        case .services: return ["_NS:1101"]
        }
    }

    /// 标识符找不到时的快捷键线索
    var shortcuts: [MenuShortcut] {
        switch self {
        case .open: return [MenuShortcut(.char("O"))]
        // ⌘⌫ 在 AX 里可能以字符或符号编号出现，两种都匹配
        case .moveToTrash:
            return [MenuShortcut(.char("\u{8}")), MenuShortcut(.char("\u{7F}")), MenuShortcut(.glyph(23))]
        case .getInfo: return [MenuShortcut(.char("I"))]
        case .duplicate: return [MenuShortcut(.char("D"))]
        case .makeAlias: return [MenuShortcut(.char("A"), modifiers: MenuShortcut.control)]
        case .quickLook: return [MenuShortcut(.char("Y"))]
        case .copy: return [MenuShortcut(.char("C"))]
        case .copyPath: return [MenuShortcut(.char("C"), modifiers: MenuShortcut.option)]
        case .newFolder: return [MenuShortcut(.char("N"), modifiers: MenuShortcut.shift)]
        case .newFolderWithSelection: return [MenuShortcut(.char("N"), modifiers: MenuShortcut.control)]
        case .pasteItem: return [MenuShortcut(.char("V"))]
        case .showViewOptions: return [MenuShortcut(.char("J"))]
        case .openInNewTab, .rename, .compress, .share, .services: return []
        }
    }

    /// 按项目名匹配时的候选。中文覆盖简繁与港区写法
    var names: [String] {
        switch self {
        case .open: return ["開く", "Open", "打开", "打開", "開啟"]
        case .openInNewTab: return ["新規タブで開く", "Open in New Tab", "在新标签页中打开", "以新標籤頁打開", "在新分頁開啟"]
        case .moveToTrash: return ["ゴミ箱に入れる", "Move to Trash", "移到废纸篓", "丟到垃圾桶", "移至垃圾桶"]
        case .getInfo: return ["情報を見る", "Get Info", "显示简介", "取得資訊", "取得資料"]
        case .rename: return ["名称変更", "Rename", "重新命名"]
        case .compress: return ["圧縮", "Compress", "压缩", "壓縮"]
        case .duplicate: return ["複製", "Duplicate", "复制", "製作副本"]
        case .makeAlias: return ["エイリアスを作成", "Make Alias", "制作替身", "製作替身"]
        case .quickLook: return ["クイックルック", "Quick Look", "快速查看"]
        case .copy: return ["コピー", "Copy", "拷贝", "拷貝"]
        case .copyPath: return ["のパス名をコピー", "as Pathname", "拷贝为路径名称", "為路徑名稱"]
        case .share: return ["共有…", "Share…", "共享…", "共享⋯", "分享⋯", "分享…"]
        case .newFolder: return ["新規フォルダ", "New Folder", "新建文件夹", "新增文件夹", "新增資料夾", "新增檔案夾"]
        case .newFolderWithSelection:
            return [
                "選択項目から新規フォルダ", "New Folder with Selection", "用所选项目新建文件夹",
                "用所選項目新增檔案夾", "用所選項目新增資料夾",
            ]
        case .pasteItem: return ["項目をペースト", "Paste Item", "粘贴项目", "黏貼項目", "貼上項目"]
        case .showViewOptions: return ["表示オプションを表示", "Show View Options", "查看显示选项", "顯示方式選項"]
        case .services: return ["サービス", "Services", "服务", "服務"]
        }
    }

    var label: String {
        switch self {
        case .open: return L.t("開く", "Open", "打开")
        case .openInNewTab: return L.t("新規タブで開く", "Open in New Tab", "在新标签页中打开")
        case .moveToTrash: return L.t("ゴミ箱に入れる", "Move to Trash", "移到废纸篓")
        case .getInfo: return L.t("情報を見る", "Get Info", "显示简介")
        case .rename: return L.t("名称変更", "Rename", "重新命名")
        case .compress: return L.t("圧縮", "Compress", "压缩")
        case .duplicate: return L.t("複製", "Duplicate", "复制")
        case .makeAlias: return L.t("エイリアスを作成", "Make Alias", "制作替身")
        case .quickLook: return L.t("クイックルック", "Quick Look", "快速查看")
        case .copy: return L.t("コピー", "Copy", "拷贝")
        case .copyPath: return L.t("パス名をコピー", "Copy as Pathname", "拷贝路径名称")
        case .share: return L.t("共有…", "Share…", "共享…")
        case .newFolder: return L.t("新規フォルダ", "New Folder", "新建文件夹")
        case .newFolderWithSelection: return L.t("選択項目から新規フォルダ", "New Folder with Selection", "用所选项目新建文件夹")
        case .pasteItem: return L.t("項目をペースト", "Paste Item", "粘贴项目")
        case .showViewOptions: return L.t("表示オプションを表示", "Show View Options", "查看显示选项")
        case .services: return L.t("サービス", "Services", "服务")
        }
    }
}

/// 自己添加的项目
struct CustomAction: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        /// 运行 Shell 脚本，所选路径通过 "$@" 传入
        case script
        /// 用指定应用打开
        case openWith
        /// 拷贝到指定文件夹
        case copyTo
        /// 移动到指定文件夹
        case moveTo
        /// 动态生成“打开方式”子菜单
        case openWithMenu
        /// 在终端中打开所在文件夹
        case openInTerminal
        /// 按模板文件新建文件
        case newFile
        /// 拷贝一段文本（支持占位符）
        case copyText

        /// 是否需要用户填写 value
        var needsValue: Bool {
            switch self {
            case .openWithMenu, .openInTerminal: return false
            default: return true
            }
        }
    }

    var kind: Kind
    var title: String
    /// script 为脚本正文；openWith 为应用路径；copyTo/moveTo 为目标文件夹；newFile 为模板文件；copyText 为文本
    var value: String
    /// script 是否在终端窗口中运行
    var runInTerminal: Bool

    init(kind: Kind, title: String = "", value: String = "", runInTerminal: Bool = false) {
        self.kind = kind
        self.title = title
        self.value = value
        self.runInTerminal = runInTerminal
    }

    enum CodingKeys: String, CodingKey {
        case kind, title, value, runInTerminal
    }

    /// 旧版本没有 runInTerminal，缺失时按 false 处理
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(Kind.self, forKey: .kind)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        value = try container.decodeIfPresent(String.self, forKey: .value) ?? ""
        runInTerminal = try container.decodeIfPresent(Bool.self, forKey: .runInTerminal) ?? false
    }

    /// 显示标题。留空时按类型给出随语言变化的默认名
    var displayTitle: String {
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return title }
        switch kind {
        case .script: return L.t("シェルスクリプト", "Shell Script", "Shell 脚本")
        case .openWith: return L.t("このアプリケーションで開く", "Open With", "打开方式")
        case .copyTo: return L.t("Finder項目をコピー", "Copy Finder Items", "拷贝访达项目")
        case .moveTo: return L.t("Finder項目を移動", "Move Finder Items", "移动访达项目")
        case .openWithMenu: return L.t("このアプリケーションで開く", "Open With", "打开方式")
        case .openInTerminal: return L.t("ターミナルで開く", "Open in Terminal", "在终端中打开")
        case .newFile: return L.t("テンプレートから新規ファイル", "New File from Template", "按模板新建文件")
        case .copyText: return L.t("テキストをコピー", "Copy Text", "拷贝文本")
        }
    }
}

/// 项目的显示条件。只对“文件与文件夹”场景生效；留空表示不限制
struct MenuCondition: Codable, Equatable, Sendable {
    enum ItemKind: String, Codable, CaseIterable, Sendable {
        case file
        case folder
    }

    /// 选中的路径快照，便于不依赖文件系统做自测
    struct SelectedItem: Equatable, Sendable {
        var path: String
        var isDirectory: Bool
        var exists: Bool = true
    }

    var kinds: Set<ItemKind> = []
    var extensions: [String] = []
    var minCount: Int? = nil
    var maxCount: Int? = nil

    var isEmpty: Bool {
        kinds.isEmpty && extensions.isEmpty && minCount == nil && maxCount == nil
    }

    static func normalizeExtension(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while value.hasPrefix(".") { value.removeFirst() }
        return value
    }

    /// 从逗号、顿号、空格或换行分隔的文本解析扩展名
    static func parseExtensions(_ text: String) -> [String] {
        let separators: Set<Character> = [",", "，", "、", ";", "；", " ", "\t", "\n"]
        var result: [String] = []
        for part in text.split(whereSeparator: { separators.contains($0) }) {
            let ext = normalizeExtension(String(part))
            if !ext.isEmpty, !result.contains(ext) { result.append(ext) }
        }
        return result
    }

    static func formatExtensions(_ extensions: [String]) -> String {
        extensions.joined(separator: ", ")
    }

    func matches(items: [SelectedItem], context: MenuContext) -> Bool {
        guard context == .item else { return true }
        guard !isEmpty else { return true }
        if let minCount, items.count < minCount { return false }
        if let maxCount, items.count > maxCount { return false }
        if !kinds.isEmpty {
            if items.isEmpty { return false }
            for item in items {
                if item.isDirectory {
                    if !kinds.contains(.folder) { return false }
                } else if !kinds.contains(.file) {
                    return false
                }
            }
        }
        if !extensions.isEmpty {
            if items.isEmpty { return false }
            for item in items {
                if item.isDirectory || item.path.isEmpty { return false }
                let ext = Self.normalizeExtension((item.path as NSString).pathExtension)
                if !extensions.contains(ext) { return false }
            }
        }
        return true
    }

    func matches(paths: [String], context: MenuContext) -> Bool {
        guard context == .item else { return true }
        guard !isEmpty else { return true }
        let manager = FileManager.default
        let items = paths.map { path -> SelectedItem in
            var isDirectory: ObjCBool = false
            let exists = manager.fileExists(atPath: path, isDirectory: &isDirectory)
            return SelectedItem(path: path, isDirectory: isDirectory.boolValue, exists: exists)
        }
        return matches(items: items, context: context)
    }

    /// 设置界面里显示的摘要
    var summary: String {
        var parts: [String] = []
        if !kinds.isEmpty {
            let names = [ItemKind.file, .folder].filter { kinds.contains($0) }.map { kind in
                kind == .file ? L.t("ファイル", "Files", "文件") : L.t("フォルダ", "Folders", "文件夹")
            }
            parts.append(names.joined(separator: "/"))
        }
        if !extensions.isEmpty {
            parts.append(extensions.map { ".\($0)" }.joined(separator: " "))
        }
        if let minCount { parts.append(L.t("\(minCount)件以上", "≥\(minCount)", "至少 \(minCount) 项")) }
        if let maxCount { parts.append(L.t("\(maxCount)件以下", "≤\(maxCount)", "最多 \(maxCount) 项")) }
        return parts.joined(separator: " · ")
    }
}

/// 菜单的一行
struct MenuEntry: Codable, Equatable, Identifiable, Sendable {
    enum Content: Codable, Equatable, Sendable {
        case builtin(BuiltinItem)
        case custom(CustomAction)
        case submenu(title: String, children: [MenuEntry])
        case separator
    }

    var id: UUID
    var content: Content
    /// 标准项目即使隐藏也留在数组里，只打标记；隐藏的项还能重新勾选回来
    var hidden: Bool
    /// 自定义 SF Symbol 名称；留空用默认图标
    var icon: String?
    /// 显示条件；nil 表示总是显示
    var condition: MenuCondition?

    init(
        id: UUID = UUID(), _ content: Content, hidden: Bool = false, icon: String? = nil,
        condition: MenuCondition? = nil
    ) {
        self.id = id
        self.content = content
        self.hidden = hidden
        self.icon = icon
        self.condition = condition
    }

    var displayTitle: String {
        switch content {
        case .builtin(let item): return item.label
        case .custom(let action): return action.displayTitle
        case .submenu(let title, _):
            return title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? L.t("サブメニュー", "Submenu", "子菜单") : title
        case .separator: return L.t("区切り線", "Separator", "分隔线")
        }
    }

    /// 在自身及子菜单里查找指定 id
    func findEntry(_ target: UUID) -> MenuEntry? {
        if id == target { return self }
        if case .submenu(_, let children) = content {
            for child in children {
                if let found = child.findEntry(target) { return found }
            }
        }
        return nil
    }

    /// 复制一份（子菜单的子项也换新 id），用于界面里的“复制”
    func duplicated() -> MenuEntry {
        switch content {
        case .submenu(let title, let children):
            return MenuEntry(
                .submenu(title: title, children: children.map { $0.duplicated() }), hidden: false, icon: icon,
                condition: condition)
        default:
            return MenuEntry(id: UUID(), content, hidden: false, icon: icon, condition: condition)
        }
    }

    /// 是否含条件或动态子菜单（用于判断是否需要提前取得选择）
    var needsSelection: Bool {
        if condition != nil { return true }
        switch content {
        case .custom(let action) where action.kind == .openWithMenu:
            return true
        case .submenu(_, let children):
            return children.contains { $0.needsSelection }
        default:
            return false
        }
    }
}

/// 预设的固定 id，让“恢复默认”不会重复添加
enum PresetEntry {
    /// 打开方式子菜单（用户可改名、挪动、隐藏）
    static let openWithMenuID = UUID(uuidString: "8F0B5B1E-5A7D-4A0B-9C1D-3F0E2A6C7D01")!
    /// 在终端中打开
    static let openInTerminalID = UUID(uuidString: "8F0B5B1E-5A7D-4A0B-9C1D-3F0E2A6C7D02")!

    static var openWithMenu: MenuEntry {
        MenuEntry(id: openWithMenuID, .custom(CustomAction(kind: .openWithMenu)))
    }

    static var openInTerminal: MenuEntry {
        MenuEntry(id: openInTerminalID, .custom(CustomAction(kind: .openInTerminal)))
    }
}

enum MenuLayout {
    /// 各场景的默认菜单。安装后应与访达的习惯接近
    static func defaults(for context: MenuContext) -> [MenuEntry] {
        switch context {
        case .item:
            return [
                MenuEntry(.builtin(.open)), PresetEntry.openWithMenu, MenuEntry(.builtin(.openInNewTab)),
                MenuEntry(.separator),
                MenuEntry(.builtin(.moveToTrash)),
                MenuEntry(.separator),
                MenuEntry(.builtin(.getInfo)), MenuEntry(.builtin(.rename)), MenuEntry(.builtin(.compress)),
                MenuEntry(.builtin(.duplicate)), MenuEntry(.builtin(.makeAlias)), MenuEntry(.builtin(.quickLook)),
                MenuEntry(.separator),
                MenuEntry(.builtin(.copy)), MenuEntry(.builtin(.copyPath)), MenuEntry(.builtin(.share)),
                MenuEntry(.separator),
                MenuEntry(.builtin(.services)),
            ]
        case .background, .desktop:
            return [
                MenuEntry(.builtin(.newFolder)), MenuEntry(.builtin(.pasteItem)),
                MenuEntry(.separator),
                PresetEntry.openInTerminal,
                MenuEntry(.separator),
                MenuEntry(.builtin(.showViewOptions)),
            ]
        }
    }

    /// 恢复默认：正常项目回到默认，自己创建的项目保留但隐藏；预设项按默认重新出现
    static func reset(_ entries: [MenuEntry], context: MenuContext) -> [MenuEntry] {
        let defaults = defaults(for: context)
        let presetIDs = Set(defaults.map(\.id))
        let kept = entries.compactMap { entry -> MenuEntry? in
            guard case .custom = entry.content else { return nil }
            if presetIDs.contains(entry.id) { return nil }
            var hidden = entry
            hidden.hidden = true
            return hidden
        }
        return defaults + kept
    }

    /// 修正保存的布局：去掉重复的标准项与不属于该场景的标准项，补上缺失的标准项（隐藏）
    static func normalized(_ entries: [MenuEntry], context: MenuContext) -> [MenuEntry] {
        let allowed = BuiltinItem.builtins(for: context)
        var result: [MenuEntry] = []
        var seen = Set<BuiltinItem>()
        for entry in entries {
            if case .builtin(let item) = entry.content {
                guard allowed.contains(item) else { continue }
                guard seen.insert(item).inserted else { continue }
            }
            result.append(entry)
        }
        for item in allowed where !seen.contains(item) {
            result.append(MenuEntry(.builtin(item), hidden: true))
        }
        return result
    }

    /// 实际显示的行：去掉隐藏项，并清理开头、结尾、连续的分隔线
    static func visible(_ entries: [MenuEntry]) -> [MenuEntry] {
        var result: [MenuEntry] = []
        for entry in entries where !entry.hidden {
            if entry.content == .separator {
                guard let last = result.last, last.content != .separator else { continue }
            }
            result.append(entry)
        }
        while result.last?.content == .separator { result.removeLast() }
        return result
    }
}

/// 三个场景各自的布局
struct MenuLayoutSet: Codable, Equatable, Sendable {
    var item: [MenuEntry]
    var background: [MenuEntry]
    var desktop: [MenuEntry]

    static var defaults: MenuLayoutSet {
        MenuLayoutSet(
            item: MenuLayout.defaults(for: .item),
            background: MenuLayout.defaults(for: .background),
            desktop: MenuLayout.defaults(for: .desktop))
    }

    subscript(context: MenuContext) -> [MenuEntry] {
        get {
            switch context {
            case .item: return item
            case .background: return background
            case .desktop: return desktop
            }
        }
        set {
            switch context {
            case .item: item = newValue
            case .background: background = newValue
            case .desktop: desktop = newValue
            }
        }
    }

    func normalized() -> MenuLayoutSet {
        MenuLayoutSet(
            item: MenuLayout.normalized(item, context: .item),
            background: MenuLayout.normalized(background, context: .background),
            desktop: MenuLayout.normalized(desktop, context: .desktop))
    }
}

/// 拷贝、移动时重名的命名规则：与 Finder 一样“名称 2.扩展名”
enum UniqueName {
    static func make(for name: String, exists: (String) -> Bool) -> String {
        guard exists(name) else { return name }
        let ext = (name as NSString).pathExtension
        let base = ext.isEmpty ? name : (name as NSString).deletingPathExtension
        var number = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
            if !exists(candidate) { return candidate }
            number += 1
        }
    }
}

/// 脚本与拷贝文本里的占位符
enum ScriptTemplate {
    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// 展开 {path} {paths} {dir} {name}。shell 为真时做 shell 单引号转义
    static func expand(_ template: String, paths: [String], directory: String, shell: Bool) -> String {
        let first = paths.first ?? ""
        let name = first.isEmpty ? "" : (first as NSString).lastPathComponent
        func quote(_ value: String) -> String { shell ? shellQuote(value) : value }
        var result = template
        result = result.replacingOccurrences(
            of: "{paths}", with: paths.map(quote).joined(separator: shell ? " " : "\n"))
        result = result.replacingOccurrences(of: "{path}", with: quote(first))
        result = result.replacingOccurrences(of: "{name}", with: quote(name))
        result = result.replacingOccurrences(of: "{dir}", with: quote(directory))
        return result
    }
}

/// 设置界面里的图标候选
struct IconChoice: Equatable, Sendable {
    let symbol: String?
    let label: String
}

enum IconCatalog {
    static var choices: [IconChoice] {
        [
            IconChoice(symbol: nil, label: L.t("デフォルト", "Default", "默认")),
            IconChoice(symbol: "folder", label: L.t("フォルダ", "Folder", "文件夹")),
            IconChoice(symbol: "folder.badge.plus", label: L.t("フォルダを追加", "Add Folder", "添加文件夹")),
            IconChoice(symbol: "doc", label: L.t("書類", "Document", "文档")),
            IconChoice(symbol: "doc.badge.plus", label: L.t("新規書類", "New Document", "新建文档")),
            IconChoice(symbol: "doc.on.clipboard", label: L.t("クリップボード", "Clipboard", "剪贴板")),
            IconChoice(symbol: "doc.on.doc", label: L.t("コピー", "Copy", "复制")),
            IconChoice(symbol: "terminal", label: L.t("ターミナル", "Terminal", "终端")),
            IconChoice(symbol: "app", label: L.t("アプリ", "App", "应用")),
            IconChoice(symbol: "archivebox", label: L.t("アーカイブ", "Archive", "归档")),
            IconChoice(symbol: "trash", label: L.t("ゴミ箱", "Trash", "废纸篓")),
            IconChoice(symbol: "info.circle", label: L.t("情報", "Info", "信息")),
            IconChoice(symbol: "pencil", label: L.t("編集", "Edit", "编辑")),
            IconChoice(symbol: "eye", label: L.t("表示", "View", "查看")),
            IconChoice(symbol: "link", label: L.t("リンク", "Link", "链接")),
            IconChoice(symbol: "square.and.arrow.up", label: L.t("共有", "Share", "共享")),
            IconChoice(symbol: "scissors", label: L.t("はさみ", "Scissors", "剪刀")),
            IconChoice(symbol: "arrow.up.forward.app", label: L.t("開く", "Open", "打开")),
            IconChoice(symbol: "arrowshape.turn.up.right", label: L.t("転送", "Forward", "转发")),
            IconChoice(symbol: "sparkles", label: L.t("きらめき", "Sparkles", "星光")),
            IconChoice(symbol: "wrench.and.screwdriver", label: L.t("ツール", "Tools", "工具")),
            IconChoice(symbol: "hammer", label: L.t("ハンマー", "Hammer", "锤子")),
            IconChoice(symbol: "globe", label: L.t("ウェブ", "Web", "网络")),
            IconChoice(symbol: "star", label: L.t("スター", "Star", "星标")),
            IconChoice(symbol: "tag", label: L.t("タグ", "Tag", "标签")),
            IconChoice(symbol: "play", label: L.t("実行", "Run", "运行")),
            IconChoice(symbol: "gearshape.2", label: L.t("サービス", "Services", "服务")),
        ]
    }
}

/// Finder 菜单栏项目的快捷键描述，对应 AX 的 AXMenuItemCmdChar / AXMenuItemCmdGlyph / AXMenuItemCmdModifiers
struct MenuShortcut: Equatable, Sendable {
    enum Key: Equatable, Sendable {
        /// 字符键，存大写字母；shift 由 modifiers 表示
        case char(String)
        /// 像 ⌫ 这样没有字符的按键的符号编号
        case glyph(Int)
    }

    // AXMenuItemCmdModifiers 的位：都不置位时表示只有 ⌘
    static let shift = 1 << 0
    static let option = 1 << 1
    static let control = 1 << 2
    static let noCommand = 1 << 3

    var key: Key
    var modifiers: Int

    init(_ key: Key, modifiers: Int = 0) {
        self.key = key
        self.modifiers = modifiers
    }
}

/// 从 AX 读到的菜单栏项目
struct MenuBarEntry: Equatable, Sendable {
    var identifier: String?
    var title: String
    var cmdChar: String?
    var cmdGlyph: Int?
    var cmdModifiers: Int
    var enabled: Bool

    init(
        identifier: String? = nil, title: String = "", cmdChar: String? = nil, cmdGlyph: Int? = nil,
        cmdModifiers: Int = 0, enabled: Bool = true
    ) {
        self.identifier = identifier
        self.title = title
        self.cmdChar = cmdChar
        self.cmdGlyph = cmdGlyph
        self.cmdModifiers = cmdModifiers
        self.enabled = enabled
    }

    func matches(_ shortcut: MenuShortcut) -> Bool {
        guard shortcut.modifiers == cmdModifiers else { return false }
        switch shortcut.key {
        case .char(let char):
            guard let cmdChar, !cmdChar.isEmpty else { return false }
            return cmdChar.uppercased() == char
        case .glyph(let glyph):
            return cmdGlyph == glyph
        }
    }
}

/// 在菜单栏里定位标准项目：先标识符，再快捷键，再名称（完全匹配优先）
enum MenuMatch {
    static func find(_ item: BuiltinItem, in entries: [MenuBarEntry]) -> Int? {
        let byIdentifier = entries.indices.filter { entries[$0].identifier.map(item.identifiers.contains) == true }
        if let found = preferEnabled(byIdentifier, in: entries) { return found }
        let byShortcut = entries.indices.filter { index in item.shortcuts.contains { entries[index].matches($0) } }
        if let found = preferEnabled(byShortcut, in: entries) { return found }
        let exact = entries.indices.filter { item.names.contains(entries[$0].title) }
        if let found = preferEnabled(exact, in: entries) { return found }
        let partial = entries.indices.filter { fuzzy(item.names, entries[$0].title) }
        return preferEnabled(partial, in: entries)
    }

    private static func preferEnabled(_ indices: [Int], in entries: [MenuBarEntry]) -> Int? {
        indices.first { entries[$0].enabled } ?? indices.first
    }

    static func index(of names: [String], in titles: [String]) -> Int? {
        if let exact = titles.firstIndex(where: { names.contains($0) }) { return exact }
        return titles.firstIndex { fuzzy(names, $0) }
    }

    private static func fuzzy(_ names: [String], _ title: String) -> Bool {
        names.contains { title.hasPrefix($0) || title.hasSuffix($0) }
    }
}

/// 右键的处理方式
enum ClickDecision: Equatable, Sendable {
    /// 不拦截，交给 Finder，显示原始菜单
    case pass
    /// 不交给 Finder，直接显示自己的菜单
    case swallow
    /// 去掉 control 后作为普通点击交给 Finder，让 Finder 先选中，然后显示菜单
    case select
    /// 空白处/桌面背景：不交给 Finder，显示对应场景的自定义菜单
    case background(MenuContext)

    /// - Parameters:
    ///   - onItem: 光标下是否有文件或文件夹
    ///   - selected: 该项目是否已选中
    ///   - frontWindow: 该项目是否位于 Finder 最前面的窗口
    ///   - bypass: 是否按住 ⌘ 要求显示原始菜单
    ///   - container: 光标下命中的 Finder 容器标识（IconView/ListView/ColumnView/Desktop/GalleryView）
    static func decide(
        onItem: Bool, selected: Bool, frontWindow: Bool, bypass: Bool, container: String? = nil
    ) -> ClickDecision {
        if bypass { return .pass }
        if !onItem {
            guard let container, let context = FinderContainer.context(for: container) else { return .pass }
            return .background(context)
        }
        // 已选中的项目交回 Finder 会被缩成单选并进入重命名，所以不交；
        // 但后面的窗口要交，让 Finder 把窗口提到前面（菜单栏项目作用于最前面的窗口）
        return selected && frontWindow ? .swallow : .select
    }
}

/// 使用原始菜单的文件夹判定
enum FolderExclusion {
    static func contains(_ path: String, in folders: [String]) -> Bool {
        folders.contains { folder in
            let base = folder.count > 1 && folder.hasSuffix("/") ? String(folder.dropLast()) : folder
            return path == base || path.hasPrefix(base == "/" ? "/" : base + "/")
        }
    }
}
