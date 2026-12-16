import Foundation

/// A single turn's context window, not the cumulative token bill for a thread.
public struct ContextUsage: Equatable {
    public let used: Int
    public let capacity: Int

    public init?(used: Int, capacity: Int) {
        guard used >= 0, capacity > 0 else { return nil }
        self.used = used
        self.capacity = capacity
    }

    public var fraction: Double { min(1, Double(used) / Double(capacity)) }
    public var label: String { "\(Self.short(used)) / \(Self.short(capacity))" }

    private static func short(_ number: Int) -> String {
        guard number >= 1000 else { return String(number) }
        let millions = number >= 1_000_000
        let value = Double(number) / (millions ? 1_000_000 : 1000)
        let precision = value < 100 && (value * 10).rounded() != value.rounded() * 10 ? 1 : 0
        return String(format: "%.*f", locale: Locale(identifier: "en_US_POSIX"), precision, value)
            + (millions ? "M" : "k")
    }

    public static func notification(_ data: Data) -> ContextUsage? {
        struct Params: Decodable {
            struct Usage: Decodable {
                struct Last: Decodable { let totalTokens: Int }
                let last: Last
                let modelContextWindow: Int
            }
            let tokenUsage: Usage
        }
        guard let usage = try? JSONDecoder().decode(Params.self, from: data).tokenUsage else { return nil }
        return ContextUsage(used: usage.last.totalTokens, capacity: usage.modelContextWindow)
    }

    /// Local fallback is explicitly opt-in. Only parse token_count event records.
    static func rolloutTail(_ data: Data) -> ContextUsage? {
        struct Record: Decodable {
            struct Payload: Decodable {
                struct Info: Decodable {
                    struct Last: Decodable { let total_tokens: Int? }
                    let last_token_usage: Last?
                    let model_context_window: Int?
                }
                let type: String
                let info: Info?
            }
            let type: String
            let payload: Payload
        }
        let marker = Data(#""token_count""#.utf8)
        let decoder = JSONDecoder()
        for line in data.split(separator: 10).reversed() where line.range(of: marker) != nil {
            guard let record = try? decoder.decode(Record.self, from: line),
                  record.type == "event_msg", record.payload.type == "token_count" else { continue }
            guard let used = record.payload.info?.last_token_usage?.total_tokens,
                  let capacity = record.payload.info?.model_context_window else { return nil }
            return ContextUsage(used: used, capacity: capacity)
        }
        return nil
    }

    /// Only the most recently written rollout is eligible. Never substitute an
    /// unrelated, older thread if a new one has no usage or hasn't finished yet.
    public static func latest(in sessions: URL) -> ContextUsage? {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard let files = FileManager.default.enumerator(at: sessions,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return nil }
        var newest: (url: URL, date: Date)?
        for case let url as URL in files {
            guard url.lastPathComponent.hasPrefix("rollout-"), url.pathExtension == "jsonl",
                  let info = try? url.resourceValues(forKeys: keys), info.isRegularFile == true,
                  info.isSymbolicLink != true, let date = info.contentModificationDate,
                  date > (newest?.date ?? .distantPast) else { continue }
            newest = (url, date)
        }
        guard let url = newest?.url, let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        do {
            let end = try file.seekToEnd()
            let limit: UInt64 = 512 * 1024
            try file.seek(toOffset: end > limit ? end - limit : 0)
            guard let data = try file.read(upToCount: Int(limit)) else { return nil }
            return rolloutTail(data)
        } catch { return nil }
    }
}
