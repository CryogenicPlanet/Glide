import Foundation
import SQLite3
import Search

enum Threads {
  static func safe(_ id: String) -> Bool {
    !id.isEmpty && id.utf8.count <= 150
      && id.utf8.allSatisfy {
        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
          || $0 == 95
      }
  }
  static func database(
    _ file: String, _ sql: String, _ provider: String, _ app: String, _ prefix: String
  ) throws -> [Entry] {
    var db: OpaquePointer?
    var statement: OpaquePointer?
    defer {
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }
    guard sqlite3_open_v2(NSHomeDirectory() + file, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
      sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK
    else { throw LookupFailure("Thread index unavailable") }
    var rows: [Entry] = []
    while true {
      let step = sqlite3_step(statement)
      if step == SQLITE_DONE { return rows }
      guard step == SQLITE_ROW else { throw LookupFailure("Thread index busy") }
      guard let key = sqlite3_column_text(statement, 0),
        let name = sqlite3_column_text(statement, 1)
      else { continue }
      let id = String(cString: key)
      let title = String(cString: name)
      guard !title.isEmpty else { continue }
      let encoded: String
      if prefix.hasPrefix("t3code:") {
        guard !id.isEmpty, id != ".", id != "..", id.utf8.count <= 512,
          let segment = id.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.")))
        else { continue }
        encoded = segment
      } else {
        guard safe(id) else { continue }
        encoded = id
      }
      let running = sqlite3_column_count(statement) > 3 && sqlite3_column_int(statement, 3) == 1
      let timestamp = sqlite3_column_double(statement, 4)
      let date = timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
      let neon = sqlite3_column_int(statement, 5) == 1
      let state = (neon ? " · Neon" : "") + (running ? " · running" : "")
      let project =
        sqlite3_column_text(statement, 2).map { String(cString: $0) as NSString }?.lastPathComponent
        ?? ""
      rows.append(
        Entry(
          prefix + encoded, title, "\(provider)\(state) · \(project) · \(id.suffix(6))", "Jump",
          URL(fileURLWithPath: app), active: running, lastActive: date, isNeon: neon,
          tool: prefix.hasPrefix("t3code:") ? .t3 : .codex))
    }
  }
  static func t3() throws -> [Entry] {
    let env = try String(
      contentsOfFile: NSHomeDirectory() + "/.t3/userdata/environment-id", encoding: .utf8
    ).trimmingCharacters(in: .whitespacesAndNewlines)
    guard safe(env) else { throw LookupFailure("Invalid T3 environment") }
    return try database(
      "/.t3/userdata/statev2.sqlite",
      """
      SELECT t.thread_id,t.title,p.title,
        (SELECT r.status='running' FROM orchestration_v2_projection_runs r
         WHERE r.thread_id=t.thread_id ORDER BY r.ordinal DESC LIMIT 1),
        unixepoch(t.updated_at),coalesce(pt.provider,t.default_provider)='antigravity'
      FROM orchestration_v2_projection_threads t
      LEFT JOIN orchestration_v2_projection_provider_threads pt ON pt.provider_thread_id=t.active_provider_thread_id
      JOIN projection_projects p ON p.project_id=t.project_id
      WHERE t.deleted_at IS NULL AND t.archived_at IS NULL AND p.deleted_at IS NULL
        AND t.thread_id NOT LIKE 'thread:subagent:%' AND t.thread_id NOT LIKE 'thread:delegated-task:%'
      ORDER BY t.updated_at DESC
      """, "T3 Code", "/Applications/T3 Code (Nightly).app", "t3code://threads/" + env + "/")
  }
  static func codex() throws -> [Entry] {
    try database(
      "/.codex/state_5.sqlite",
      "SELECT id,title,cwd,0,coalesce(nullif(recency_at,0),updated_at),0 FROM threads WHERE archived=0 AND agent_nickname IS NULL AND source NOT LIKE '%subagent%' AND length(title)>0 ORDER BY updated_at DESC",
      "Codex · ChatGPT", "/Applications/ChatGPT.app", "codex://threads/")
  }
  static func claude() throws -> [Entry] {
    struct Session: Decodable {
      let sessionId: String
      let title, cwd: String?
      let isArchived: Bool?
    }
    let root = URL(
      fileURLWithPath: NSHomeDirectory()
        + "/Library/Application Support/Claude/claude-code-sessions")
    let fm = FileManager.default
    let keys: [URLResourceKey] = [.isSymbolicLinkKey, .contentModificationDateKey]
    func children(_ url: URL) throws -> [URL] {
      try fm.contentsOfDirectory(
        at: url, includingPropertiesForKeys: keys, options: .skipsHiddenFiles
      ).filter { (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false }
    }
    let files = try children(root).flatMap { (try? children($0)) ?? [] }.flatMap {
      (try? children($0)) ?? []
    }
    var seen = Set<String>()
    return files.filter { $0.pathExtension == "json" }.sorted {
      func date(_ f: URL) -> Date {
        (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
          ?? .distantPast
      }
      return date($0) > date($1)
    }.compactMap { file in
      guard let session = try? JSONDecoder().decode(Session.self, from: Data(contentsOf: file)),
        session.isArchived != true, safe(session.sessionId), let title = session.title,
        !title.isEmpty, seen.insert(session.sessionId).inserted
      else { return nil }
      let project = ((session.cwd ?? "") as NSString).lastPathComponent
      return Entry(
        "claude://code/continue?session=" + session.sessionId, title,
        "Claude Code · " + project + " · " + session.sessionId.suffix(6), "Jump",
        URL(fileURLWithPath: "/Applications/Claude.app"),
        lastActive: try? file.resourceValues(forKeys: [.contentModificationDateKey])
          .contentModificationDate, tool: .claude)
    }
  }
  static func readers(_ agents: Set<AgentTool>) -> [(String, () throws -> [Entry])] {
    let all: [(AgentTool, String, () throws -> [Entry])] = [
      (.rex, "Rex", Rex.rows), (.t3, "T3", t3), (.claude, "Claude", claude),
      (.codex, "Codex", codex),
    ]
    return all.compactMap { agents.contains($0.0) ? ($0.1, $0.2) : nil }
  }
  static func load(_ agents: Set<AgentTool>) throws -> ([Entry], String) {
    var rows: [Entry] = []
    var failures: [String] = []
    for (name, read) in readers(agents) {
      try Task.checkCancellation()
      do { rows += try read() } catch { failures.append(name) }
    }
    return (rows, failures.isEmpty ? "" : failures.joined(separator: ", ") + " offline")
  }
}
