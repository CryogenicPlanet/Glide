import Foundation

/// Only these explicit actions can be launched. Search input is never a command line.
public enum Shortcut: String, Sendable, CaseIterable {
  case text, messages, beeper, codex, rex, claude, t3
  public var id: String { "action:" + rawValue }
  public var title: String {
    switch self {
    case .text: "New text file"
    case .messages: "New chat in iMessage"
    case .beeper: "New chat in Beeper"
    case .codex: "New Codex thread"
    case .rex: "New Claude Code session in Rex"
    case .claude: "New Claude Code desktop session"
    case .t3: "New T3 Code thread"
    }
  }
  public static func matching(_ text: String) -> [Self] {
    let words = text.lowercased().split(whereSeparator: { $0.isWhitespace })
    guard words.first == "new" else { return [] }
    let query = words.dropFirst().joined(separator: " ")
    return allCases.filter { action in
      let terms =
        switch action {
        case .text: ["text file", "file", "txt", "note"]
        case .messages: ["chat imessage", "imessage", "messages", "message"]
        case .beeper: ["chat beeper", "beeper"]
        case .codex: ["codex thread", "codex"]
        case .rex: ["claude code rex", "rex claude code"]
        case .claude: ["claude code desktop"]
        case .t3: ["t3 code", "t3 thread"]
        }
      return query.isEmpty || terms.contains { $0.hasPrefix(query) }
    }
  }
}
