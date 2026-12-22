import Foundation

// 表示文字列。
//
// .lproj は使わず Swift の表に置く。ビルドを自前の shell で組んでいて、
// 文字列だけのために資源の仕組みを足すと build.sh が重くなるため。
// 言語は3つなので、この形のほうが追いやすい。

enum Language: String, CaseIterable, Sendable {
    case system, ja, en, zh

    /// 実際に使う言語。既定は英語で、環境が日本語のときは日本語、中国語のときは中国語にする
    static var resolved: Language {
        switch Settings.language {
        case .ja: return .ja
        case .en: return .en
        case .zh: return .zh
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            if preferred.hasPrefix("ja") { return .ja }
            if preferred.hasPrefix("zh") { return .zh }
            return .en
        }
    }

    var label: String {
        switch self {
        case .system: return L.t("システムの言語を使用", "Use System Language", "使用系统语言")
        case .ja: return "日本語"
        case .en: return "English"
        case .zh: return "中文"
        }
    }
}

enum L {
    static func t(_ ja: String, _ en: String, _ zh: String) -> String {
        switch Language.resolved {
        case .ja: return ja
        case .zh: return zh
        case .en, .system: return en
        }
    }

    // メニューバー
    static var enabled: String { t("有効", "Enabled", "启用") }
    static var needsAccessibility: String {
        t("“アクセシビリティ”設定を開く", "Open Accessibility Settings", "打开“辅助功能”设置")
    }
    static var settings: String { t("設定…", "Settings…", "设置…") }
    static var quit: String { t("Ocomenuを終了", "Quit Ocomenu", "退出 Ocomenu") }

    // 生效检测
    static var activationStatus: String { t("有効状態", "Status", "生效状态") }
    static var activationEffective: String { t("有効", "Active", "已生效") }
    static var activationEffectiveHint: String {
        t(
            "右クリックメニューの引き継ぎは準備できています。",
            "Right-click menu takeover is ready.",
            "右键菜单接管已就绪，可在访达中正常使用。"
        )
    }
    static var activationPaused: String { t("一時停止中", "Paused", "已暂停") }
    static var activationPausedHint: String {
        t(
            "全体スイッチがオフです。「再読み込み」を押すか「有効」にチェックを入れると再び有効になります。",
            "The master switch is off. Turn on “Enabled” or click “Refresh” to reactivate.",
            "总开关已关闭；勾选“启用”或点击“重新刷新”即可重新生效。"
        )
    }
    static var activationNoAccessibility: String {
        t("無効：アクセシビリティ権限がありません", "Inactive: Accessibility permission missing", "未生效：未授予辅助功能权限")
    }
    static var activationNoAccessibilityHint: String {
        t(
            "「システム設定 → プライバシーとセキュリティ → アクセシビリティ」でOcomenuをオンにしてから「再読み込み」を押してください。",
            "Enable Ocomenu in System Settings → Privacy & Security → Accessibility, then click “Refresh”.",
            "请在“系统设置 → 隐私与安全性 → 辅助功能”中打开 Ocomenu，然后点击“重新刷新”。"
        )
    }
    static var activationNoFinder: String { t("無効：Finderが起動していません", "Inactive: Finder is not running", "未生效：访达未运行") }
    static var activationNoFinderHint: String {
        t(
            "Finderのウインドウを開いてから「再読み込み」を押してください。",
            "Open a Finder window, then click “Refresh”.",
            "请先打开访达窗口，然后点击“重新刷新”。"
        )
    }
    static var activationNoTap: String {
        t("無効：右クリック監視が開始されていません", "Inactive: right-click monitor not running", "未生效：右键监听未启动")
    }
    static var activationNoTapHint: String {
        t(
            "「再読み込み」を押して右クリック監視をやり直してください。",
            "Click “Refresh” to reinstall the right-click monitor.",
            "请点击“重新刷新”重新安装右键监听。"
        )
    }
    static var activationNoAutomation: String {
        t("一部のみ有効：Finderの操作が許可されていません", "Partially active: Finder control not allowed", "部分生效：未授权控制访达")
    }
    static var activationNoAutomationHint: String {
        t(
            "「システム設定 → プライバシーとセキュリティ → オートメーション」でOcomenuにFinderの操作を許可し、「再読み込み」を押してください。",
            "Allow Ocomenu to control Finder in System Settings → Privacy & Security → Automation, then click “Refresh”.",
            "请在“系统设置 → 隐私与安全性 → 自动化”中允许 Ocomenu 控制“访达”，然后点击“重新刷新”。"
        )
    }
    static var activationCheck: String { t("再検出", "Check Again", "重新检测") }
    static var activationRefresh: String { t("再読み込み", "Refresh", "重新刷新") }

