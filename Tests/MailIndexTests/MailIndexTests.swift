import Foundation
import SQLite3
import Testing

@testable import MailIndex

private enum FixtureError: Error { case sqlite }
private func cache(
  _ root: URL, number: Int, address: String, duplicate: Bool = false, wal: Bool = false,
  trashed: Bool = false
) throws {
  let folder = root.appendingPathComponent("000/t/00")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  var db: OpaquePointer?
  defer { sqlite3_close(db) }
  let alias = #"{"sendAs":{"isPrimary":true,"sendAsEmail":"other@example.org"}} "#
  let sql = """
    CREATE TABLE general(key TEXT PRIMARY KEY, json TEXT);
    INSERT INTO general VALUES ('settings','{"aliases":{"list":[{"sendAs":{"isPrimary":false,"sendAsEmail":"no@example.org"}},{"sendAs":{"isPrimary":true,"sendAsEmail":"\(address)"}}\(duplicate ? ","+alias : "")]}}');
    CREATE TABLE threads(thread_id TEXT PRIMARY KEY, sort INTEGER, in_spam_trash INTEGER,json TEXT);
    CREATE VIRTUAL TABLE thread_search USING fts3(thread_id,subject,content,"from",tokenize=porter);
    INSERT INTO threads VALUES
    ('same',1770000000000,\(trashed ? 1 : 0),'{"messages":[{"subject":"Quarterly plan","from":{"name":"Sam"}}]}'),
    ('hidden',1771000000000,1,'{}'),
    ('other',1773000000000,0,'{"messages":[{"subject":"Budget","from":{"email":"alex@example.org"}}]}');
    INSERT INTO thread_search VALUES ('same','Quarterly plan','planning meeting','Sam'),('hidden','meeting','','Sam'),('other','Budget','other','Alex'),('orphan','meeting','','Sam');
    """
  guard sqlite3_open(":memory:", &db) == SQLITE_OK,
    sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
  else { throw FixtureError.sqlite }
  var size: Int64 = 0
  guard let ptr = sqlite3_serialize(db, "main", &size, 0) else { throw FixtureError.sqlite }
  defer { sqlite3_free(ptr) }
  var bytes = Data(count: 4096)
  bytes.append(ptr, count: Int(size))
  if wal { bytes[4096 + 18] = 2 }
  try bytes.write(to: folder.appendingPathComponent(String(format: "%08d", number)))
}

@Test func multipleAccountsAndExplicitRoutes() async throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  try cache(root, number: 1, address: "personal@example.com")
  try cache(root, number: 2, address: "work+mail@example.com")
  try cache(root, number: 3, address: "personal@example.com")
  let index = MailIndex(root: root)
  let results = try await index.search("meet")
  #expect(results.accounts == 2)
  #expect(results.skipped == 0)
  #expect(results.threads.count == 2)
  #expect(Set(results.threads.map(\.id)).count == 2)
  #expect(results.threads.allSatisfy { $0.subject == "Quarterly plan" && $0.sender == "Sam" })
  #expect(
    Set(results.threads.map { $0.link.absoluteString }) == [
      "superhuman:///personal@example.com/inbox/same",
      "superhuman:///work+mail@example.com/inbox/same",
    ])
  #expect(try await index.search("sam plan").threads.count == 2)
  #expect(try await index.search("meeting OR budget").threads.isEmpty)
  #expect(try await index.search("*:()").threads.isEmpty)
  let recent = try await index.search("")
  #expect(recent.threads.count == 4)
  #expect(recent.threads.first?.sender == "alex@example.org")
  #expect(recent.threads.first?.date == Date(timeIntervalSince1970: 1_773_000_000))
}

@Test func unsupportedAndAmbiguousCachesFailIndependently() async throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  try cache(root, number: 1, address: "one@example.org")
  try cache(root, number: 2, address: "ambiguous@example.org", duplicate: true)
  try cache(root, number: 3, address: "wal@example.org", wal: true)
  try cache(root, number: 4, address: "bad/path@example.org")
  let results = try await MailIndex(root: root).search("meeting")
  #expect(results.skipped == 3)
  #expect(results.threads.map(\.account) == ["one@example.org"])
  #expect(
    MailThread(
      account: "a@example.org", thread: "../other", subject: "X", sender: "", milliseconds: 0)
      == nil)
}

@Test func newerStoreSupersedesDeletedThreads() async throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  try cache(root, number: 1, address: "one@example.org", trashed: true)
  try cache(root, number: 2, address: "one@example.org")
  try FileManager.default.setAttributes(
    [.modificationDate: Date(timeIntervalSince1970: 100)],
    ofItemAtPath: root.appendingPathComponent("000/t/00/00000002").path)
  let result = try await MailIndex(root: root).search("meeting")
  #expect(result.accounts == 1)
  #expect(result.threads.isEmpty)
}
