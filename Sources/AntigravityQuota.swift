import Foundation

struct AgyUsageGroup: Identifiable {
    let id = UUID()
    var name: String
    var description: String
    var quotas: [AgyUsageQuota]
}

struct AgyUsageQuota: Identifiable {
    let id = UUID()
    var category: String = ""
    var limitType: String = ""
    var fraction: Double = 1.0
    var percent: Int = 100
    var percentageString: String = "100.00%"
    var refreshString: String = "Quota available"
    var resetTime: String = ""
}

/// Finds the Antigravity CLI and reads its `/usage` output
enum AntigravityQuota {
    
    static func locateCLI() -> String? {
        Shell.locate(names: ["agy", "antigravity"], candidates: [
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/opt/homebrew/bin/antigravity",
            "/usr/local/bin/antigravity",
            "~/.gemini/bin/agy",
            "~/.gemini/bin/antigravity",
            "~/.antigravity/bin/antigravity",
            "~/.local/bin/agy",
            "~/.local/bin/antigravity"
        ])
    }
    
    /// Reads the JSON output, or the text output if there are no JSON groups (`groups` is then empty)
    static func parse(_ data: Data, now: Date = Date()) -> (groups: [AgyUsageGroup], quotas: [AgyUsageQuota]) {
        if let response = try? JSONDecoder().decode(Response.self, from: data),
           let groups = response.command?.data?.groups, !groups.isEmpty {
            let parsed = groups.map { group in
                AgyUsageGroup(name: group.name, description: group.description ?? "", quotas: (group.buckets ?? []).map {
                    quota(from: $0, category: group.name, now: now)
                })
            }
            return (parsed, parsed.flatMap(\.quotas))
        }
        let lines = String(decoding: data, as: UTF8.self).components(separatedBy: .newlines)
        return ([], lines.compactMap { quota(fromLine: $0, now: now) })
    }
    
    // MARK: - Private
    
    private struct Response: Decodable {
        struct Command: Decodable { let data: Usage? }
        struct Usage: Decodable { let groups: [Group]? }
        struct Group: Decodable {
            let name: String
            let description: String?
            let buckets: [Bucket]?
        }
        struct Bucket: Decodable {
            let name: String
            let remaining_fraction: Double?
            let reset_time: String?
        }
        let command: Command?
    }
    
    private static func quota(from bucket: Response.Bucket, category: String, now: Date) -> AgyUsageQuota {
        let fraction = max(0, min(1, bucket.remaining_fraction ?? 1))
        var result = AgyUsageQuota(category: category, limitType: bucket.name, fraction: fraction,
                                   percent: Int((fraction * 100).rounded()),
                                   percentageString: String(format: "%.2f%%", fraction * 100))
        if fraction < 0.99999, let reset = bucket.reset_time, !reset.isEmpty {
            if let date = parseDate(reset) {
                result.refreshString = countdown(to: date, from: now)
                result.resetTime = resetLabel(date)
            } else {
                result.resetTime = reset
            }
        }
        return result
    }
    
    /// Parses a line such as "Gemini Models Weekly Limit Remaining 99% 2026-01-01T00:00:00Z"
    private static func quota(fromLine line: String, now: Date) -> AgyUsageQuota? {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = line.components(separatedBy: "%")
        guard !line.hasPrefix("Quota:"), parts.count >= 2 else { return nil }
        let words = parts[0].components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        guard let percent = words.last.flatMap(Double.init) else { return nil }
        
        let label = words.dropLast().joined(separator: " ")
        let limit = ["Weekly Limit Remaining", "Five Hour Limit Remaining", "Limit Remaining"].first(where: label.contains)
        let category = limit.map { label.replacingOccurrences(of: $0, with: "").trimmingCharacters(in: .whitespaces) }
        let reset = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let date = parseDate(reset)
        
        return AgyUsageQuota(
            category: category ?? label,
            limitType: limit ?? "Limit",
            fraction: percent / 100,
            percent: Int(percent.rounded()),
            percentageString: String(format: "%.2f%%", percent),
            refreshString: date.map { countdown(to: $0, from: now) } ?? (percent >= 99.999 ? "Quota available" : reset),
            resetTime: date.map(resetLabel) ?? reset
        )
    }
    
    private static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }
    
    private static func countdown(to date: Date, from now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        guard seconds > 0 else { return "Quota available" }
        let minutes = Int(seconds) / 60
        return minutes >= 60 ? "Refreshes in \(minutes / 60)h \(minutes % 60)m" : "Refreshes in \(minutes)m"
    }
    
    private static func resetLabel(_ date: Date) -> String {
        "Resets " + DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .short)
    }
}
