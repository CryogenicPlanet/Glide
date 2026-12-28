import Foundation

public enum AgentTool: String, Sendable, CaseIterable {
  case t3, codex, claude, rex
}

public struct Entry: Identifiable, Sendable {
  public let id, title, detail, action: String
  public let url: URL
  fileprivate let name, extras: String
  private let keywords: String
  public let aliases: [String]
  public let nickname: String?
  public let active: Bool
  public let lastActive: Date?
  public let chat: Activity?
  public let isNeon: Bool
  public let tool: AgentTool?
  public init(
    _ id: String, _ title: String, _ detail: String, _ action: String, _ url: URL,
    keywords: String = "", aliases: [String] = [], nickname: String? = nil, active: Bool = false,
    lastActive: Date? = nil, chat: Activity? = nil, isNeon: Bool = false, tool: AgentTool? = nil
  ) {
    self.keywords = keywords
    self.active = active
    self.lastActive = lastActive ?? chat?.lastActive
    self.chat = chat
    self.isNeon = isNeon
    self.tool = isNeon ? .t3 : tool
    self.id = id
    self.title = title
    self.detail = detail
    self.action = action
    self.url = url
    name = (tool != nil && action == "Jump" ? String(title.prefix(180)) : title).lowercased()
    self.aliases = aliases.map { $0.lowercased() }
    self.nickname = nickname?.lowercased()
    let metadata =
      chat.map { $0.network + (detail.contains("Beeper") ? " Beeper" : " Messages") } ?? detail
    extras = ([metadata, keywords, nickname ?? ""] + aliases).joined(separator: " ").lowercased()
  }
  public func withNickname(_ alias: String) -> Entry {
    Entry(
      id, title, alias + " · " + detail, action, url, keywords: keywords, aliases: aliases,
      nickname: alias, active: active, lastActive: lastActive, chat: chat, isNeon: isNeon,
      tool: tool)
  }
  public static func find(_ entries: [Self], _ query: String) -> [Self] {
    SearchQuery.rank([(.apps, entries)], query: query, usage: [:])
  }
  fileprivate func match(_ query: String, terms: [Substring], joined: String?) -> Match? {
    if query.isEmpty { return .browse }
    if nickname == query { return .nickname }
    if aliases.contains(query) { return .alias }
    if name == query { return .exact }
    if name.hasPrefix(query) {
      return name.dropFirst(query.count).first.map { $0.isLetter || $0.isNumber } == true
        ? .prefix : .firstWord
    }
    // A split identifier can be one title word ("arc mod" → "ArcModAgent").
    // Require a word boundary so "search models" never gets the same boost.
    if let joined, name.contains(joined),
      name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: {
        $0.hasPrefix(joined)
      })
    {
      return .compound
    }
    if name.contains(query) {
      if terms.count > 1, let range = name.range(of: query),
        let previous = name[..<range.lowerBound].last, !previous.isLetter && !previous.isNumber
      {
        return .phrase
      }
      let words = name.split { !$0.isLetter && !$0.isNumber }
      if words.contains(Substring(query)) { return .word }
      return words.contains { $0.hasPrefix(query) } ? .wordPrefix : .substring
    }
    if terms.allSatisfy({ name.contains($0) || extras.contains($0) }) {
      return terms.contains(where: { name.contains($0) }) ? .combined : .metadata
    }
    // Short strings like "tri" produce too many accidental subsequences.
    // Longer abbreviations may skip up to three letters within a title word.
    guard terms.count == 1, (4...24).contains(query.utf8.count), let first = query.first,
      name.contains(first)
    else { return nil }
    for word in name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
    where word.first == query.first {
      var rest = query[...]
      for ch in word.prefix(query.count + 3) where ch == rest.first {
        rest.removeFirst()
        if rest.isEmpty { return .fuzzy }
      }
    }
    return nil
  }
}

private enum Match: Int {
  case browse = 0
  case fuzzy = 95
  case metadata = 125
  case substring = 180
  case combined = 370
  case wordPrefix = 410
  case prefix = 480
  case compound = 540
  case phrase = 550
  case word = 560
  case firstWord = 600
  case exact = 640
  case alias = 720
  case nickname = 1600
  var label: String {
    switch self {
    case .compound: "joined title prefix"
    case .wordPrefix: "word prefix"
    case .firstWord: "first word"
    case .combined: "title + detail"
    case .metadata: "detail"
    case .browse: "browse"
    default: String(describing: self)
    }
  }
}

public enum Source: String, CaseIterable, Sendable {
  case apps = "Apps"
  case arc = "Arc"
  case chrome = "Chrome"
  case arcMod = "ArcMod"
  case brave = "Brave"
  case edge = "Edge"
  case vivaldi = "Vivaldi"
  case chromium = "Chromium"
  case windows = "Windows"
  case agents = "Agents"
  case chats = "Chats"
  case files = "Files"
  case email = "Email"
}

