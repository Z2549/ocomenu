import Foundation

/// 画面を出さずに、計算だけを確かめる。`./Ocomenu --selftest` で走る。
/// 触れるのは値の計算だけで、AX にも Finder にも設定にも触らない。
@MainActor
enum SelfTest {

    private static var failures = 0

    static func run() -> Int32 {
        failures = 0

        // 右クリックの扱い
        do {
            check(
                ClickDecision.decide(onItem: true, selected: false, frontWindow: true, bypass: false) == .select,
                "未選択の項目は Finder に選択させる")
            check(
                ClickDecision.decide(onItem: true, selected: true, frontWindow: true, bypass: false) == .swallow,
                "前面の窓の選択済みの項目は渡さない（複数選択が縮み、名前の変更が始まるため）")
            check(
                ClickDecision.decide(onItem: true, selected: true, frontWindow: false, bypass: false) == .select,
                "裏の窓なら選択済みでも渡し、窓を前に出させる")
            check(
                ClickDecision.decide(onItem: false, selected: false, frontWindow: true, bypass: false) == .pass,
                "項目の上でなければ横取りしない")
            check(
                ClickDecision.decide(onItem: true, selected: true, frontWindow: true, bypass: true) == .pass,
                "⌘ を押していれば元のメニュー")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: false, container: "ListView")
                    == .background(.background), "リスト表示の余白はウインドウの背景メニュー")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: false, container: "IconView")
                    == .background(.background), "アイコン表示の余白も背景メニュー")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: false, container: "ColumnView")
                    == .background(.background), "カラム表示の余白も背景メニュー")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: false, container: "Desktop")
                    == .background(.desktop), "デスクトップの余白はデスクトップのメニュー")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: false, container: "GalleryView")
                    == .pass, "ギャラリー表示の余白は横取りしない")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: true, container: "ListView")
                    == .pass, "背景でも ⌘ を押していれば元のメニュー")
            check(
                ClickDecision.decide(
                    onItem: false, selected: false, frontWindow: true, bypass: false, container: "Sidebar")
                    == .pass, "サイドバーなど容器の外は横取りしない")
        }

        // 既定の並び
        do {
            let defaults = MenuLayout.defaults(for: .item)
            let builtins = defaults.compactMap { entry -> BuiltinItem? in
                if case .builtin(let item) = entry.content { return item }
                return nil
            }
            let allowed = BuiltinItem.builtins(for: .item)
            check(
                Set(builtins) == Set(allowed).subtracting([.newFolderWithSelection]),
                "既定ではファイルとフォルダの標準項目を出す（追加できるが既定では隠す項目を除く）")
            check(builtins.count == Set(builtins).count, "既定に同じ項目が2つ無い")
            check(defaults.allSatisfy { !$0.hidden }, "既定では何も隠さない")
            check(defaults.first?.content == .builtin(.open), "先頭は「開く」（Finder と同じ）")
            check(defaults.contains { $0.id == PresetEntry.openWithMenuID }, "「開く」の次に「このアプリケーションで開く」の預設が入る")
            check(defaults.contains { $0.content == .builtin(.services) }, "「サービス」の預設が入る")
        }

        // 背景とデスクトップの既定
        do {
            for context in [MenuContext.background, MenuContext.desktop] {
                let defaults = MenuLayout.defaults(for: context)
                let builtins = defaults.compactMap { entry -> BuiltinItem? in
                    if case .builtin(let item) = entry.content { return item }
                    return nil
                }
                check(
                    Set(builtins) == Set(BuiltinItem.builtins(for: context)),
                    "\(context.rawValue): 背景の標準項目が全部入る")
                check(defaults.allSatisfy { !$0.hidden }, "\(context.rawValue): 既定では何も隠さない")
                check(defaults.contains { $0.id == PresetEntry.openInTerminalID }, "\(context.rawValue): 「ターミナルで開く」の預設が入る")
            }
            let allowed = BuiltinItem.builtins(for: .background)
            check(allowed == [.newFolder, .pasteItem, .showViewOptions], "背景で使える標準項目は3つ")
        }

        // 初期状態に戻す
        do {
            let custom = MenuEntry(.custom(CustomAction(kind: .script, title: "T", value: "true")))
            let reset = MenuLayout.reset([MenuEntry(.builtin(.copy)), PresetEntry.openWithMenu, custom], context: .item)
            check(reset.contains { $0.id == custom.id && $0.hidden }, "初期状態に戻しても、作った項目は隠して残す")
            check(
                reset.filter { $0.id == PresetEntry.openWithMenuID }.count == 1,
                "預設項目は重複させず既定の位置に戻す")
            check(
                MenuLayout.visible(reset).map(\.content) == MenuLayout.visible(MenuLayout.defaults(for: .item)).map(\.content),
                "初期状態に戻すと、見える並びは既定と同じ")
        }

        // 保存してある並びを直す
        do {
            let saved = [MenuEntry(.builtin(.getInfo)), MenuEntry(.builtin(.getInfo)), MenuEntry(.separator)]
            let fixed = MenuLayout.normalized(saved, context: .item)
            let allowedCount = BuiltinItem.builtins(for: .item).count
            check(
                fixed.filter { $0.content == .builtin(.getInfo) }.count == 1,
                "同じ標準の項目が2つあれば1つにする")
            check(
                fixed.count == 2 + allowedCount - 1,
                "足りない標準の項目を末尾に足す")
            check(MenuLayout.normalized(fixed, context: .item) == fixed, "直したものをもう一度直しても変わらない（読むたびに保存し直さない）")
            check(
                fixed.dropFirst(2).allSatisfy(\.hidden),
                "後から足した標準の項目は隠しておく（並びを勝手に変えない）")
            let wrongContext = MenuLayout.normalized(
                [MenuEntry(.builtin(.open)), MenuEntry(.builtin(.newFolder)), MenuEntry(.builtin(.newFolder))],
                context: .background)
            check(
                wrongContext.filter { $0.content == .builtin(.newFolder) }.count == 1,
                "背景の並びから重複と他シーンの標準項目を除く")
            check(
                wrongContext.filter { $0.content == .builtin(.open) }.isEmpty,
                "背景の並びにファイル用の標準項目は残さない")
        }

        // 実際に出す行
        do {
            let entries = [
                MenuEntry(.separator),
                MenuEntry(.builtin(.open)),
                MenuEntry(.separator),
                MenuEntry(.builtin(.rename), hidden: true),
                MenuEntry(.separator),
                MenuEntry(.builtin(.copy)),
                MenuEntry(.separator),
            ]
            let visible = MenuLayout.visible(entries).map(\.content)
            check(
                visible == [.builtin(.open), .separator, .builtin(.copy)],
                "隠したものを抜き、区切り線を先頭・末尾・連続に置かない")
            check(MenuLayout.visible([MenuEntry(.separator)]).isEmpty, "区切り線だけなら空")
        }

        // 保存の形
        do {
            let submenu = MenuEntry(
                .submenu(
                    title: "圧縮",
                    children: [
                        MenuEntry(.custom(CustomAction(kind: .script, title: "Zip", value: "zip -r {name}.zip {paths}")))
                    ]),
                icon: "archivebox",
                condition: MenuCondition(
                    kinds: [.file], extensions: ["zip", "txt"], minCount: 1, maxCount: 5))
            let entries = [
                MenuEntry(.builtin(.share), hidden: true),
                MenuEntry(
                    .custom(
                        CustomAction(
                            kind: .script, title: "Echo", value: "echo \"$@\"", runInTerminal: true))),
                MenuEntry(.separator),
                submenu,
            ]
            let data = try? JSONEncoder().encode(entries)
            let decoded = data.flatMap { try? JSONDecoder().decode([MenuEntry].self, from: $0) }
            check(decoded == entries, "JSON にして戻しても同じ（サブメニュー・条件・アイコンを含む）")

            // 旧版の保存には icon も condition も runInTerminal も無い。無くても読めること
            let legacy = """
                [{"id":"8F0B5B1E-5A7D-4A0B-9C1D-3F0E2A6C7D99","content":{"builtin":{"_0":"open"}},"hidden":false},
                 {"id":"8F0B5B1E-5A7D-4A0B-9C1D-3F0E2A6C7D98","content":{"custom":{"_0":{"kind":"script","title":"T","value":"true"}}},"hidden":true}]
                """
            let legacyEntries = legacy.data(using: .utf8).flatMap {
                try? JSONDecoder().decode([MenuEntry].self, from: $0)
            }
            check(legacyEntries?.count == 2, "旧版の保存を読める")
            check(legacyEntries?.first?.icon == nil && legacyEntries?.first?.condition == nil, "旧版ではアイコンと条件は空")
            check(legacyEntries?.last?.hidden == true, "旧版でも非表示は保たれる")
            if case .custom(let action)? = legacyEntries?.last?.content {
                check(action.runInTerminal == false, "旧版の自定义項目は runInTerminal が false")
            } else {
                check(false, "旧版の自定义項目が読める")
            }
        }

        // 表示条件
        do {
            let file = MenuCondition.SelectedItem(path: "/tmp/a.zip", isDirectory: false)
            let fileUpper = MenuCondition.SelectedItem(path: "/tmp/b.ZIP", isDirectory: false)
            let other = MenuCondition.SelectedItem(path: "/tmp/c.txt", isDirectory: false)
            let folder = MenuCondition.SelectedItem(path: "/tmp/sub", isDirectory: true)

            let onlyFiles = MenuCondition(kinds: [.file])
            check(onlyFiles.matches(items: [file], context: .item), "ファイルのみの条件はファイルに当たる")
            check(!onlyFiles.matches(items: [folder], context: .item), "ファイルのみの条件はフォルダに当たらない")
            check(!onlyFiles.matches(items: [file, folder], context: .item), "混在の選択は当たらない")
            check(onlyFiles.matches(items: [file], context: .background), "背景では条件を無視する")

            let zipOnly = MenuCondition(extensions: ["zip"])
            check(zipOnly.matches(items: [file], context: .item), "拡張子は小文字で当たる")
            check(zipOnly.matches(items: [fileUpper], context: .item), "拡張子は大文字でも当たる")
            check(zipOnly.matches(items: [file, fileUpper], context: .item), "全部が該当すれば当たる")
            check(!zipOnly.matches(items: [file, other], context: .item), "1つでも外れれば当たらない")
            check(!zipOnly.matches(items: [folder], context: .item), "フォルダは拡張子の条件に当たらない")
            check(!zipOnly.matches(items: [], context: .item), "選択が空なら当たらない")

            let ranged = MenuCondition(minCount: 1, maxCount: 2)
            check(!ranged.matches(items: [], context: .item), "最少件数未満は当たらない")
            check(ranged.matches(items: [file], context: .item), "範囲内は当たる")
            check(ranged.matches(items: [file, other], context: .item), "上限ちょうどは当たる")
            check(!ranged.matches(items: [file, other, folder], context: .item), "上限を超えると当たらない")

            check(MenuCondition().matches(items: [file], context: .item), "空の条件は常に当たる")
            check(MenuCondition().isEmpty, "空の条件は isEmpty")

            let parsed = MenuCondition.parseExtensions(" .ZIP, .txt；7z 、zip ")
            check(parsed == ["zip", "txt", "7z"], "拡張子の入力を正規化して重複を除く")
        }

        // プレースホルダー
        do {
            let paths = ["/tmp/a b.txt", "/tmp/c'd.txt"]
            let shell = ScriptTemplate.expand(
                "open {path} --name {name} --dir {dir} --all {paths}", paths: paths, directory: "/tmp/dir", shell: true)
            check(
                shell == "open '/tmp/a b.txt' --name 'a b.txt' --dir '/tmp/dir' --all '/tmp/a b.txt' '/tmp/c'\\''d.txt'",
                "シェルでは各値を単一引用符で包み、値の中の引用符も逃がす")
            let plain = ScriptTemplate.expand("{dir}\n{paths}", paths: paths, directory: "/tmp/dir", shell: false)
            check(plain == "/tmp/dir\n/tmp/a b.txt\n/tmp/c'd.txt", "プレーンテキストではパスを改行で並べる")
            check(ScriptTemplate.shellQuote("it's") == "'it'\\''s'", "単一引用符付きの値も安全に渡せる")
        }

        // サブメニューのコピーと検索
        do {
            let child = MenuEntry(.custom(CustomAction(kind: .script, title: "Child", value: "true")))
            let submenu = MenuEntry(.submenu(title: "Sub", children: [child]), condition: MenuCondition(kinds: [.file]))
            let copy = submenu.duplicated()
            check(copy.id != submenu.id, "コピーは新しい id を持つ")
            if case .submenu(_, let children) = copy.content {
                check(children.count == 1 && children[0].id != child.id, "子項目も新しい id を持つ")
            } else {
                check(false, "コピーはサブメニューのまま")
            }
            check(submenu.findEntry(child.id)?.displayTitle == "Child", "サブメニューの中から id で探せる")
            check(submenu.needsSelection, "条件の付いたサブメニューは選択が必要")
        }

        // 背景用の標準項目
        do {
            let entries = [
                MenuBarEntry(identifier: "_NS:685", title: "新建文件夹", cmdChar: "N", cmdModifiers: MenuShortcut.shift),
                MenuBarEntry(identifier: "_NS:740", title: "Paste Item", cmdChar: "V"),
                MenuBarEntry(identifier: "_NS:159", title: "Show View Options", cmdChar: "J"),
            ]
            check(MenuMatch.find(.newFolder, in: entries) == 0, "背景の標準項目を識別子で当てる")
            check(MenuMatch.find(.pasteItem, in: entries) == 1, "ペーストを識別子で当てる")
            check(MenuMatch.find(.showViewOptions, in: entries) == 2, "表示オプションを識別子で当てる")
            let noIDs = [
                MenuBarEntry(title: "New Folder", cmdChar: "N", cmdModifiers: MenuShortcut.shift),
                MenuBarEntry(title: "Paste Item", cmdChar: "V"),
                MenuBarEntry(title: "Show View Options", cmdChar: "J"),
            ]
            check(MenuMatch.find(.newFolder, in: noIDs) == 0, "識別子が変わってもショートカットで当てる")
            check(MenuMatch.find(.showViewOptions, in: noIDs) == 2, "表示オプションをショートカットで当てる")
        }

        // メニューバーの項目を名前で探す
        do {
            let titles = ["“piro”のパス名をコピー", "コピー", "“fetch.py”を圧縮"]
            check(MenuMatch.index(of: BuiltinItem.copy.names, in: titles) == 1, "完全一致を先に探す")
            check(MenuMatch.index(of: BuiltinItem.copyPath.names, in: titles) == 0, "名前の入る項目は後方で当てる")
            check(MenuMatch.index(of: BuiltinItem.compress.names, in: titles) == 2, "「“名前”を圧縮」を拾う")
            check(
                MenuMatch.index(of: BuiltinItem.compress.names, in: ["Compress “fetch.py”"]) == 0,
                "英語は前方で当てる")
            check(MenuMatch.index(of: BuiltinItem.getInfo.names, in: titles) == nil, "無ければ nil")
            check(
                MenuMatch.index(of: BuiltinItem.getInfo.names, in: ["显示简介"]) == 0,
                "簡体字の中国語も完全一致で当てる")
            check(
                MenuMatch.index(of: BuiltinItem.openInNewTab.names, in: ["以新標籤頁打開"]) == 0,
                "繁体字の中国語（zh_TW）も当てる")
            check(
                MenuMatch.index(of: BuiltinItem.openInNewTab.names, in: ["在新分頁開啟"]) == 0,
                "繁体字の中国語（zh_HK）も当てる")
            check(
                MenuMatch.index(of: BuiltinItem.copyPath.names, in: ["将“a.txt”拷贝为路径名称"]) == 0,
                "簡体字の「“名前”を圧縮」のような項目は後方で当てる")
            check(
                MenuMatch.index(of: BuiltinItem.copyPath.names, in: ["拷貝「a.txt」作為路徑名稱"]) == 0,
                "繁体字のパス名の項目も後方で当てる")
            check(
                MenuMatch.index(of: BuiltinItem.share.names, in: ["分享⋯"]) == 0,
                "中国語の「共有…」は省略記号が別字でも当てる")
            let zh = ["拷贝", "将“a.txt”拷贝为路径名称"]
            check(MenuMatch.index(of: BuiltinItem.copy.names, in: zh) == 0, "中国語でも完全一致を先に探す")
            check(MenuMatch.index(of: BuiltinItem.copyPath.names, in: zh) == 1, "中国語のパス名の項目は後方で当てる")
        }

        // メニューバー全体から言語に依らずに探す
        do {
            // 「ファイル」でも「編集」でもない言語の Finder。親のメニューの名前には頼らない
            let entries = [
                MenuBarEntry(identifier: "_NS:999", title: "Öffnen", cmdChar: "O"),
                MenuBarEntry(identifier: "_NS:715", title: "Informationen", cmdChar: "I"),
                MenuBarEntry(identifier: "_NS:938", title: "„a“ komprimieren", enabled: false),
                MenuBarEntry(identifier: "_NS:586", title: "Komprimieren"),
                MenuBarEntry(identifier: "_NS:1", title: "Kopieren", cmdChar: "c"),
                MenuBarEntry(title: "Als Pfadname kopieren", cmdChar: "C", cmdModifiers: MenuShortcut.option),
                MenuBarEntry(title: "In den Papierkorb", cmdGlyph: 23),
                MenuBarEntry(title: "Teilen …", enabled: false),
            ]
            check(MenuMatch.find(.getInfo, in: entries) == 1, "識別子で当てる")
            check(MenuMatch.find(.open, in: entries) == 0, "識別子が変わっていてもショートカットで当てる")
            check(MenuMatch.find(.compress, in: entries) == 3, "識別子が2つ当たれば有効なほう")
            check(MenuMatch.find(.copy, in: entries) == 4, "ショートカットの文字は大文字小文字を問わない")
            check(MenuMatch.find(.copyPath, in: entries) == 5, "修飾キーまで見て当てる（⌘C と ⌥⌘C を分ける）")
            check(MenuMatch.find(.moveToTrash, in: entries) == 6, "⌫ は記号で来ても当てる")
            check(MenuMatch.find(.share, in: entries) == nil, "手掛かりが何も合わなければ nil")
            check(
                MenuMatch.find(.duplicate, in: [MenuBarEntry(title: "Duplizieren", cmdChar: "D", cmdModifiers: 1)])
                    == nil,
                "修飾キーが違えば当てない")
            let english = [
                MenuBarEntry(title: "Compress “a”", enabled: false), MenuBarEntry(title: "Compress"),
            ]
            check(MenuMatch.find(.compress, in: english) == 1, "名前で探すときも完全一致を先にする")
        }

        // スクリプトの終わり方
        do {
            check(ScriptOutcome(status: 0, reason: .exit) == .success, "終了コード 0 はうまく終わった")
            check(ScriptOutcome(status: 3, reason: .exit) == .exited(3), "0 以外の終了コードは失敗")
            check(ScriptOutcome(status: 15, reason: .uncaughtSignal) == .signaled(15), "シグナルで止められたのも失敗")
            check(ScriptOutcome.success.message(stderr: "warning") == nil, "うまく終わったなら知らせない")
            check(ScriptOutcome.excerpt("  boom\n") == "boom", "標準エラーの前後の空白は落とす")
            let long = String(repeating: "x", count: 1000) + "END"
            let excerpt = ScriptOutcome.excerpt(long)
            check(excerpt.count == 601 && excerpt.hasPrefix("…") && excerpt.hasSuffix("END"), "長い標準エラーは末尾だけ見せる")
        }

        // 行き先で名前がぶつかったとき
        do {
            let taken: Set<String> = ["a.txt", "a 2.txt", "folder"]
            check(UniqueName.make(for: "b.txt", exists: taken.contains) == "b.txt", "空いていればそのまま")
            check(UniqueName.make(for: "a.txt", exists: taken.contains) == "a 3.txt", "拡張子の前に番号を足す")
            check(UniqueName.make(for: "folder", exists: taken.contains) == "folder 2", "拡張子が無ければ末尾に足す")
        }

        // 元のメニューを使うフォルダ
        do {
            let folders = ["/Volumes/HIKSEMI/.CloudStorage/Data/Gocci-Gocci", "/Users/me/Work/"]
            check(
                FolderExclusion.contains("/Volumes/HIKSEMI/.CloudStorage/Data/Gocci-Gocci", in: folders), "フォルダそのものが当たる"
            )
            check(
                FolderExclusion.contains("/Volumes/HIKSEMI/.CloudStorage/Data/Gocci-Gocci/Musics/a.mp3", in: folders),
                "その下のものが当たる")
            check(
                !FolderExclusion.contains("/Volumes/HIKSEMI/.CloudStorage/Data/Gocci-Gocci2/a", in: folders),
                "名前の頭が同じだけの別フォルダは当たらない")
            check(FolderExclusion.contains("/Users/me/Work/x", in: folders), "末尾の / があっても当たる")
            check(!FolderExclusion.contains("/Users/me/Workshop", in: folders), "末尾の / があっても別フォルダは当たらない")
            check(!FolderExclusion.contains("/Users/me/Work", in: []), "一覧が空なら当たらない")
        }

        // 識別子が被っていないこと
        do {
            let all = BuiltinItem.allCases.flatMap(\.identifiers)
            check(Set(all).count == all.count, "メニューバーの識別子が項目どうしで被らない")
        }

        print(failures == 0 ? "selftest: all passed" : "selftest: \(failures) failed")
        return failures == 0 ? 0 : 1
    }

    private static func check(_ condition: Bool, _ name: String) {
        if condition {
            print("  ok  \(name)")
        } else {
            failures += 1
            print("  NG  \(name)")
        }
    }
}
