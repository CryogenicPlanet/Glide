import CryptoKit
import Foundation
import Search

/// Only hashed destination keys and timestamps. No titles, names or queries.
struct Usage {
  private static let key = "glideSelectionHistoryV2"
  private var history: SelectionHistory
  private let legacy: [String: Int]
  private var weights: [String: Int] = [:]
  init() {
    let saved = UserDefaults.standard.data(forKey: Self.key)
    history =
      saved.flatMap { try? JSONDecoder().decode(SelectionHistory.self, from: $0) }
      ?? SelectionHistory()
    // Old picks have no timestamps. Use a small tie-breaker until new choices replace them.
    let old = UserDefaults.standard.stringArray(forKey: "recentGlideSelections") ?? []
    legacy = Dictionary(old.prefix(10).map { ($0, 4) }, uniquingKeysWith: max)
    refresh()
  }
  mutating func refresh() {
    weights = history.boosts(at: Date())
    if weights.isEmpty && UserDefaults.standard.data(forKey: Self.key) == nil { weights = legacy }
  }
  private func fingerprint(_ entry: Entry) -> String {
    Data(SHA256.hash(data: Data(entry.id.utf8))).base64EncodedString()
  }
  func boost(_ entry: Entry) -> Int {
    weights.isEmpty ? 0 : weights[fingerprint(entry)] ?? 0
  }
  mutating func record(_ entry: Entry) {
    history.record(fingerprint(entry), at: Date())
    if let data = try? JSONEncoder().encode(history) {
      UserDefaults.standard.set(data, forKey: Self.key)
      UserDefaults.standard.removeObject(forKey: "recentGlideSelections")
    }
    refresh()
  }
}
