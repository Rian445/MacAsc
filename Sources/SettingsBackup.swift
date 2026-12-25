import Foundation

/// Reads and writes the settings backup file: a flat JSON object of `key: "TAG:payload"`.
///
/// Every value is converted to the type its setting expects, because older versions exported
/// booleans and numbers as text (`false` became the string "0"), which the app then ignored.
enum SettingsBackup {
    enum Kind {
        case bool, int, string, strings, ints, data
    }
    
    static let settings: [(key: String, kind: Kind)] = [
        ("TweakDiskInsight", .bool),
        ("TweakCustomCommands", .bool),
        ("TweakQuickNote", .bool),
        ("TweakScreenRecorder", .bool),
        ("TweakTimeTracker", .bool),
        ("TweakSystem", .bool),
        ("DashboardTabOrder", .ints),
        ("TabKeyboardShortcuts", .data),
        ("CustomCommandFolderOrder", .strings),
        ("QuickNoteFolderOrder", .strings),
        ("TimeEventFolderOrder", .strings),
        ("PinnedFolders", .data),
        ("CustomCommands", .data),
        ("QuickNotes", .data),
        ("SavedTimeEvents", .data),
        ("CachedStorageBreakdown", .data),
        ("ScreenRecordResolution", .string),
        ("ScreenRecordCaptureMode", .string),
        ("ScreenRecordSavePath", .string),
        ("ScreenRecordMicEnabled", .bool),
        ("ScreenRecordFps", .int),
        ("ScreenRecordQuality", .string),
        ("SelectedLogo", .string),
        ("SelectedRecordLogo", .string),
        ("SelectedAppTheme", .string)
    ]
    
    // MARK: - Export
    
    static func export(from defaults: UserDefaults) -> [String: String] {
        var result: [String: String] = [:]
        for (key, kind) in settings {
            guard let stored = defaults.object(forKey: key),
                  let value = convert(stored, to: kind) else { continue }
            result[key] = encode(value)
        }
        return result
    }
    
    private static func encode(_ value: Any) -> String? {
        switch value {
        case let data as Data:
            return "DATA:" + data.base64EncodedString()
        case let string as String:
            return "STR:" + Data(string.utf8).base64EncodedString()
        case let bool as Bool where isBoolean(value):
            return "BOOL:" + (bool ? "true" : "false")
        case let ints as [Int]:
            return (try? JSONEncoder().encode(ints)).map { "INTARR:" + $0.base64EncodedString() }
        case let strings as [String]:
            return (try? JSONEncoder().encode(strings)).map { "STRARR:" + $0.base64EncodedString() }
        default:
            // Numbers use PLIST so that older app versions can read them too
            return (try? PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0))
                .map { "PLIST:" + $0.base64EncodedString() }
        }
    }
    
    // MARK: - Restore
    
    /// Writes a backup's settings into `defaults`. Keys this version doesn't use, such as the
    /// AI chat data in older backups, are skipped. Settings missing from the backup are left as they are.
    static func restore(_ backup: [String: String], into defaults: UserDefaults) {
        for (key, kind) in settings {
            guard let text = backup[key],
                  let decoded = decode(text),
                  let value = convert(decoded, to: kind) else { continue }
            defaults.set(value, forKey: key)
        }
    }
    
    /// Fixes booleans and numbers that an earlier version's restore saved as text.
    static func repairStoredTypes(in defaults: UserDefaults) {
        for (key, kind) in settings where kind == .bool || kind == .int {
            guard let text = defaults.object(forKey: key) as? String,
                  let value = convert(text, to: kind) else { continue }
            defaults.set(value, forKey: key)
        }
    }
    
    private static func decode(_ text: String) -> Any? {
        func payload(after tag: String) -> Data? {
            Data(base64Encoded: String(text.dropFirst(tag.count)))
        }
        if text.hasPrefix("BOOL:") { return text == "BOOL:true" }
        if text.hasPrefix("STR:") { return payload(after: "STR:").flatMap { String(data: $0, encoding: .utf8) } }
        if text.hasPrefix("INTARR:") { return payload(after: "INTARR:").flatMap { try? JSONDecoder().decode([Int].self, from: $0) } }
        if text.hasPrefix("STRARR:") { return payload(after: "STRARR:").flatMap { try? JSONDecoder().decode([String].self, from: $0) } }
        if text.hasPrefix("DATA:") { return payload(after: "DATA:") }
        if text.hasPrefix("PLIST:") {
            return payload(after: "PLIST:").flatMap { try? PropertyListSerialization.propertyList(from: $0, options: [], format: nil) }
        }
        // The first backup versions stored data without a tag
        return Data(base64Encoded: text)
    }
    
    // MARK: - Type conversion
    
    private static func convert(_ value: Any, to kind: Kind) -> Any? {
        switch kind {
        case .bool:
            if let number = value as? NSNumber { return number.boolValue }
            switch (value as? String)?.lowercased() {
            case "1", "true", "yes": return true
            case "0", "false", "no": return false
            default: return nil
            }
        case .int:
            if let number = value as? NSNumber { return number.intValue }
            return (value as? String).flatMap { Int($0) }
        case .string: return value as? String
        case .strings: return value as? [String]
        case .ints: return value as? [Int]
        case .data: return value as? Data
        }
    }
    
    private static func isBoolean(_ value: Any) -> Bool {
        CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
    }
}