public struct SearchQuery: Sendable {
  public let source: Source?
  public let text: String
  public let neon: Bool
  public let tool: AgentTool?

  public let alias: Entry?
  private let config: Configuration

  public init(_ raw: String, config: Configuration = .defaults) {
    self.config = config
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    var scope: Source?
    var provider: AgentTool?
    var remainder = trimmed
    var neonOnly = false
    if let colon = trimmed.firstIndex(of: ":") {
      let key = trimmed[..<colon].lowercased().trimmingCharacters(in: .whitespaces)
      provider = config.agents.first { $0.rawValue == key }
      neonOnly = config.agents.contains(.t3) && (key == "neon" || key == "antigravity")
      scope =
        provider != nil || neonOnly
        ? .agents : config.sources.first { $0.rawValue.lowercased() == key }
      if scope != nil {
        remainder = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(
          in: .whitespacesAndNewlines)
      }
    }
    alias = scope == nil || scope == .apps ? config.alias(for: remainder) : nil
    var words = remainder.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    if alias == nil, config.agents.contains(.t3), !neonOnly, provider == nil,
      scope == nil || scope == .agents,
      let i = words.firstIndex(where: { ["neon", "antigravity"].contains($0.lowercased()) })
    {
      neonOnly = true
      scope = .agents
      words.remove(at: i)
      if i > 0 && words[i - 1].lowercased() == "in" { words.remove(at: i - 1) }
      remainder = words.joined(separator: " ")
    }
    neon = neonOnly
    tool = neonOnly ? .t3 : provider
    source = scope
    text = remainder
  }

  public var shortcuts: [Shortcut] {
    if neon && text.lowercased() == "new" { return [.t3] }
    return source == nil ? Shortcut.matching(text, config: config) : []
  }

  public var prefix: String? {
    neon ? "neon" : tool?.rawValue ?? source?.rawValue.lowercased()
  }

  public func applying(_ key: String?) -> String {
    guard let key else { return text }
    return key + ": " + text
  }

  public func find(
    in groups: [Source: [Entry]], usage: [String: Int] = [:], weights: RankingWeights = .init(),
    now: Date = Date(), actions: [Entry] = []
  )
    -> [Entry]
  {
    guard source != nil || !text.isEmpty else { return [] }
    let sources: [Source] =
      tool != nil && !neon
      ? config.sources.filter { $0 == .agents || $0 == .windows }
      : (source.map { [$0] } ?? config.sources)
    let candidates = sources.map { source in
      let entries = groups[source] ?? []
      guard let tool else { return (source, entries) }
      return (source, entries.filter { $0.tool == tool && (!neon || $0.isNeon) })
    }
    return [alias].compactMap { $0 } + actions
      + Self.rank(
        candidates, query: text, usage: usage, weights: weights, now: now, mixed: source == nil,
        scopedTool: tool)
  }

  private static func joinedIdentifier(_ terms: [Substring]) -> String? {
    guard terms.count > 1, terms.allSatisfy({ $0.allSatisfy { $0.isLetter || $0.isNumber } })
    else { return nil }
    return terms.joined()
  }

  public func explanation(
    for entry: Entry, source: Source, usage: Int, weights: RankingWeights, now: Date = Date()
  ) -> String {
    let q = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    let provider = q.isEmpty ? tool : AgentTool(rawValue: q == "t3 code" ? "t3" : q)
    let terms = q.split(whereSeparator: { $0.isWhitespace })
    guard
      let result = Self.score(
        entry, source, q, terms, Self.joinedIdentifier(terms), provider, usage, weights,
        now, explaining: true)
    else { return "" }
    return result.explanation
  }

  private struct Score {
    var base: Int
    var reason: String
    var weak: Bool
    var recent = 0, active = 0, learned = 0, offset = 0
    var cap: Int?
    var total: Int { min(cap ?? Int.max, base + recent + active + learned) + offset }
    var explanation: String {
      var parts = ["\(total) pts", "\(reason) \(base)"]
      for (label, value) in [("recent", recent), ("activity", active), ("usage", learned)]
      where value != 0 {
        parts.append("\(label) +\(value)")
      }
      if let cap, total - offset == cap { parts.append("capped at \(cap)") }
      if offset != 0 { parts.append("source " + (offset > 0 ? "+" : "") + String(offset)) }
      return parts.joined(separator: " · ")
    }
  }

