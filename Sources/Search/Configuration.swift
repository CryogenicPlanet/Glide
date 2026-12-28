import Foundation

extension Source {
  public var browser: String? {
    switch self {
    case .arc: "company.thebrowser.Browser"
    case .arcMod: "company.thebrowser.Browser.mod"
    case .chrome: "com.google.Chrome"
    case .brave: "com.brave.Browser"
    case .edge: "com.microsoft.edgemac"
    case .vivaldi: "com.vivaldi.Vivaldi"
    case .chromium: "org.chromium.Chromium"
    default: nil
    }
  }
}

private struct ConfigProblem: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

public struct Configuration: Sendable {
  public enum Chat: String, CaseIterable, Sendable { case messages, beeper }
  public static let defaults = Configuration(
    browsers: [.arc, .chrome], chats: Set(Chat.allCases), agents: Set(AgentTool.allCases),
    email: true)
  public static let fallback = Configuration(files: false)
  public private(set) var browsers: [Source] = []
  public private(set) var chats: Set<Chat> = []
  public private(set) var agents: Set<AgentTool> = []
  public private(set) var email = false
  public private(set) var windows = true
  public private(set) var files = true
  public private(set) var aliases: [Alias] = []

  public var sources: [Source] {
    var list = [Source.apps] + browsers
    if windows { list.append(.windows) }
    if !agents.isEmpty { list.append(.agents) }
    if !chats.isEmpty { list.append(.chats) }
    if files { list.append(.files) }
    if email { list.append(.email) }
    return list
  }

  public var permissions: [String] {
    var list = windows ? ["Accessibility"] : []
    if chats.contains(.messages) { list += ["Full Disk Access", "Contacts"] }
    return list + browsers.map { "Automation: " + $0.rawValue }
  }

  public static func parse(_ data: Data?, resolveApp: (String) -> URL?) throws -> Self {
    guard let data else { return .defaults }
    // Foundation accepts trailing commas. Skip quoted strings when checking for them.
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let json = String(data: data, encoding: .utf8),
      !json.matches(of: /"(?:[^"\\]|\\.)*"|,\s*[\]}]/).contains(where: { $0.output.first == "," })
    else {
      throw ConfigProblem("Use a valid JSON object for the Glide configuration.")
    }
    try checkKeys(object, ["browsers", "email", "chats", "agents", "windows", "files", "aliases"])
    func strings(_ key: String) throws -> [String] {
      guard let values = (object[key] ?? [String]()) as? [String] else {
        throw ConfigProblem("Use an array of strings for \(key).")
      }
      return values
    }
    func flag(_ key: String) throws -> Bool {
      guard let value = object[key] else { return true }
      guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else {
        throw ConfigProblem("Use true or false for \(key).")
      }
      return n.boolValue
    }
    var config = Configuration(windows: try flag("windows"), files: try flag("files"))
    for id in try strings("browsers") {
      guard let source = Source.allCases.first(where: { $0.browser == id }) else {
        throw ConfigProblem(
          "Leave \(id) out of browsers. Glide cannot script it. Use windows: to find its windows.")
      }
      if !config.browsers.contains(source) { config.browsers.append(source) }
    }
    if let email = object["email"] {
      guard email as? String == "superhuman" else {
        throw ConfigProblem("Set email to \"superhuman\" or omit it.")
      }
      config.email = true
    }
    for name in try strings("chats") {
      guard let chat = Chat(rawValue: name) else {
        throw ConfigProblem("Replace \(name) in chats with messages or beeper.")
      }
      config.chats.insert(chat)
    }
    for name in try strings("agents") {
      guard let agent = AgentTool(rawValue: name) else {
        throw ConfigProblem("Replace \(name) in agents with codex, claude, t3 or rex.")
      }
      config.agents.insert(agent)
    }
    guard let aliases = (object["aliases"] ?? []) as? [[String: Any]] else {
      throw ConfigProblem("Use an array of objects for aliases.")
    }
    var names = Set<String>()
    for (index, item) in aliases.enumerated() {
      try checkKeys(item, ["name", "open", "with"])
      guard let name = item["name"] as? String, !name.isEmpty,
        name == name.trimmingCharacters(in: .whitespacesAndNewlines),
        !name.contains(":"), name.rangeOfCharacter(from: .controlCharacters) == nil
      else {
        throw ConfigProblem("Give alias \(index + 1) a name without colons or surrounding spaces.")
      }
      let key = name.folding(options: .caseInsensitive, locale: nil)
      guard !Source.allCases.contains(where: { $0.rawValue.lowercased() == key }),
        AgentTool(rawValue: key) == nil, !["neon", "antigravity"].contains(key)
      else { throw ConfigProblem("Rename \(name). It is a search prefix.") }
      guard names.insert(key).inserted else {
        throw ConfigProblem("Rename the duplicate alias \(name).")
      }
      config.aliases.append(try Alias(name, item, resolveApp))
    }
    return config
  }

  private static func checkKeys(_ object: [String: Any], _ allowed: Set<String>) throws {
    if let key = object.keys.sorted().first(where: { !allowed.contains($0) }) {
      throw ConfigProblem("Remove the unknown key “\(key)”.")
    }
  }

  func alias(for query: String) -> Entry? {
    // Prefer the longest name when one alias is a prefix of another.
    aliases.compactMap { $0.match(query) }.max { $0.title.count < $1.title.count }
  }
}

