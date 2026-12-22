import AppKit
import UniformTypeIdentifiers

// 执行自己添加的项目。失败时给出提示，避免“点了却什么都没发生”。

struct ActionError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@MainActor
enum Actions {
    static func run(_ action: CustomAction, on paths: [String], context: MenuContext, folder: String?) {
        guard !paths.isEmpty else {
            NSSound.beep()
            return
        }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        let directory = workingDirectory(paths: paths, folder: folder)
        do {
            switch action.kind {
            case .script:
                let script = ScriptTemplate.expand(action.value, paths: paths, directory: directory, shell: true)
                if action.runInTerminal {
                    try runInTerminal(script: script, paths: paths, directory: directory, action: action)
                } else {
                    try runScript(script, arguments: paths, directory: directory) { outcome, stderr in
                        guard let detail = outcome.message(stderr: stderr) else { return }
                        report(title: action.displayTitle, detail: detail)
                    }
                }
            case .openWith:
                let config = NSWorkspace.OpenConfiguration()
                NSWorkspace.shared.open(
                    urls, withApplicationAt: URL(fileURLWithPath: action.value), configuration: config
                ) { _, error in
                    guard let error else { return }
                    Task { @MainActor in report(action, error) }
                }
            case .copyTo:
                try transfer(urls, to: action.value, move: false)
            case .moveTo:
                try transfer(urls, to: action.value, move: true)
            case .openWithMenu:
                // 动态子菜单的项会被当成 openWith 执行；直接选中父项不应发生
                NSSound.beep()
            case .openInTerminal:
                try openTerminal(at: directory, action: action)
            case .newFile:
                try createFile(fromTemplate: action.value, in: directory)
            case .copyText:
                let text = ScriptTemplate.expand(action.value, paths: paths, directory: directory, shell: false)
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
            }
        } catch {
            report(action, error)
        }
    }

    /// 打开“其他…”选择应用后打开所选项目
    static func openWithOther(paths: [String]) {
        guard !paths.isEmpty else {
            NSSound.beep()
            return
        }
        let panel = NSOpenPanel()
        panel.title = L.chooseApplication
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        NSApp.activate()
        guard panel.runModal() == .OK, let app = panel.url else { return }
        let config = NSWorkspace.OpenConfiguration()
        let name = app.deletingPathExtension().lastPathComponent
        NSWorkspace.shared.open(
            paths.map { URL(fileURLWithPath: $0) }, withApplicationAt: app, configuration: config
        ) { _, error in
            guard let error else { return }
            Task { @MainActor in report(title: name, detail: error.localizedDescription) }
        }
    }

