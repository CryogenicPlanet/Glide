import AppKit
import Search

extension Source {
  var browser: String? {
    switch self {
    case .arc: "company.thebrowser.Browser"
    case .chrome: "com.google.Chrome"
    default: nil
    }
  }
}
struct LookupFailure: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

actor Destinations {
  private var windows: [String: AXUIElement] = [:]
  private var tabs: [String: Tab] = [:]
  private func title(_ element: AXUIElement) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &value) == .success
    else { return nil }
    return value as? String
  }
  func collect(_ source: Source) async throws -> ([Entry], Int) {
    windows.removeAll()
    tabs.removeAll()
    if let browser = source.browser {
      guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: browser).first,
        let url = app.bundleURL
      else { throw LookupFailure("Open the browser first, then refresh.") }
      let list = try await run(browser, nil)
      return (
        list.map { tab in
          let key = "\(browser):\(app.processIdentifier):\(tab.win):\(tab.id)"
          tabs[key] = tab
          let host = URL(string: tab.url)?.host ?? "Local"
          return Entry(
            key, tab.title.isEmpty ? host : tab.title,
            "\(source.rawValue) tab  ·  Window \(tab.number)  ·  Tab \(tab.position)  ·  \(host)",
            "Switch", url, keywords: tab.url)
        }, 0
      )
    }
    guard AXIsProcessTrusted() else {
      throw LookupFailure(
        "Allow Glide in System Settings → Privacy & Security → Accessibility, then refresh.")
    }
    var rows: [Entry] = []
    var missed = 0
    for app in NSWorkspace.shared.runningApplications
    where app.activationPolicy == .regular
      && app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    {
      try Task.checkCancellation()
      guard let url = app.bundleURL, let name = app.localizedName else { continue }
      let owner: AgentTool? =
        switch app.bundleIdentifier {
        case "com.superlogical.rex": .rex
        case "com.openai.codex": .codex
        case "com.anthropic.claudefordesktop": .claude
        case "com.t3tools.t3code": .t3
        default: nil
        }
      let root = AXUIElementCreateApplication(app.processIdentifier)
      AXUIElementSetMessagingTimeout(root, 0.15)
      var value: CFTypeRef?
      guard
        AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &value) == .success,
        let list = value as? [AXUIElement]
      else {
        missed += 1
        continue
      }
      var focused: CFTypeRef?
      if owner != nil {
        _ = AXUIElementCopyAttributeValue(root, kAXFocusedWindowAttribute as CFString, &focused)
      }
      for (i, window) in list.enumerated() {
        AXUIElementSetMessagingTimeout(window, 0.2)
        guard let title = title(window), !title.isEmpty else { continue }
        let key = UUID().uuidString
        windows[key] = window
        rows.append(
          Entry(
            key, title, "Window \(i+1)  ·  " + name, "Raise", url,
            keywords: owner?.rawValue ?? "", active: focused.map { CFEqual(window, $0) } ?? false,
            tool: owner))
      }
    }
    return (rows.sorted { $0.detail < $1.detail }, missed)
  }
  func focus(_ entry: Entry, source: Source) async throws {
    try Task.checkCancellation()
    if let browser = source.browser, let tab = tabs[entry.id] {
      _ = try await run(browser, tab)
      return
    }
    var pid: pid_t = 0
    guard let window = windows[entry.id], title(window) == entry.title,
      AXUIElementGetPid(window, &pid) == .success,
      let app = NSRunningApplication(processIdentifier: pid)
    else { throw LookupFailure("Window changed. Refresh and select again.") }
    AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success, app.activate()
    else { throw LookupFailure("Couldn’t raise that window. Refresh and retry.") }
  }
  private struct Tab: Codable {
    let win, id, title, url: String
    let number, position: Int
  }
  private func run(_ browser: String, _ tab: Tab?) async throws -> [Tab] {
    guard let script = Bundle.main.url(forResource: "Tabs", withExtension: "js") else {
      throw LookupFailure("Browser script missing. Rebuild Glide.")
    }
    let child = Process()
    let output = Pipe()
    let input = Pipe()
    child.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    child.arguments = ["-l", "JavaScript", script.path, browser]
    child.standardOutput = output
    child.standardInput = input
    child.standardError = FileHandle.nullDevice
    let request = try JSONEncoder().encode(tab)
    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      do { try child.run() } catch { throw LookupFailure("Browser script couldn’t start.") }
      defer { if child.isRunning { child.terminate() } }
      let expires = ContinuousClock.now + .seconds(12)
      let deadline = DispatchWorkItem { if child.isRunning { child.terminate() } }
      DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: deadline)
      defer { deadline.cancel() }
      try Task.checkCancellation()
      do {
        try input.fileHandleForWriting.write(contentsOf: request)
        try input.fileHandleForWriting.close()
      } catch {
        throw LookupFailure("Browser script input failed. Refresh and retry.")
      }
      let data = output.fileHandleForReading.readDataToEndOfFile()
      child.waitUntilExit()
      try Task.checkCancellation()
      // Never surface stderr or interpolate untrusted browser data into diagnostics.
      let code =
        data.count <= 32
        ? String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines) : ""
      if ContinuousClock.now >= expires || code == "timeout" {
        throw LookupFailure("Browser timed out. Refresh and retry.")
      }
      guard child.terminationStatus == 0 else {
        throw LookupFailure("Browser script failed to run.")
      }
      switch code {
      case "denied":
        throw LookupFailure("Allow Glide in Privacy & Security → Automation, then refresh.")
      case "closed": throw LookupFailure("Open the browser first, then refresh.")
      case "background": throw LookupFailure("Bring that Arc window forward and refresh.")
      case "changed": throw LookupFailure("Tab or window changed. Refresh and select again.")
      case "script": throw LookupFailure("Browser script failed. Refresh and retry.")
      case "ok" where tab != nil: return []
      default:
        guard tab == nil, let list = try? JSONDecoder().decode([Tab].self, from: data) else {
          throw LookupFailure("Couldn’t decode browser data. Refresh and retry.")
        }
        return list
      }
    } onCancel: {
      if child.isRunning { child.terminate() }
    }
  }
}