    // 設定画面
    static var settingsTitle: String { t("Ocomenu設定", "Ocomenu Settings", "Ocomenu 设置") }
    static var menuTab: String { t("メニュー", "Menu", "菜单") }
    static var systemTab: String { t("システム", "System", "系统项") }
    static var generalTab: String { t("一般", "General", "通用") }
    static var paletteHint: String {
        t("よく使う項目をショートカットメニューにドラッグしてください…", "Drag your favorite items into the shortcut menu…", "将常用项目拖到快捷菜单中…")
    }
    static var menuTabHint: String {
        t(
            "右クリックメニューに表示する項目にチェックを入れます。チェックを外すと、Finderの標準項目も含めて非表示になります。",
            "Check the items to show in the right-click menu. Uncheck to hide them, including Finder’s own items.",
            "勾选要在右键菜单中显示的项目；取消勾选即可隐藏（包括访达系统项）。"
        )
    }
    static var previewTitle: String { t("ショートカットメニュー", "Shortcut Menu", "快捷菜单") }
    static var separator: String { t("区切り線", "Separator", "分隔线") }
    static var newItem: String { t("新しい項目…", "New Item…", "新建项目…") }
    static var done: String { t("完了", "Done", "完成") }
    static var remove: String { t("削除", "Delete", "删除") }
    static var edit: String { t("編集…", "Edit…", "编辑…") }
    static var resetToDefaults: String { t("デフォルトに戻す", "Restore Defaults", "恢复默认设置") }
    static var launchAtLogin: String { t("ログイン時に開く", "Open at Login", "登录时打开") }
    static var showMenuBarIcon: String { t("メニューバーに表示", "Show in Menu Bar", "在菜单栏中显示") }
    static var menuBarIconHint: String {
        t(
            "オフにしても、Ocomenuをもう一度開くとこの設定が表示されます。",
            "When off, open Ocomenu again to show these settings.",
            "关闭后，再次打开 Ocomenu 时仍会显示此设置。"
        )
    }
    static var language: String { t("言語", "Language", "语言") }
    // 文言は macOS の似た画面に揃える。出どころは macOS の日本語・英語・中国語の文言表（*.loctable）。
    // 除外する場所は Spotlight の「検索のプライバシー」、並べ替えは Finder の「ツールバーをカスタマイズ」、
    // 自分で足す品の種類は Automator の動作名、ログイン・メニューバー・アップデートはシステム設定から
    static var excludedFolders: String { t("除外する場所", "Excluded Locations", "排除的位置") }
    static var excludedFoldersHint: String {
        t(
            "Ocomenuのショートカットメニューから除外する場所。ここではFinderの元のメニューが表示されます。",
            "Prevent Ocomenu from replacing the shortcut menu in these locations.",
            "在这些位置，Ocomenu 不会替换快捷菜单，将显示访达的原始菜单。"
        )
    }
    static var noExcludedFolders: String { t("場所が追加されていません", "No Locations Added", "未添加位置") }
    static var addExcludedFolder: String {
        t(
            "除外するフォルダまたはディスクを追加します",
            "Add a folder or disk to exclude",
            "添加要排除的文件夹或磁盘"
        )
    }
    static var delete: String { t("削除", "Delete", "删除") }
    static var checkForUpdates: String { t("アップデートを確認", "Check for Updates", "检查更新") }
    static func launchToggleFailed(_ reason: String) -> String {
        t("変更できませんでした: \(reason)", "Couldn’t change this setting: \(reason)", "无法更改此设置：\(reason)")
    }