    /// 背景菜单里第一个路径是当前文件夹；普通场景第一个是文件夹取自身，是文件取父目录
    static func workingDirectory(paths: [String], folder: String?) -> String {
        guard let first = paths.first else { return folder ?? NSHomeDirectory() }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: first, isDirectory: &isDirectory), isDirectory.boolValue {
            return first
        }
        return (first as NSString).deletingLastPathComponent
    }

    // MARK: - 脚本

    /// 用 /bin/zsh -c 运行脚本，路径作为 "$@" 传入。不等待结束，结束后回调
    private static func runScript(
        _ script: String, arguments: [String], directory: String,
        finished: @escaping @MainActor (ScriptOutcome, String) -> Void
    ) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // -c 之后的第一个参数会成为 $0，所以补一个名字，让所有路径进入 "$@"
        process.arguments = ["-c", script, "ocomenu"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: directory, isDirectory: true)

        // 持续读取标准错误，防止管道写满把脚本卡住
        let pipe = Pipe()
        let errors = ErrorBuffer(pipe.fileHandleForReading)
        process.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { _ in errors.drain() }
        process.terminationHandler = { process in
            // 脚本留下的子进程可能还握着管道；结束通知不等它。本体写的内容已在管道里，直接读尽
            pipe.fileHandleForReading.readabilityHandler = nil
            errors.drain()
            let outcome = ScriptOutcome(status: process.terminationStatus, reason: process.terminationReason)
            let text = errors.text
            Task { @MainActor in finished(outcome, text) }
        }
        try process.run()
    }

    /// 在终端窗口里运行脚本：写一个临时 .command 文件再交给“终端”打开，不需要额外的自动化权限
    private static func runInTerminal(script: String, paths: [String], directory: String, action: CustomAction)
        throws
    {
        var command = "/bin/zsh -c \(ScriptTemplate.shellQuote(script)) ocomenu"
        for path in paths { command += " " + ScriptTemplate.shellQuote(path) }
        let url = try writeCommandFile(
            lines: [
                "#!/bin/zsh",
                "cd \(ScriptTemplate.shellQuote(directory))",
                command,
            ])
        try launchTerminal(with: url, action: action)
    }

    /// 在目录中打开一个交互式终端窗口
    private static func openTerminal(at directory: String, action: CustomAction) throws {
        let url = try writeCommandFile(
            lines: [
                "#!/bin/zsh",
                "cd \(ScriptTemplate.shellQuote(directory))",
                "exec /bin/zsh -l",
            ])
        try launchTerminal(with: url, action: action)
    }

    private static func writeCommandFile(lines: [String]) throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("ocomenu-\(UUID().uuidString.prefix(8)).command")
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private static func launchTerminal(with scriptURL: URL, action: CustomAction) throws {
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            throw ActionError(L.terminalNotFound)
        }
        let name = action.displayTitle
        NSWorkspace.shared.open(
            [scriptURL], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration()
        ) { _, error in
            guard let error else { return }
            Task { @MainActor in report(title: name, detail: error.localizedDescription) }
        }
    }

    /// 启动时清理一天前的临时 .command 文件
    static func cleanupTemporaryScripts() {
        let manager = FileManager.default
        let dir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        guard let files = try? manager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        for url in files
        where url.lastPathComponent.hasPrefix("ocomenu-") && url.pathExtension == "command" {
            if let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                date < cutoff
            {
                try? manager.removeItem(at: url)
            }
        }
    }

    // MARK: - 文件操作

    /// 按模板新建文件，重名时自动加序号
    private static func createFile(fromTemplate template: String, in directory: String) throws {
        guard !template.isEmpty else { throw ActionError(L.templateNotSet) }
        let manager = FileManager.default
        let templateURL = URL(fileURLWithPath: template)
        guard manager.fileExists(atPath: templateURL.path) else {
            throw ActionError(L.templateNotFound(template))
        }
        let dirURL = URL(fileURLWithPath: directory, isDirectory: true)
        let name = UniqueName.make(for: templateURL.lastPathComponent) {
            manager.fileExists(atPath: dirURL.appendingPathComponent($0).path)
        }
        try manager.copyItem(at: templateURL, to: dirURL.appendingPathComponent(name))
    }

    /// 重名时追加“ 2”。与 Finder 一致
    private static func transfer(_ urls: [URL], to folder: String, move: Bool) throws {
        let destination = URL(fileURLWithPath: folder, isDirectory: true)
        let manager = FileManager.default
        for url in urls {
            let name = UniqueName.make(for: url.lastPathComponent) {
                manager.fileExists(atPath: destination.appendingPathComponent($0).path)
            }
            let target = destination.appendingPathComponent(name)
            if move {
                try manager.moveItem(at: url, to: target)
            } else {
                try manager.copyItem(at: url, to: target)
            }
        }
    }

    // MARK: - 提示

    private static func report(_ action: CustomAction, _ error: any Error) {
        report(title: action.displayTitle, detail: error.localizedDescription)
    }

    private static func report(title: String, detail: String) {
        log.error("custom item failed: \(detail, privacy: .public)")
        let alert = NSAlert()
        alert.messageText = L.actionFailed(title)
        alert.informativeText = detail
        NSApp.activate()
        alert.runModal()
    }
}

/// 脚本的结束方式
enum ScriptOutcome: Equatable, Sendable {
    case success
    case exited(Int32)
    case signaled(Int32)

    init(status: Int32, reason: Process.TerminationReason) {
        switch reason {
        case .uncaughtSignal: self = .signaled(status)
        default: self = status == 0 ? .success : .exited(status)
        }
    }

    /// 要提示的文字；正常结束返回 nil
    func message(stderr: String) -> String? {
        let status: String
        switch self {
        case .success: return nil
        case .exited(let code): status = L.scriptExited(code)
        case .signaled(let signal): status = L.scriptSignaled(signal)
        }
        let excerpt = Self.excerpt(stderr)
        return excerpt.isEmpty ? status : status + "\n\n" + excerpt
    }

    /// 只保留标准错误末尾 600 字，原因通常在最后
    static func excerpt(_ text: String, limit: Int = 600) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return "…" + String(trimmed.suffix(limit))
    }
}

/// 收集脚本标准错误。读取方与结束通知来自后台线程
private final class ErrorBuffer: @unchecked Sendable {
    private static let capacity = 16 * 1024

    private let handle: FileHandle
    private let lock = NSLock()
    private var data = Data()

    init(_ handle: FileHandle) {
        self.handle = handle
        let fd = handle.fileDescriptor
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
    }

    func drain() {
        lock.lock()
        defer { lock.unlock() }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(handle.fileDescriptor, &buffer, buffer.count)
            if count > 0 {
                data.append(contentsOf: buffer[0..<count])
                if data.count > Self.capacity { data.removeFirst(data.count - Self.capacity) }
            } else {
                if count == 0 { handle.readabilityHandler = nil }
                return
            }
        }
    }

    var text: String {
        lock.lock()
        defer { lock.unlock() }
        return String(decoding: data, as: UTF8.self)
    }
}
