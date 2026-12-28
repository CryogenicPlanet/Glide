import AppKit
import Search

extension Shortcut {
  var application: URL {
    let path =
      switch self {
      case .text: "/System/Applications/TextEdit.app"
      case .messages: "/System/Applications/Messages.app"
      case .beeper: "/Applications/Beeper Desktop.app"
      case .codex: "/Applications/ChatGPT.app"
      case .rex: "/Applications/Rex.app"
      case .claude: "/Applications/Claude.app"
      case .t3: "/Applications/T3 Code (Nightly).app"
      }
    return URL(fileURLWithPath: path)
  }

  var row: Entry {
    let detail =
      switch self {
      case .text: "TextEdit · blank .txt in Glide/Drafts"
      case .codex: "ChatGPT · blank thread"
      case .claude: "Claude desktop · blank session"
      case .rex: "Run claude in a new Rex terminal"
      case .t3: "Open T3 · then ⌘⇧O outside the terminal"
      case .messages, .beeper: "Open app · then ⌘N to compose"
      }
    return Entry(
      id, title, detail, self == .t3 || self == .messages || self == .beeper ? "Open" : "Create",
      application)
  }

  @MainActor func perform(useAccessibility: Bool) async throws {
    guard FileManager.default.fileExists(atPath: application.path) else {
      throw LookupFailure("App unavailable.")
    }
    switch self {
    case .text:
      let drafts = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("Glide/Drafts", isDirectory: true)
      try FileManager.default.createDirectory(at: drafts, withIntermediateDirectories: true)
      let file = drafts.appendingPathComponent("Untitled-\(UUID().uuidString.prefix(8)).txt")
      try Data().write(to: file, options: .withoutOverwriting)
      _ = try await NSWorkspace.shared.open(
        [file], withApplicationAt: application, configuration: .init())
    case .rex:
      try await Rex.newClaude()
    case .codex, .claude:
      let link = self == .codex ? "codex://new" : "claude://code/new?source=desktop_action"
      guard let url = URL(string: link) else { throw LookupFailure("Invalid session link.") }
      _ = try await NSWorkspace.shared.open(
        [url], withApplicationAt: application, configuration: .init())
    case .messages, .beeper, .t3:
      let app = try await NSWorkspace.shared.openApplication(
        at: application, configuration: .init())
      // Never inject global keystrokes. Press only a named menu item in this process.
      guard useAccessibility, AXIsProcessTrusted() else { return }
      for _ in 0..<8 {
        try await Task.sleep(for: .milliseconds(100))
        guard app.isActive else { return }
        if pressNew(in: app.processIdentifier) { return }
      }
    }
  }

  private func pressNew(in pid: pid_t) -> Bool {
    let titles: [String] =
      switch self {
      case .messages: ["New Message"]
      case .beeper: ["Start New Chat", "New Chat"]
      case .t3: ["New Thread", "New Chat"]
      default: []
      }
    func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
      var value: CFTypeRef?
      guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else {
        return nil
      }
      return value
    }
    func children(_ element: AXUIElement) -> [AXUIElement] {
      attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root, 0.15)
    guard let raw = attribute(root, kAXMenuBarAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID()
    else { return false }
    for menu in children(raw as! AXUIElement) {
      for list in children(menu) {
        for item in children(list) {
          if let label = attribute(item, kAXTitleAttribute) as? String, titles.contains(label) {
            return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
          }
        }
      }
    }
    return false
  }
}