    // メニュー編集
    static var addItem: String { t("＋ 新規項目", "＋ New Item", "＋ 新建项目") }
    static var addSubmenu: String { t("＋ 新規サブメニュー", "＋ New Submenu", "＋ 新建子菜单") }
    static var addSeparator: String { t("＋ 区切り線", "＋ Separator", "＋ 分隔线") }
    static var duplicateItem: String { t("複製", "Duplicate", "复制") }
    static var moveUp: String { t("上へ", "Move Up", "上移") }
    static var moveDown: String { t("下へ", "Move Down", "下移") }
    static var builtinSubtitle: String { t("Finderの標準項目", "Finder item", "访达系统项") }
    static func submenuSummary(_ count: Int) -> String {
        t("サブメニュー · \(count)項目", "Submenu · \(count) items", "子菜单 · \(count) 项")
    }

    // 自分で足す項目
    static var kind: String { t("種類", "Type", "类型") }
    static var title: String { t("名前", "Name", "名称") }
    static var script: String { t("スクリプト", "Script", "脚本") }
    static var scriptHint: String {
        t(
            "シェル: /bin/zsh　入力の引き渡し方法: 引数として（\"$@\"）",
            "Shell: /bin/zsh   Pass input: as arguments (\"$@\")",
            "Shell：/bin/zsh　传递输入方式：作为参数（\"$@\"）"
        )
    }
    static var placeholderHint: String {
        t(
            "プレースホルダー: {path} {paths} {dir} {name}。パスは \"$@\" でも渡されます。",
            "Placeholders: {path} {paths} {dir} {name}. Paths are also passed as \"$@\".",
            "可用占位符：{path} {paths} {dir} {name}；路径同时通过 \"$@\" 传入。"
        )
    }
    static var runInTerminal: String { t("ターミナルで実行", "Run in Terminal", "在终端中运行") }
    static var copyTextLabel: String { t("コピーするテキスト", "Text to Copy", "要拷贝的文本") }
    static var copyTextHint: String {
        t(
            "プレースホルダー: {path} {paths} {dir} {name}",
            "Placeholders: {path} {paths} {dir} {name}",
            "可用占位符：{path} {paths} {dir} {name}"
        )
    }
    static var templateLabel: String { t("テンプレートファイル", "Template File", "模板文件") }
    static var newFileHint: String {
        t(
            "テンプレートを複製して新しいファイルを作成します。名前が重複したら番号を追加します。",
            "Creates a new file from the template. Adds a number when the name is taken.",
            "按所选模板创建新文件；重名时自动追加序号。"
        )
    }
    static var noValueNeeded: String { t("設定する値はありません", "No value needed", "无需设置") }
    static var openWithMenuHint: String {
        t(
            "選択した項目を開けるアプリを動的リストで表示します。",
            "Lists the apps that can open the selected items at runtime.",
            "运行时动态列出可打开所选项目的应用。"
        )
    }
    static var openInTerminalHint: String {
        t(
            "選択したフォルダ（またはファイルの親フォルダ）でターミナルを開きます。",
            "Opens Terminal at the selected folder (or the parent folder of a file).",
            "在所选文件夹（或文件所在文件夹）中打开终端。"
        )
    }
    static var application: String { t("アプリケーション", "Application", "应用程序") }
    static var folder: String { t("フォルダ", "Folder", "文件夹") }
    static var choose: String { t("選択…", "Choose…", "选取…") }
    static var clear: String { t("クリア", "Clear", "清除") }
    static var cancel: String { t("キャンセル", "Cancel", "取消") }
    static var save: String { t("保存", "Save", "保存") }
    static var apply: String { t("適用", "Apply", "确定") }
    static var notSet: String { t("未設定", "Not set", "未设置") }
    static var valueRequired: String { t("内容を入力または選択してください", "Enter or choose a value", "请填写或选择内容") }
    static var templateMissing: String { t("テンプレートファイルを選択してください", "Choose a template file", "请选择模板文件") }

