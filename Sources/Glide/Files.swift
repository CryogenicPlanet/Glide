import CoreServices
import Foundation
import Search

/// Spotlight filename metadata only. Keep synchronous gathering off the UI actor.
actor FileLookup {
  func find(_ terms: String) async throws -> [Entry] {
    try Task.checkCancellation()
    let words = terms.split(whereSeparator: { $0.isWhitespace })
    let expression = words.map { word in
      let escaped = word.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "*", with: "\\*")
      return "kMDItemFSName == \"*\(escaped)*\"cd"
    }.joined(separator: " && ")
    guard let query = MDQueryCreate(nil, expression as CFString, nil, nil) else {
      throw LookupFailure("Spotlight query unavailable.")
    }
    MDQuerySetMaxCount(query, 500)
    MDQuerySetSearchScope(query, [NSHomeDirectory()] as CFArray, 0)
    guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else {
      throw LookupFailure("Spotlight unavailable.")
    }
    try Task.checkCancellation()
    var rows = [Entry]()
    let home = NSHomeDirectory() + "/"
    for i in 0..<min(MDQueryGetResultCount(query), 500) {
      guard let raw = MDQueryGetResultAtIndex(query, i) else { continue }
      let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
      guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String,
        path.hasPrefix(home), !path.contains("/."), !path.contains(".app/"),
        !path.hasPrefix(home + "Library/"), !path.hasPrefix(home + "Documents/Skydive/")
      else { continue }
      let url = URL(fileURLWithPath: path, isDirectory: false)
      guard
        !["app", "key", "pem", "p12", "pfx", "keychain-db"].contains(url.pathExtension.lowercased())
      else { continue }
      let folder = url.deletingLastPathComponent().path.dropFirst(home.count - 1)
      let familiar = ["Desktop/", "Documents/", "Downloads/"].contains { path.hasPrefix(home + $0) }
      rows.append(
        Entry(
          "file:" + path, url.lastPathComponent, "File · ~" + folder, "Reveal", url,
          active: familiar))
      if rows.count == 60 { break }
    }
    return rows
  }
}