  private static func score(
    _ entry: Entry, _ source: Source, _ q: String, _ terms: [Substring], _ joined: String?,
    _ provider: AgentTool?,
    _ usage: Int, _ weights: RankingWeights, _ now: Date, explaining: Bool = false
  ) -> Score? {
    let owned = provider != nil && entry.tool == provider
    guard let match = entry.match(q, terms: terms, joined: joined) ?? (owned ? .metadata : nil)
    else { return nil }
    if match == .nickname { return Score(base: 2000, reason: "Exact alias", weak: false) }
    let weak = match.rawValue <= Match.substring.rawValue && match != .browse
    var result = Score(
      base: match.rawValue, reason: explaining ? "\(source.rawValue) \(match.label)" : "",
      weak: weak)
    result.offset = weights[source]
    let learned = min(90, max(0, usage))
    result.learned = weights.scale(learned, by: weights.usage)
    switch source {
    case .chats:
      result.base += 90
      if let chat = entry.chat {
        if match == .firstWord || match == .word {
          result.base += Match.exact.rawValue - match.rawValue
        }
        if explaining { result.reason = "\(chat.network) \(match.label)" }
        result.base += chat.score - chat.recency - chat.exchange
        result.recent = weights.scale(chat.recency, by: weights.recency)
        result.active = weights.scale(chat.exchange, by: weights.activity)
        result.learned = weights.scale(min(learned, 24), by: weights.usage)
        if weak { result.cap = 350 }
      }
    case .agents:
      let seconds = entry.lastActive.map { max(0, now.timeIntervalSince($0)) } ?? .infinity
      let freshness =
        seconds < 3600
        ? 150 : seconds < 86400 ? 120 : seconds < 604800 ? 80 : seconds < 2_592_000 ? 40 : 0
      result.recent = weights.scale(freshness, by: weights.recency)
      if entry.active { result.active = weights.scale(200, by: weights.activity) }
      result.base += 110
      if owned {
        result.base = 535
        result.reason = "Provider session"
      } else if provider != nil, entry.tool != nil {
        result.cap = 410
        if explaining { result.reason = "Other tool · " + match.label }
      } else if weak {
        result.cap = 520
      }
    case .arc, .arcMod, .chrome, .edge, .brave, .vivaldi, .chromium: result.base += 70
    case .windows:
      if owned {
        result.reason = entry.active ? "Focused provider window" : "Provider window"
        result.base = 820
        if entry.active { result.active = weights.scale(280, by: weights.activity) }
      } else {
        result.base += 55
        // AX focus is per application. Use it only for a strong title match
        // in an agent window, never for a browser label or incidental substring.
        if entry.tool != nil && entry.active && match.rawValue >= Match.wordPrefix.rawValue {
          result.active = weights.scale(140, by: weights.activity)
          if explaining { result.reason = "Focused window · " + match.label }
        }
      }
    case .apps:
      result.base += 15
      if entry.active { result.active = weights.scale(30, by: weights.activity) }
    case .email:
      // Full-text hits are broad. A matching subject or sender is stronger evidence.
      if match == .metadata || match == .combined {
        let sender = entry.detail.lowercased().contains(q)
        result.base = sender ? 330 : match == .metadata ? 90 : 220
        if explaining { result.reason = sender ? "Email sender or account" : "Email index" }
      }
      let age = entry.lastActive.map { now.timeIntervalSince($0) } ?? .infinity
      result.recent = weights.scale(
        age < 86400 ? 95 : age < 604800 ? 70 : age < 2_592_000 ? 40 : 0, by: weights.recency)
    case .files:
      result.base /= 10
      result.learned /= 4
      if entry.active { result.base += 45 }
    }
    return result
  }

  fileprivate static func rank(
    _ groups: [(Source, [Entry])], query: String, usage: [String: Int],
    weights: RankingWeights = .init(), now: Date = Date(),
    mixed: Bool = false, scopedTool: AgentTool? = nil
  ) -> [Entry] {
    let q = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    let terms = q.split(whereSeparator: { $0.isWhitespace })
    let provider = q.isEmpty ? scopedTool : AgentTool(rawValue: q == "t3 code" ? "t3" : q)
    let joined = joinedIdentifier(terms)
    var matches: [(score: Int, entry: Entry, limited: Bool, email: Bool)] = []

    for (source, entries) in groups {
      for entry in entries {
        guard
          let result = score(
            entry, source, q, terms, joined, provider, usage[entry.id] ?? 0, weights, now)
        else { continue }
        let limited =
          mixed && source == .agents && (result.weak || provider != nil) && entry.nickname != q
        matches.append((result.total, entry, limited, mixed && source == .email))
      }
    }
    var mailCount = 0
    var repeated = 0
    return matches.sorted {
      if $0.score != $1.score { return $0.score > $1.score }
      return ($0.entry.lastActive ?? .distantPast) > ($1.entry.lastActive ?? .distantPast)
    }.compactMap { result in
      if result.email {
        mailCount += 1
        if mailCount > 3 { return nil }
      }
      if result.limited {
        repeated += 1
        if repeated > 3 { return nil }
      }
      return result.entry
    }
  }
}