    // エディター
    static var editorNewItem: String { t("新規項目", "New Item", "新建项目") }
    static var editorEditItem: String { t("項目を編集", "Edit Item", "编辑项目") }
    static var editorNewSubmenu: String { t("新規サブメニュー", "New Submenu", "新建子菜单") }
    static var editorEditSubmenu: String { t("サブメニューを編集", "Edit Submenu", "编辑子菜单") }
    static var submenuTitleLabel: String { t("サブメニュー名", "Submenu Name", "子菜单名称") }
    static var iconLabel: String { t("アイコン", "Icon", "图标") }
    static var conditionTitle: String { t("表示条件", "Show When", "显示条件") }
    static var conditionHint: String {
        t(
            "空欄なら制限なし。「ファイルとフォルダ」のメニューにだけ適用されます。",
            "Leave blank for no restriction. Applies only to the Files & Folders menu.",
            "留空表示不限制；仅对“文件与文件夹”菜单生效。"
        )
    }
    static var onlyFiles: String { t("ファイルのみ", "Files only", "仅文件") }
    static var onlyFolders: String { t("フォルダのみ", "Folders only", "仅文件夹") }
    static var extensionsLabel: String { t("拡張子（カンマ区切り）", "Extensions (comma-separated)", "扩展名（逗号分隔）") }
    static var minCountLabel: String { t("最小選択数", "Min Items", "最少选择数") }
    static var maxCountLabel: String { t("最大選択数", "Max Items", "最多选择数") }
    static var invalidNumber: String { t("数字で入力してください", "Enter a number", "请输入数字") }
    static var submenuChildrenLabel: String { t("サブメニューの項目", "Submenu Items", "子菜单项目") }
    static var addChild: String { t("＋ 項目を追加", "＋ Add Item", "＋ 添加项目") }
    static var noChildren: String { t("まだ項目がありません", "No items yet", "还没有项目") }
    static var childEditorTitle: String { t("サブ項目", "Sub-item", "子项目") }

    static func kindLabel(_ kind: CustomAction.Kind) -> String {
        switch kind {
        case .script: return t("シェルスクリプトを実行", "Run Shell Script", "运行 Shell 脚本")
        case .openWith: return t("このアプリケーションで開く", "Open With", "打开方式")
        case .copyTo: return t("Finder項目をコピー", "Copy Finder Items", "拷贝访达项目")
        case .moveTo: return t("Finder項目を移動", "Move Finder Items", "移动访达项目")
        case .openWithMenu: return t("「このアプリケーションで開く」サブメニュー", "Open With Submenu", "“打开方式”子菜单")
        case .openInTerminal: return t("ターミナルで開く", "Open in Terminal", "在终端中打开")
        case .newFile: return t("テンプレートから新規ファイル", "New File from Template", "按模板新建文件")
        case .copyText: return t("テキストをコピー", "Copy Text", "拷贝文本")
        }
    }

