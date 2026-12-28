import AppKit
import Carbon
import Contacts
import MailIndex
import Search

extension Source {
  /// Only Grant and --request-access can prompt for Automation.
  func automationStatus(request: Bool = false) -> OSStatus {
    guard let browser else { return OSStatus(paramErr) }
    let target = NSAppleEventDescriptor(bundleIdentifier: browser)
    return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, request)
  }
}

@MainActor enum Audit {
  // Launched via LaunchServices in the signed app. Aggregate diagnostics only.
  static func run() async {
    var report: [String: String] = [:]
    let model = Model()
    model.reloadConfig()
    let config = model.config
    if let problem = model.configuration.problem { report["Configuration"] = problem }
    var groups: [Source: [Entry]] = [:]
    func measure(_ source: Source) async {
      do {
        let (rows, note) = try await model.collect(source)
        groups[source] = rows
        report[source.rawValue] = "\(rows.count) available " + note
      } catch {
        report[source.rawValue] = (error as? LookupFailure)?.message ?? "unverified"
      }
    }
    await measure(.apps)
    for source in config.browsers {
      guard let id = source.browser,
        !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
      else {
        report[source.rawValue] = "not running · permission unverified"
        continue
      }
      let status = await Task.detached { source.automationStatus() }.value
      if status == noErr {
        await measure(source)
      } else {
        report[source.rawValue] = "Automation preflight \(status)"
      }
    }
    if config.windows {
      if AXIsProcessTrusted() {
        await measure(.windows)
      } else {
        report["Windows"] = "Accessibility not authorized"
      }
    }
    for (name, read) in Threads.readers(config.agents) {
      do {
        let rows = try read()
        groups[.agents, default: []] += model.decorate(rows)
        report[name] = "\(rows.count) sessions · \(rows.filter(\.active).count) confirmed running"
      } catch { report[name] = "unavailable" }
    }
    if config.chats.contains(.messages) {
      report["Contacts"] = String(
        describing: CNContactStore.authorizationStatus(for: .contacts).rawValue)
      let fd = Darwin.open(NSHomeDirectory() + "/Library/Messages/chat.db", O_RDONLY | O_CLOEXEC)
      if fd < 0 { report["Messages file access"] = "errno \(errno)" } else { Darwin.close(fd) }
      do {
        let names =
          CNContactStore.authorizationStatus(for: .contacts) == .authorized
          ? (try? Chat.contacts()) ?? [:] : [:]
        let messages = try Chat.messages(names: names)
        groups[.chats] = model.decorate(messages.map { $0.row() })
        report["Messages"] = "\(messages.count) direct chats"
      } catch {
        report["Messages"] = error.localizedDescription
      }
    }
    if config.chats.contains(.beeper) {
      do {
        let chats = try Chat.beeperIndex()
        groups[.chats, default: []] += model.decorate(chats.map { $0.row() })
        report["Beeper"] = "\(chats.count) local direct chats"
        if let term = ProcessInfo.processInfo.environment["GLIDE_AUDIT_NAME"] {
          let matches = Entry.find(chats.map { $0.row() }, term)
          report["Beeper matches"] = String(matches.count)
        }
      } catch { report["Beeper"] = "local index unavailable" }
    }
    if config.files {
      do {
        report["Files"] = "\(try await FileLookup().find("HANDOFF.md").count) filename matches"
      } catch { report["Files"] = "Spotlight unavailable" }
    }
    if config.email, let term = ProcessInfo.processInfo.environment["GLIDE_AUDIT_EMAIL"],
      !term.isEmpty
    {
      do {
        let result = try await MailIndex().search(term)
        let rows = result.threads.map { Model.emailEntry($0, query: term) }
        let scoped = SearchQuery("email: " + term, config: config).find(in: [.email: rows])
        var mixed = groups
        mixed[.email] = rows
        let ids = Set(rows.map(\.id))
        let root = SearchQuery(term, config: config).find(in: mixed, weights: model.weights).filter
        {
          ids.contains($0.id)
        }
        report["Email"] =
          "\(result.accounts) accounts · \(result.skipped) skipped · \(scoped.count) scoped · \(root.count) mixed"
        report["Email routes"] = String(
          result.threads.allSatisfy {
            $0.link.pathComponents.count == 4 && $0.link.pathComponents[1] == $0.account
          }
            && NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.superhuman.electron")
              != nil
        )
      } catch { report["Email"] = "unavailable" }
    }
    let usage = Usage()
    var boosts: [String: Int] = [:]
    for row in groups.values.joined() {
      let score = usage.boost(row)
      if score > 0 { boosts[row.id] = score }
    }
    for tool in config.agents {
      let results = SearchQuery(tool.rawValue + ":", config: config).find(in: groups)
      report[tool.rawValue + " filtered"] =
        String(results.count) + (results.allSatisfy { $0.tool == tool } ? " only" : " mixed")
    }
    for (label, term) in [
      ("agent", config.agents.contains(.t3) ? "T3" : ""),
      ("neon", config.agents.contains(.t3) ? "Neon" : ""),
      (
        "window",
        config.windows ? ProcessInfo.processInfo.environment["GLIDE_AUDIT_WINDOW"] ?? "" : ""
      ),
      (
        "contact",
        config.chats.isEmpty ? "" : ProcessInfo.processInfo.environment["GLIDE_AUDIT_NAME"] ?? ""
      ),
    ] where !term.isEmpty {
      groups[.files] = nil
      let search = SearchQuery(term, config: config)
      let before = search.find(in: groups, usage: boosts, weights: model.weights)
      if config.files { groups[.files] = try? await FileLookup().find(term) }
      let after = search.find(in: groups, usage: boosts, weights: model.weights)
      if label == "agent" {
        let ids = Set(groups[.windows, default: []].filter { $0.tool == .t3 }.map(\.id))
        report["T3 window rank"] =
          after.firstIndex { ids.contains($0.id) }.map { String($0 + 1) } ?? "not found"
      }
      if label == "neon" {
        report["Neon routes"] =
          "\(after.count) matches, T3 only: \(after.allSatisfy { $0.isNeon && $0.id.hasPrefix("t3code://") })"
      }
      if label == "agent" || label == "neon" {
        let timed = after.compactMap(\.lastActive)
        report[label + " newest first"] = String(timed.first == timed.max())
        report[label + " first running"] = String(after.first?.active == true)
      }
      if label == "contact" {
        report["first chat iMessage"] = String(after.first?.chat?.network == "iMessage")
        report["first chat today"] = String(after.first?.chat?.days == 0)
        report["first chat WhatsApp"] = String(after.first?.chat?.network == "WhatsApp")
      }
      let owners = Dictionary(
        groups.flatMap { source, rows in rows.map { ($0.id, source) } },
        uniquingKeysWith: { first, _ in first })
      report[label + " order"] = after.prefix(6).map { owners[$0.id]?.rawValue ?? "unknown" }
        .joined(separator: ",")
      report[label + " stable after files"] = String(
        before.map(\.id) == after.prefix(before.count).map(\.id))
    }
    let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.glide.dev")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? JSONEncoder().encode(report).write(
      to: dir.appendingPathComponent("availability.json"), options: .atomic)
    NSApp.terminate(nil)
  }
}

@MainActor enum Access {
  static func settings(_ pane: String) {
    guard
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane)
    else { return }
    NSWorkspace.shared.open(url)
  }
  static func accessibility() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    if !AXIsProcessTrustedWithOptions(options) { settings("Accessibility") }
  }
  static func request(_ config: Configuration) async {
    let messages = config.chats.contains(.messages)
    if messages && CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
      _ = try? await CNContactStore().requestAccess(for: .contacts)
    }
    for source in config.browsers {
      guard let id = source.browser,
        !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
      else { continue }
      _ = await Task.detached { source.automationStatus(request: true) }.value
    }
    if config.windows && !AXIsProcessTrusted() {
      accessibility()
    } else if messages {
      settings("AllFiles")
    }
  }
}
