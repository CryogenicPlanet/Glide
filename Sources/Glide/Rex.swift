import AppKit
import Search

enum Rex {
  static let url = URL(fileURLWithPath: "/Applications/Rex.app")
  struct Sessions: Decodable {
    struct Item: Decodable { let session_id, label: String }
    let sessions: [Item]?
  }
  struct Clients: Decodable {
    struct Item: Decodable {
      struct Principal: Decodable { let pid: Int32? }
      let client_id: String
      let principal: Principal?
    }
    let clients: [Item]?
  }
  static func command(_ args: [String]) throws -> Data {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = url.appendingPathComponent(
      "Contents/Helpers/Rex Server.rex/Contents/MacOS/rex")
    process.arguments = ["--autostart=false", "--timeout", "3s"] + args
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw LookupFailure("Check Rex is running and permits this action.")
    }
    return data
  }
  static func rows() throws -> [Entry] {
    let list = try JSONDecoder().decode(Sessions.self, from: command(["session", "ls", "--json"]))
    return (list.sessions ?? []).map {
      Entry(
        "rex:" + $0.session_id, $0.label, "Rex session · " + $0.session_id.suffix(6), "Switch", url,
        tool: .rex)
    }
  }
  @concurrent static func focus(_ id: String) async throws {
    let apps = NSRunningApplication.runningApplications(
      withBundleIdentifier: "com.superlogical.rex")
    let list = try JSONDecoder().decode(Clients.self, from: command(["client", "ls", "--json"]))
    let matches = (list.clients ?? []).filter { client in
      apps.contains { $0.processIdentifier == client.principal?.pid }
    }
    guard matches.count == 1, let client = matches.first,
      let app = apps.first(where: { $0.processIdentifier == client.principal?.pid })
    else { throw LookupFailure("Need one connected local Rex client.") }
    try Task.checkCancellation()
    _ = try command(["-C", client.client_id, "do", "session.select", "session_id=" + id])
    _ = app.activate()
  }
}

extension Rex {
  @concurrent static func newClaude() async throws {
    guard
      !NSRunningApplication.runningApplications(withBundleIdentifier: "com.superlogical.rex")
        .isEmpty
    else { throw LookupFailure("Open Rex first.") }
    try Task.checkCancellation()
    let data = try command(["new", "--cwd", NSHomeDirectory(), "--", "claude"])
    let id = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    guard Threads.safe(id) else { throw LookupFailure("Check Rex for the new session.") }
    do { try await focus(id) } catch { throw LookupFailure("Session created. Select it in Rex.") }
  }
}