    // システムタブ
    static var finderExtensions: String { t("Finder拡張", "Finder Extensions", "访达扩展") }
    static var finderExtensionsHint: String {
        t(
            "サードパーティ製アプリがインストールしたFinderの右クリック拡張です。無効にすると、Finder本来の右クリックメニューにも表示されなくなります。",
            "Right-click extensions installed by third-party apps. When disabled, they also disappear from Finder’s original context menu.",
            "第三方应用安装的访达右键扩展。停用后，访达原始右键菜单里也不再显示它们。"
        )
    }
    static var refresh: String { t("更新", "Refresh", "刷新") }
    static var noFinderExtensions: String { t("Finder拡張は見つかりません", "No Finder extensions found", "未发现访达扩展") }
    static func toggleFailed(_ reason: String) -> String {
        t("変更できませんでした: \(reason)", "Couldn’t change this setting: \(reason)", "无法更改此设置：\(reason)")
    }
    static var quickActions: String { t("クイックアクション", "Quick Actions", "快捷操作") }
    static var quickActionsHint: String {
        t(
            "Finderの右クリックメニューにあるシステムのクイックアクションです。変更後はFinderを開き直すと反映される場合があります。",
            "System quick actions in Finder’s context menu. Reopening Finder may be needed after a change.",
            "访达右键菜单中的系统快捷操作（如“创建 PDF”）。更改后可能需要重新打开访达生效。"
        )
    }
    static var noQuickActions: String { t("クイックアクションは見つかりません", "No Quick Actions found", "未发现快捷操作") }
    static var services: String { t("サービス", "Services", "服务") }
    static var servicesHint: String {
        t(
            "現在Finderの選択項目に使えるサービスです。右クリックメニューに表示するには、「メニュー」タブで「サービス」のサブメニュー項目を追加してください。",
            "Services currently available for the Finder selection. To show them in the context menu, add the “Services” submenu item on the Menu tab.",
            "当前可用于访达所选项目的服务。要在右键菜单中显示它们，请在“菜单”页启用“服务”子菜单项。"
        )
    }
    static var noServices: String { t("現在利用できるサービスはありません", "No services available now", "当前没有可用的服务") }

    // 実行時
    static var otherApplication: String { t("その他…", "Other…", "其他…") }
    static var chooseApplication: String { t("アプリケーションを選択", "Choose Application", "选择应用程序") }
    static var terminalNotFound: String { t("“ターミナル”アプリが見つかりません", "Couldn’t find Terminal.", "找不到“终端”应用。") }
    static var templateNotSet: String { t("テンプレートファイルが設定されていません", "No template file is set.", "未设置模板文件。") }
    static func templateNotFound(_ path: String) -> String {
        t("テンプレートファイルが見つかりません: \(path)", "Template file not found: \(path)", "找不到模板文件：\(path)")
    }
    static var operationFailed: String { t("操作に失敗しました", "The operation failed.", "操作失败。") }
    static func actionFailed(_ title: String) -> String {
        t("“\(title)”を実行できませんでした", "Couldn’t run “\(title)”", "无法运行“\(title)”")
    }
    static func scriptExited(_ code: Int32) -> String {
        t("スクリプトが終了コード\(code)で終了しました。", "The script exited with code \(code).", "脚本已退出，退出代码为 \(code)。")
    }
    static func scriptSignaled(_ signal: Int32) -> String {
        t("スクリプトがシグナル\(signal)で停止しました。", "The script was stopped by signal \(signal).", "脚本被信号 \(signal) 停止。")
    }

    // バックアップ
    static var layoutBackup: String { t("メニュー構成のバックアップ", "Menu Layout Backup", "菜单布局备份") }
    static var layoutBackupHint: String {
        t(
            "3つのシーンのメニュー構成を JSON ファイルに書き出したり、書き出したファイルから読み込んだりできます。",
            "Export the menu layouts of all three scenes to a JSON file, or restore them from an exported file.",
            "可将三个场景的菜单布局导出为 JSON 文件，也可以从导出的文件恢复。"
        )
    }
    static var exportLayouts: String { t("書き出す…", "Export…", "导出…") }
    static var importLayouts: String { t("読み込む…", "Import…", "导入…") }
    static func exportSucceeded(_ name: String) -> String {
        t("書き出しました: \(name)", "Exported to \(name)", "已导出：\(name)")
    }
    static func importSucceeded(_ name: String) -> String {
        t("読み込みました: \(name)", "Imported \(name)", "已导入：\(name)")
    }
    static func importFailed(_ reason: String) -> String {
        t("読み込めませんでした: \(reason)", "Couldn’t import: \(reason)", "导入失败：\(reason)")
    }
}
