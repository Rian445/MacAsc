import AppKit

/// Helpers for running command-line tools and Terminal scripts
enum Shell {
    
    /// Runs a tool and returns its standard output. Blocks, so call it off the main thread.
    static func output(of path: String, _ arguments: [String], environment: [String: String]? = nil) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if let environment { process.environment = environment }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        // Read before waiting: a tool that fills the pipe would otherwise never exit
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }
    
    /// Writes an executable `.command` file, which macOS opens in Terminal
    static func writeCommandFile(named name: String, script: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }
    
    static func openInTerminal(named name: String, script: String) {
        do {
            NSWorkspace.shared.open(try writeCommandFile(named: name, script: script))
        } catch {
            NSLog("Failed to open \(name) in Terminal: \(error.localizedDescription)")
        }
    }
    
    /// The app's environment plus the usual tool folders, which apps opened from Finder don't get
    static func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        var extraPaths = [
            "/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/local/sbin",
            "\(home)/.npm-global/bin", "\(home)/.cargo/bin", "\(home)/.bun/bin", "\(home)/.local/bin",
            "/usr/bin", "/bin", "/usr/sbin", "/sbin"
        ]
        // Newest installed nvm version of Node
        let nvmVersions = "\(home)/.nvm/versions/node"
        if let latest = try? FileManager.default.contentsOfDirectory(atPath: nvmVersions)
            .max(by: { $0.compare($1, options: .numeric) == .orderedAscending }) {
            extraPaths.insert("\(nvmVersions)/\(latest)/bin", at: 0)
        }
        
        var paths = (environment["PATH"] ?? "").components(separatedBy: ":").filter { !$0.isEmpty }
        for path in extraPaths where !paths.contains(path) {
            paths.insert(path, at: 0)
        }
        environment["PATH"] = paths.joined(separator: ":")
        return environment
    }
    
    /// Finds a tool in known locations, then by asking the user's login shell. Blocks while the shell runs.
    static func locate(names: [String], candidates: [String]) -> String? {
        let fileManager = FileManager.default
        if let path = candidates.map({ NSString(string: $0).expandingTildeInPath }).first(where: fileManager.fileExists) {
            return path
        }
        let environment = environment()
        for name in names {
            guard let data = try? output(of: "/bin/zsh", ["-l", "-c", "which \(name)"], environment: environment) else { continue }
            let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if !path.isEmpty, fileManager.fileExists(atPath: path) { return path }
        }
        return nil
    }
    
    // MARK: - Terminal command processes
    
    /// IDs of the custom commands currently running in Terminal
    static func runningCommandIds() -> Set<UUID> {
        guard let data = try? output(of: "/bin/ps", ["-eo", "command"]) else { return [] }
        return Set(String(decoding: data, as: UTF8.self).components(separatedBy: .newlines).compactMap { line in
            guard let start = line.range(of: "custom_command_"),
                  let end = line.range(of: ".command", range: start.upperBound..<line.endIndex) else { return nil }
            return UUID(uuidString: String(line[start.upperBound..<end.lowerBound]))
        })
    }
    
    /// Sends Ctrl+C four times to every process (and its group) whose command line contains one of `patterns`
    static func interruptProcesses(matching patterns: [String]) {
        guard let data = try? output(of: "/bin/ps", ["-eo", "pid,pgid,command"]) else { return }
        var pids = Set<Int32>(), groups = Set<Int32>()
        for line in String(decoding: data, as: UTF8.self).components(separatedBy: .newlines)
        where patterns.contains(where: line.contains) {
            let fields = line.split(separator: " ", maxSplits: 2)
            // Never signal ourselves, our own group or system processes
            guard fields.count == 3, let pid = Int32(fields[0]), let group = Int32(fields[1]),
                  pid > 1, group > 1, pid != getpid(), group != getpgrp() else { continue }
            pids.insert(pid)
            groups.insert(group)
        }
        guard !pids.isEmpty else { return }
        for _ in 1...4 {
            groups.forEach { kill(-$0, SIGINT) }
            pids.forEach { kill($0, SIGINT) }
            usleep(100_000)
        }
    }
}
