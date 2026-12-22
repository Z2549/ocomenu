import Foundation
import ServiceManagement

// 設定の保存と読み出し。
//
// 数が少ないので UserDefaults に直接置く。メニューの並びは JSON にして1つのキーに入れる。
// ログイン時の起動だけは OS 側が持つ状態なので、こちらでは持たず ServiceManagement に問い合わせる。

enum Settings {
    private static let languageKey = "language"
    private static let layoutKey = "menuLayout"
    private static let enabledKey = "enabled"

    // MARK: - 言語

    /// 既定は「システムに従う」。実際にどちらを使うかは Language.resolved が決める
    static var language: Language {
        get {
            UserDefaults.standard.string(forKey: languageKey)
                .flatMap(Language.init(rawValue:)) ?? .system
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: languageKey)
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    // MARK: - 有効・無効

    /// 切っている間は横取りせず、Finder の元のメニューが出る
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    // MARK: - メニューバーのアイコン

    private static let showsIconKey = "showsMenuBarIcon"

    /// 隠しても、アプリをもう一度開けば設定画面が出る。メニューバーが埋まっているとノッチの裏に隠れて見えないため
    static var showsMenuBarIcon: Bool {
        get { UserDefaults.standard.object(forKey: showsIconKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: showsIconKey)
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    // MARK: - 元のメニューを使うフォルダ

    private static let excludedFoldersKey = "excludedFolders"

    /// この中を右クリックしたときは横取りしない。パスは実体のもの（シンボリックリンクを解いたもの）で持つ
    static var excludedFolders: [String] {
        get { UserDefaults.standard.stringArray(forKey: excludedFoldersKey) ?? [] }
        set {
            UserDefaults.standard.set(newValue, forKey: excludedFoldersKey)
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    // MARK: - メニューの並び

    private static let layoutsKey = "menuLayoutsV2"

    /// 三个场景各自的布局。读出来时修正旧数据并补上新增的标准项；旧版本的单一列表会迁移到“文件与文件夹”
    static var layouts: MenuLayoutSet {
        get {
            if let data = UserDefaults.standard.data(forKey: layoutsKey),
                let saved = try? JSONDecoder().decode(MenuLayoutSet.self, from: data)
            {
                let result = saved.normalized()
                if result != saved, let encoded = try? JSONEncoder().encode(result) {
                    UserDefaults.standard.set(encoded, forKey: layoutsKey)
                }
                return result
            }
            var result = MenuLayoutSet.defaults
            if let legacy = UserDefaults.standard.data(forKey: layoutKey)
                .flatMap({ try? JSONDecoder().decode([MenuEntry].self, from: $0) })
            {
                result.item = MenuLayout.normalized(legacy, context: .item)
            }
            if let data = try? JSONEncoder().encode(result) {
                UserDefaults.standard.set(data, forKey: layoutsKey)
            }
            return result
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: layoutsKey)
            }
            NotificationCenter.default.post(name: .settingsChanged, object: nil)
        }
    }

    static func layout(for context: MenuContext) -> [MenuEntry] {
        layouts[context]
    }

    static func setLayout(_ entries: [MenuEntry], for context: MenuContext) {
        var all = layouts
        all[context] = entries
        layouts = all
    }

    // MARK: - ログイン時の起動

    /// 状態は OS 側が持っているので、こちらでは覚えず毎回問い合わせる
    static var launchesAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// 切り替えに失敗したら理由を返す。成功なら nil
    static func setLaunchesAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

extension Notification.Name {
    static let settingsChanged = Notification.Name("ocomenu.settingsChanged")
    /// 导入布局后通知菜单列表刷新
    static let layoutsImported = Notification.Name("ocomenu.layoutsImported")
    /// 生效状态变化时通知界面刷新
    static let activationChanged = Notification.Name("ocomenu.activationChanged")
}