public struct Alias: Sendable {
  public let name, open: String
  private let target: URL
  private let template: String?

  fileprivate init(_ name: String, _ item: [String: Any], _ resolveApp: (String) -> URL?) throws {
    self.name = name
    let invalid = ConfigProblem(
      "Set open for \(name) to an HTTPS URL, bundle identifier or absolute .app path.")
    guard let open = item["open"] as? String else { throw invalid }
    self.open = open
    if let url = Self.https(open) {
      target = url
    } else {
      let appPath = (open.hasPrefix("/") || open.hasPrefix("~/")) && open.hasSuffix(".app")
      guard !open.contains("\0"),
        appPath || open.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/) != nil
      else { throw invalid }
      guard let app = resolveApp(open), app.isFileURL else {
        throw ConfigProblem("Glide cannot find \(open). Check the app for alias \(name).")
      }
      target = app
    }
    if let value = item["with"] {
      guard let pattern = value as? String, pattern.contains("{}"),
        let boundary = pattern.dropFirst(8).firstIndex(where: { "/?#".contains($0) }),
        !pattern[..<boundary].contains("{}"),
        Self.https(pattern.replacingOccurrences(of: "{}", with: "x")) != nil
      else {
        throw ConfigProblem(
          "Use an HTTPS URL with a fixed host and {} after the host for \(name)’s with field.")
      }
      template = pattern
    } else {
      template = nil
    }
  }

  private static func https(_ text: String) -> URL? {
    guard text.prefix(8).lowercased() == "https://",
      let url = URL(string: text, encodingInvalidCharacters: false),
      let host = url.host(percentEncoded: true), !host.isEmpty, !host.contains("%"),
      url.user == nil, url.password == nil, (1...65535).contains(url.port ?? 443)
    else { return nil }
    let authority = text.dropFirst(8).prefix { !"/?#".contains($0) }
    guard authority == host || url.port != nil else { return nil }
    return url
  }

  fileprivate func match(_ query: String) -> Entry? {
    guard let range = query.range(of: name, options: [.anchored, .caseInsensitive]) else {
      return nil
    }
    let rest = query[range.upperBound...]
    let url: URL
    if rest.isEmpty {
      url = target
    } else {
      guard let template, rest.first?.isWhitespace == true else { return nil }
      let text = rest.drop(while: { $0.isWhitespace })
      let safe = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_~")
      guard !text.isEmpty,
        let encoded = String(text).addingPercentEncoding(withAllowedCharacters: safe)
      else { return nil }
      // Browsers normalize even %2E and %2E%2E when they form a whole path segment.
      let end = template.firstIndex { "?#".contains($0) } ?? template.endIndex
      let pathValue =
        text == "." || text == ".." ? encoded.replacingOccurrences(of: "%", with: "%25") : encoded
      let address =
        template[..<end].replacingOccurrences(of: "{}", with: pathValue)
        + template[end...].replacingOccurrences(of: "{}", with: encoded)
      guard let result = Self.https(address)
      else { return nil }
      url = result
    }
    return Entry(
      "alias:" + name + ":" + url.absoluteString, name,
      url.isFileURL ? url.path : url.absoluteString, "Open", url)
  }
}

/// A failed edit must never partially replace the active sources or aliases.
public struct ConfigState: Sendable {
  public private(set) var current = Configuration.fallback
  public private(set) var problem: String?
  private var previous: Data?

  public init() {}

  public mutating func reload(read: () throws -> Data?, resolveApp: (String) -> URL?) {
    do {
      let data = try read()
      if data != nil && data == previous && problem == nil { return }
      current = try Configuration.parse(data, resolveApp: resolveApp)
      previous = data
      problem = nil
    } catch {
      if previous == nil { current = .fallback }
      problem = error.localizedDescription
    }
  }
}
