import CryptoKit
import Foundation
import SQLite3

public struct MailThread: Sendable {
  public let account, subject, sender: String
  public let date: Date
  public let link: URL
  public let id: String

  init?(account: String, thread: String, subject: String, sender: String, milliseconds: Int64) {
    // Superhuman decodes the path before parsing it. Never accept another path component.
    let address = account.split(separator: "@", omittingEmptySubsequences: false)
    guard address.count == 2, address.allSatisfy({ !$0.isEmpty }), account.utf8.count <= 320,
      account.allSatisfy({ $0.isLetter || $0.isNumber || "@._+-".contains($0) }),
      !thread.isEmpty, thread.utf8.count <= 1024,
      thread.utf8.allSatisfy({
        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
          || [45, 95, 61].contains($0)
      })
    else { return nil }
    var parts = URLComponents()
    parts.scheme = "superhuman"
    parts.host = ""
    parts.path = "/\(account)/inbox/\(thread)"
    guard let url = parts.url else { return nil }
    link = url
    id = "email:" + Data(SHA256.hash(data: Data(url.absoluteString.utf8))).base64EncodedString()
    self.account = account
    self.subject = subject.isEmpty ? "(No subject)" : subject
    self.sender = sender
    date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
  }
}

public struct MailResults: Sendable {
  public fileprivate(set) var threads: [MailThread] = []
  public fileprivate(set) var accounts = 0
  public fileprivate(set) var skipped = 0
}

/// Serialize reads of Chromium's live cache. Drop a store's entire result if it changed mid-query.
public actor MailIndex {
  private let root: URL
  public init(
    root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/Superhuman/File System")
  ) {
    self.root = root
  }

  public static func supports(_ text: String) -> Bool {
    guard text.utf8.count <= 512 else { return false }
    let tokens = text.split { !$0.isLetter && !$0.isNumber }
    return text.isEmpty || (1...32).contains(tokens.count)
  }

  public func search(_ text: String) throws -> MailResults {
    guard Self.supports(text) else { return MailResults() }
    let terms = text.split { !$0.isLetter && !$0.isNumber }
    // Bound parameters plus quoted tokens keep FTS operators and punctuation literal.
    let expression = terms.map { "\"\($0)*\"" }.joined(separator: " ")
    var result = MailResults()
    var accounts = Set<String>()
    var ids = Set<String>()
    for file in Cache.files(in: root) {
      try Task.checkCancellation()
      do {
        guard let batch = try Cache.read(file, { try Self.load($0, expression) }) else { continue }
        guard let account = batch.account else { continue }
        guard accounts.insert(account).inserted else { continue }
        result.threads += batch.rows.filter { ids.insert($0.id).inserted }
      } catch {
        try Task.checkCancellation()
        result.skipped += 1
      }
    }
    result.accounts = accounts.count
    return result
  }

  private enum Issue: Error { case schema, ambiguous, invalidRoute }

  private static func load(_ db: OpaquePointer, _ expression: String) throws -> (
    account: String?, rows: [MailThread]
  ) {
    var accounts = Set<String>()
    try query(
      db,
      """
      SELECT json_extract(a.value, '$.sendAs.sendAsEmail')
      FROM general g, json_each(g.json, '$.aliases.list') a
      WHERE g.key = 'settings' AND json_extract(a.value,'$.sendAs.isPrimary') = 1
      """
    ) { statement in
      accounts.insert(string(statement, 0).lowercased())
    }
    guard accounts.count == 1, let account = accounts.first, !account.isEmpty else {
      var empty = true
      try query(db, "SELECT 1 FROM threads LIMIT 1") { _ in empty = false }
      if empty { return (nil, []) }
      throw Issue.ambiguous
    }
    let selection =
      expression.isEmpty
      ? "FROM threads t WHERE t.in_spam_trash = 0"
      : """
      FROM thread_search JOIN threads t ON t.thread_id = thread_search.thread_id
      WHERE thread_search MATCH ? AND t.in_spam_trash = 0
      """
    // Limit before extracting JSON. Never return snippets, message text or recipient lists.
    let sql = """
      SELECT thread_id, sort, substr(json_extract(json,'$.messages[0].subject'),1,240),
        substr(coalesce(nullif(json_extract(json,'$.messages[0].from.name'),''),
          json_extract(json,'$.messages[0].from.email')),1,100)
      FROM (SELECT t.thread_id, t.sort, t.json \(selection) ORDER BY t.sort DESC LIMIT 50)
      """
    var rows: [MailThread] = []
    try query(db, sql, expression.isEmpty ? nil : expression) { statement in
      guard
        let mail = MailThread(
          account: account, thread: string(statement, 0), subject: string(statement, 2),
          sender: string(statement, 3), milliseconds: sqlite3_column_int64(statement, 1))
      else { throw Issue.invalidRoute }
      rows.append(mail)
    }
    return (account, rows)
  }

  private static func string(_ statement: OpaquePointer, _ index: Int32) -> String {
    guard let ptr = sqlite3_column_text(statement, index) else { return "" }
    return String(cString: ptr).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
  }

  private static func query(
    _ db: OpaquePointer, _ sql: String, _ value: String? = nil, row: (OpaquePointer) throws -> Void
  ) throws {
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement,
      sqlite3_stmt_readonly(statement) == 1
    else { throw Issue.schema }
    if let value {
      guard
        sqlite3_bind_text(
          statement, 1, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
      else { throw Issue.schema }
    }
    while true {
      try Task.checkCancellation()
      switch sqlite3_step(statement) {
      case SQLITE_ROW: try row(statement)
      case SQLITE_DONE: return
      default: throw Issue.schema
      }
    }
  }
}
