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
  public static func matching(_ text: String, config: Configuration = .defaults) -> [Self] {
    let words = text.lowercased().split(whereSeparator: { $0.isWhitespace })
    guard words.first == "new" else { return [] }
    let query = words.dropFirst().joined(separator: " ")
    return allCases.filter { action in
      switch action {
      case .text: guard config.files else { return false }
      case .beeper: guard config.chats.contains(.beeper) else { return false }
      case .messages: guard config.chats.contains(.messages) else { return false }
      case .codex: guard config.agents.contains(.codex) else { return false }
      case .t3: guard config.agents.contains(.t3) else { return false }
      case .rex: guard config.agents.isSuperset(of: [.rex, .claude]) else { return false }
      case .claude: guard config.agents.contains(.claude) else { return false }
      }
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
