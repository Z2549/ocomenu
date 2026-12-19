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

    // 設定画面
    static var settingsTitle: String { t("Ocomenu設定", "Ocomenu Settings", "Ocomenu 设置") }
    static var menuTab: String { t("メニュー", "Menu", "菜单") }
    static var generalTab: String { t("一般", "General", "通用") }
    static var paletteHint: String {
        t("よく使う項目をショートカットメニューにドラッグしてください…", "Drag your favorite items into the shortcut menu…", "将常用项目拖到快捷菜单中…")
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
    static var application: String { t("アプリケーション", "Application", "应用程序") }
    static var folder: String { t("フォルダ", "Folder", "文件夹") }
    static var choose: String { t("選択…", "Choose…", "选取…") }
    static var cancel: String { t("キャンセル", "Cancel", "取消") }
    static var save: String { t("保存", "Save", "保存") }

    static func kindLabel(_ kind: CustomAction.Kind) -> String {
        switch kind {
        case .script: return t("シェルスクリプトを実行", "Run Shell Script", "运行 Shell 脚本")
        case .openWith: return t("このアプリケーションで開く", "Open With", "打开方式")
        case .copyTo: return t("Finder項目をコピー", "Copy Finder Items", "拷贝访达项目")
        case .moveTo: return t("Finder項目を移動", "Move Finder Items", "移动访达项目")
        }
    }

    // 実行時
    static func actionFailed(_ title: String) -> String {
        t("“\(title)”を実行できませんでした", "Couldn’t run “\(title)”", "无法运行“\(title)”")
    }
    static func scriptExited(_ code: Int32) -> String {
        t("スクリプトが終了コード\(code)で終了しました。", "The script exited with code \(code).", "脚本已退出，退出代码为 \(code)。")
    }
    static func scriptSignaled(_ signal: Int32) -> String {
        t("スクリプトがシグナル\(signal)で停止しました。", "The script was stopped by signal \(signal).", "脚本被信号 \(signal) 停止。")
    }
}
