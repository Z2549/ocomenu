import AppKit
import Foundation

/// 由第三方应用安装的访达扩展（Finder Sync）
struct FinderExtensionInfo: Equatable, Sendable {
    var bundleIdentifier: String
    var name: String
    var version: String
    var path: String
    var enabled: Bool
}

/// 访达右键菜单里的系统快捷操作（pbs 的 FinderActive）
struct QuickActionInfo: Equatable, Sendable {
    var key: String
    var title: String
    var enabled: Bool
}

/// 系统项管理：访达扩展与快捷操作。直接调用 macOS 自带的 pluginkit / defaults
@MainActor
enum SystemIntegration {
    /// 运行命令行工具并等待结束
    static func run(_ executable: String, _ arguments: [String]) -> (status: Int32, out: String, err: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus, String(decoding: outData, as: UTF8.self),
            String(decoding: errData, as: UTF8.self)
        )
    }

    // MARK: - 访达扩展

    /// 列出 Finder Sync 扩展。pluginkit 首列 + 表示启用，- 表示停用
    static func finderExtensions() -> [FinderExtensionInfo] {
        let result = run("/usr/bin/pluginkit", ["-m", "-v", "-p", "com.apple.FinderSync"])
        var seen = Set<String>()
        var infos: [FinderExtensionInfo] = []
        for line in result.out.split(separator: "\n") {
            let text = String(line)
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let enabled = !text.hasPrefix("-")
            var rest = trimmed
            if rest.hasPrefix("+") || rest.hasPrefix("-") {
                rest.removeFirst()
            }
            rest = rest.trimmingCharacters(in: .whitespaces)
            let parts = rest.components(separatedBy: "\t")
            let idPart = parts[0].trimmingCharacters(in: .whitespaces)
            guard !idPart.isEmpty else { continue }

            var identifier = idPart
            var version = ""
            if let open = idPart.lastIndex(of: "("), let close = idPart.lastIndex(of: ")"), open < close {
                identifier = String(idPart[..<open]).trimmingCharacters(in: .whitespaces)
                version = String(idPart[idPart.index(after: open)..<close])
            }
            guard !identifier.isEmpty, seen.insert(identifier).inserted else { continue }
            let path = parts.count >= 4 ? parts[3].trimmingCharacters(in: .whitespaces) : ""
            infos.append(
                FinderExtensionInfo(
                    bundleIdentifier: identifier,
                    name: displayName(forExtension: identifier, path: path),
                    version: version,
                    path: path,
                    enabled: enabled))
        }
        return infos.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func displayName(forExtension identifier: String, path: String) -> String {
        if !path.isEmpty {
            // 取所在宿主应用的名字：/Applications/Keka.app/Contents/PlugIns/...appex → Keka
            let components = URL(fileURLWithPath: path).pathComponents
            if let app = components.last(where: { $0.hasSuffix(".app") }) {
                return (app as NSString).deletingPathExtension
            }
            if let bundle = Bundle(path: path) {
                if let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !name.isEmpty {
                    return name
                }
                if let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String, !name.isEmpty {
                    return name
                }
            }
        }
        return identifier
    }

    /// 启用或停用访达扩展。成功返回 nil，失败返回错误说明
    static func setFinderExtension(identifier: String, enabled: Bool) -> String? {
        let result = run("/usr/bin/pluginkit", ["-e", enabled ? "use" : "ignore", "-i", identifier])
        guard result.status == 0 else {
            let message = result.err.trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? L.operationFailed : message
        }
        return nil
    }

    // MARK: - 快捷操作

    private static let quickActionTitles: [String: (ja: String, en: String, zh: String)] = [
        "APPEXTENSION-com.apple.finder.CreatePDFQuickAction": ("PDFを作成", "Create PDF", "创建 PDF"),
        "APPEXTENSION-com.apple.finder.MarkupQuickAction": ("マークアップ", "Markup", "标记"),
        "APPEXTENSION-com.apple.finder.RotateQuickAction": ("回転", "Rotate", "旋转"),
        "APPEXTENSION-com.apple.finder.TrimQuickAction": ("トリム", "Trim", "修剪"),
        "is.workflow.actions.image.convert.finder": ("画像を変換", "Convert Image", "转换图像"),
        "is.workflow.actions.image.removebackground": ("背景を削除", "Remove Background", "移除背景"),
    ]

    private static func readFinderActive() -> [String: Any] {
        let result = run("/usr/bin/defaults", ["export", "pbs", "-"])
        guard result.status == 0,
            let data = result.out.data(using: .utf8),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
            let root = plist as? [String: Any],
            let active = root["FinderActive"] as? [String: Any]
        else { return [:] }
        return active
    }

    static func quickActions() -> [QuickActionInfo] {
        let active = readFinderActive()
        return active.keys.map { key in
            let value = active[key]
            let enabled: Bool
            if let int = value as? Int {
                enabled = int != 0
            } else if let bool = value as? Bool {
                enabled = bool
            } else {
                enabled = false
            }
            let title: String
            if let names = quickActionTitles[key] {
                title = L.t(names.ja, names.en, names.zh)
            } else {
                title = key
            }
            return QuickActionInfo(key: key, title: title, enabled: enabled)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// 修改后调用 `killall pbs` 让系统重新读取。成功返回 nil
    static func setQuickAction(key: String, enabled: Bool) -> String? {
        var active = readFinderActive()
        var values: [String: Int] = [:]
        for (k, v) in active {
            if let int = v as? Int {
                values[k] = int
            } else if let bool = v as? Bool {
                values[k] = bool ? 1 : 0
            }
        }
        values[key] = enabled ? 1 : 0
        active.removeAll()
        var arguments = ["write", "pbs", "FinderActive", "-dict"]
        for (k, v) in values.sorted(by: { $0.key < $1.key }) {
            arguments += [k, "-int", String(v)]
        }
        let result = run("/usr/bin/defaults", arguments)
        guard result.status == 0 else {
            let message = result.err.trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? L.operationFailed : message
        }
        // pbs 是用户级守护进程，结束后会按需重启；失败不影响已写入的偏好
        _ = run("/usr/bin/killall", ["pbs"])
        return nil
    }
}
