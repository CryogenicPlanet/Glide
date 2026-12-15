import AppKit
import Contacts
import CryptoKit
import SQLite3
import Search

struct MessagesAccessDenied: LocalizedError {
  var errorDescription: String? { "Messages · Needs access · Full Disk Access" }
}

struct Chat: Sendable {
  enum Route: Sendable {
    case messages(String)
    case beeper(String)
    case beeperLink(URL)
  }
  let route: Route
  let title, handle: String
  let activity: Activity
  func row() -> Entry {
    let identity: String =
      switch route {
      case .messages(let address): "messages|" + activity.network + "|" + address
      case .beeper(let room): "beeper|" + room
      case .beeperLink(let url): "beeper|" + url.lastPathComponent
      }
    let id = "chat:" + Data(SHA256.hash(data: Data(identity.utf8))).base64EncodedString()
    switch route {
    case .messages:
      return Entry(
        id, title,
        "\(activity.network) · \(title == handle ? "" : handle+" · ")\(activity.summary)",
        "Address", URL(fileURLWithPath: "/System/Applications/Messages.app"),
        keywords: "messages " + handle, chat: activity)
    case .beeper, .beeperLink:
      return Entry(
        id, title, "\(activity.network) · Beeper · \(activity.summary)", "Focus",
        URL(fileURLWithPath: "/Applications/Beeper Desktop.app"), keywords: handle, chat: activity)
    }
  }
  static func normalize(_ raw: String) -> String {
    if raw.contains("@") { return raw.lowercased() }
    let digits = raw.filter(\.isNumber)
    return digits.count == 10 && !raw.hasPrefix("+") ? "1" + digits : digits
  }
  static func contacts() throws -> [String: String] {
    let request = CNContactFetchRequest(
      keysToFetch: [
        CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey,
        CNContactEmailAddressesKey,
      ] as [CNKeyDescriptor])
    var names: [String: Set<String>] = [:]
    try CNContactStore().enumerateContacts(with: request) { c, _ in
      let name = [c.givenName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
      guard !name.isEmpty else { return }
      for address in c.phoneNumbers.map({ $0.value.stringValue })
        + c.emailAddresses.map({ $0.value as String })
      {
        let key = normalize(address)
        if !key.isEmpty { names[key, default: []].insert(name) }
      }
    }
    return names.compactMapValues { $0.count == 1 ? $0.first : nil }
  }
  static func messages(names: [String: String]) throws -> [Chat] {
    var db: OpaquePointer?
    let path = NSHomeDirectory() + "/Library/Messages/chat.db"
    defer { sqlite3_close(db) }
    guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
      // SQLite can lose the underlying errno. Confirm with a read-only open.
      let fd = Darwin.open(path, O_RDONLY | O_CLOEXEC)
      let reason = fd < 0 ? errno : sqlite3_system_errno(db)
      if fd >= 0 { Darwin.close(fd) }
      if reason == EPERM || reason == EACCES {
        throw MessagesAccessDenied()
      }
      throw LookupFailure("Messages unavailable")
    }
    let sql = """
      SELECT c.chat_identifier, c.service_name, max(m.date),
      count(distinct case when m.is_from_me=1 and m.date>? then m.date/86400000000000 end),
      count(distinct case when m.is_from_me=0 and m.date>? then m.date/86400000000000 end)
      FROM chat c JOIN chat_message_join j ON j.chat_id=c.ROWID
      JOIN message m ON j.message_id=m.ROWID
      WHERE c.style=45 AND c.is_filtered=0 AND c.is_blackholed=0
      GROUP BY c.chat_identifier,c.service_name ORDER BY max(m.date) DESC
      """
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
      throw LookupFailure("Messages database unavailable.")
    }
    let now = Date.timeIntervalSinceReferenceDate
    for i: Int32 in [1, 2] { sqlite3_bind_int64(statement, i, Int64((now - 90 * 86400) * 1e9)) }
    var result: [Chat] = []
    while true {
      let step = sqlite3_step(statement)
      if step == SQLITE_DONE { return result }
      guard step == SQLITE_ROW else { throw LookupFailure("Messages busy. Refresh to retry.") }
      guard let raw = sqlite3_column_text(statement, 0),
        let service = sqlite3_column_text(statement, 1)
      else { continue }
      let address = String(cString: raw)
      guard valid(address) else { continue }
      let name = names[normalize(address)]
      let age = max(0, Int((now - sqlite3_column_double(statement, 2) / 1e9) / 86400))
      let activity = Activity(
        String(cString: service), days: age, sentDays: Int(sqlite3_column_int(statement, 3)),
        receivedDays: Int(sqlite3_column_int(statement, 4)),
        lastActive: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 2) / 1e9))
      result.append(
        Chat(route: .messages(address), title: name ?? address, handle: address, activity: activity)
      )
    }
  }
  static func valid(_ address: String) -> Bool {
    guard !address.isEmpty else { return false }
    if address.contains("@") {
      return address.split(separator: "@").count == 2 && address.filter { $0 == "@" }.count == 1
        && address.allSatisfy { $0.isLetter || $0.isNumber || "._+-@".contains($0) }
    }
    let digits = address.hasPrefix("+") ? address.dropFirst() : address[...]
    return !digits.isEmpty && digits.allSatisfy(\.isNumber)
  }
}

final class LocalOnly: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
struct Beeper {
  let token: String
  struct Page: Decodable {
    struct Item: Decodable {
      let id, title, network, type: String
      let lastActivity: String?
      let isPinned, isArchived: Bool?
    }
    let items: [Item]
    let hasMore: Bool
    let oldestCursor: String?
  }
  func request<T: Decodable>(_ path: String, body: Data? = nil) async throws -> T {
    guard let url = URL(string: "http://127.0.0.1:23373/v1/" + path) else {
      throw LookupFailure("Invalid Beeper request.")
    }
    var request = URLRequest(url: url, timeoutInterval: 6)
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    if let body {
      request.httpMethod = "POST"
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpShouldSetCookies = false
    config.connectionProxyDictionary = [:]
    let session = URLSession(configuration: config, delegate: LocalOnly(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw LookupFailure("Check Beeper Desktop API and token.")
    }
    return try JSONDecoder().decode(T.self, from: data)
  }
  func chats() async throws -> [Chat] {
    var result: [Chat] = []
    var path = "chats?limit=200"
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let fallback = ISO8601DateFormatter()
    var seen = Set<String>()
    for _ in 0..<50 {
      try Task.checkCancellation()
      let page: Page = try await request(path)
      for c in page.items where c.type == "single" && seen.insert(c.id).inserted {
        let date = c.lastActivity.flatMap { iso.date(from: $0) ?? fallback.date(from: $0) }
        let age = date.map { max(0, Int(-$0.timeIntervalSinceNow / 86400)) } ?? 999
        result.append(
          Chat(
            route: .beeper(c.id), title: c.title, handle: "",
            activity: Activity(
              c.network, days: age, pinned: c.isPinned == true, archived: c.isArchived == true,
              lastActive: date)))
      }
      if !page.hasMore { return result }
      guard
        let cursor = page.oldestCursor?.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
      else { throw LookupFailure("Missing Beeper cursor.") }
      path = "chats?limit=200&direction=before&cursor=" + cursor
    }
    throw LookupFailure("Beeper exceeded 10,000 chats.")
  }
  func focus(_ id: String) async throws {
    struct Response: Decodable { let success: Bool }
    let response: Response = try await request("focus", body: JSONEncoder().encode(["chatID": id]))
    if !response.success { throw LookupFailure("Beeper couldn’t focus this chat.") }
  }
}
