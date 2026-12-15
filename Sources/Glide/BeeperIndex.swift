import Foundation
import SQLite3
import Search

extension Chat {
  // Beeper's local cache stores most direct names on the peer, not the thread.
  // Project only routing, activity, and participant metadata. Never select a preview.
  static func beeperIndex() throws -> [Chat] {
    let path = NSHomeDirectory() + "/Library/Application Support/BeeperTexts/index.db"
    var db: OpaquePointer?
    var statement: OpaquePointer?
    defer {
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }
    let sql = """
      WITH activity AS (
        SELECT roomID, max(timestamp) AS lastActive,max(hsOrder) AS lastOrder,
               count(DISTINCT CASE WHEN isSentByMe=1 THEN timestamp/86400000 END) AS sent,
               count(DISTINCT CASE WHEN isSentByMe=0 THEN timestamp/86400000 END) AS received
          FROM mx_room_messages
         WHERE type NOT IN ('HIDDEN', 'REACTION') AND isDeleted=0 AND isDetached=0
           AND timestamp > (unixepoch('now')-90*86400)*1000
         GROUP BY roomID
      )
      SELECT t.threadID, json_extract(t.thread,'$.extra.protocol'),
             COALESCE(NULLIF(p.full_name,''),NULLIF(p.nickname,''),json_extract(t.thread,'$.title')),
             p.nickname,coalesce(a.lastActive,t.timestamp),json_extract(t.thread,'$.isPinned'),
             json_extract(t.thread,'$.extra.isArchivedUpToOrder') >= a.lastOrder,a.sent,a.received
        FROM threads t JOIN participants p ON p.room_id=t.threadID AND p.account_id=t.accountID
       LEFT JOIN activity a ON a.roomID=t.threadID
       WHERE json_extract(t.thread,'$.type')='single' AND t.is_label=0
         AND p.is_self=0 AND p.is_network_bot=0 AND p.has_exited=0 AND p.is_pending=0
         AND COALESCE(json_extract(t.thread,'$.isReadOnly'),0)=0
       GROUP BY t.threadID HAVING COUNT(*)=1
       ORDER BY t.timestamp DESC
      """
    guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
      sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK
    else {
      throw LookupFailure("Beeper index unavailable")
    }
    func text(_ column: Int32) -> String {
      sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
    }
    let now = Date().timeIntervalSince1970
    var chats: [Chat] = []
    while true {
      try Task.checkCancellation()
      let step = sqlite3_step(statement)
      if step == SQLITE_DONE { return chats }
      guard step == SQLITE_ROW else { throw LookupFailure("Beeper index busy") }
      let id = text(0)
      let network = text(1)
      let name = text(2)
      guard !name.isEmpty, let url = Beeper.link(network: network, room: id) else { continue }
      let timestamp = sqlite3_column_double(statement, 4)
      let days = max(0, Int((now - timestamp / 1000) / 86400))
      let activity = Activity(
        network, days: days, sentDays: Int(sqlite3_column_int(statement, 7)),
        receivedDays: Int(sqlite3_column_int(statement, 8)),
        pinned: sqlite3_column_int(statement, 5) == 1,
        archived: sqlite3_column_int(statement, 6) == 1,
        lastActive: timestamp > 0 ? Date(timeIntervalSince1970: timestamp / 1000) : nil)
      chats.append(Chat(route: .beeperLink(url), title: name, handle: text(3), activity: activity))
    }
  }
}

extension Beeper {
  static func link(network: String, room: String) -> URL? {
    guard !network.isEmpty, network.utf8.count < 64,
      network.utf8.allSatisfy({
        (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
      }),
      room.hasPrefix("!"), room.contains(":"), room.utf8.count < 512,
      let encoded = room.addingPercentEncoding(
        withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "!-_.")))
    else { return nil }
    return URL(string: "beeper://select-thread/\(network)/\(encoded)")
  }
}
