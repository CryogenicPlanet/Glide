import Foundation
import Search
import Testing

private let notes = URL(fileURLWithPath: "/Applications/Notes.app", isDirectory: true)

private func parse(_ json: String) throws -> Configuration {
  try Configuration.parse(Data(json.utf8)) {
    ["com.apple.Notes", notes.path].contains($0) ? notes : nil
  }
}

@Test func noFileAndEmptyConfigAreDifferent() throws {
  let all = try Configuration.parse(nil) { _ in nil }
  #expect(all.sources == [.apps, .arc, .chrome, .windows, .agents, .chats, .files, .email])
  #expect(all.chats == [.messages, .beeper])
  #expect(all.agents == Set(AgentTool.allCases))
  #expect(SearchQuery("new", config: all).shortcuts == Shortcut.allCases)
  #expect(SearchQuery("new neon", config: all).shortcuts == [.t3])
  #expect(SearchQuery("brave: a", config: all).source == nil)
  #expect(SearchQuery("chirp", config: all).find(in: [:]).isEmpty)

  let empty = try parse("{}")
  #expect(empty.sources == [.apps, .windows, .files])
  #expect(empty.permissions == ["Accessibility"])
  #expect(SearchQuery("new", config: empty).shortcuts == [.text])
  let apps = try parse(#"{"windows":false,"files":false}"#)
  #expect(apps.sources == [.apps])
  #expect(apps.permissions.isEmpty)
  #expect(SearchQuery("new", config: apps).shortcuts.isEmpty)
  #expect(SearchQuery("new neon", config: apps).shortcuts.isEmpty)
  for key in [
    "chats", "agents", "arc", "codex", "t3", "antigravity", "neon", "email", "windows", "files",
  ] {
    let query = SearchQuery(key + ": x", config: apps)
    #expect(query.source == nil)
    #expect(query.text == key + ": x")
  }
}

@Test func individualSourcesAndPermissions() throws {
  let subset = try parse(
    #"{"windows":false,"chats":["beeper"],"agents":["codex"],"email":"superhuman"}"#)
  #expect(subset.permissions.isEmpty)
  #expect(subset.sources == [.apps, .agents, .chats, .files, .email])
  #expect(SearchQuery("new", config: subset).shortcuts == [.text, .beeper, .codex])
  #expect(SearchQuery("new claude", config: subset).shortcuts.isEmpty)
  #expect(SearchQuery("in neon", config: subset).text == "in neon")
  let query = SearchQuery("codex:", config: subset)
  #expect(query.tool == .codex)
  let window = Entry("w", "Orbit", "", "Raise", notes, tool: .codex)
  #expect(query.find(in: [.windows: [window]]).isEmpty)
  #expect(SearchQuery("orbit", config: subset).find(in: [.windows: [window]]).isEmpty)
  let rex = try parse(#"{"agents":["rex"]}"#)
  #expect(SearchQuery("new claude", config: rex).shortcuts.isEmpty)
  let desktop = try parse(#"{"agents":["claude"]}"#)
  #expect(SearchQuery("new claude", config: desktop).shortcuts == [.claude])
  let messages = try parse(#"{"chats":["messages"],"agents":["t3","rex","claude"]}"#)
  #expect(messages.permissions == ["Accessibility", "Full Disk Access", "Contacts"])
  #expect(SearchQuery("new", config: messages).shortcuts == [.text, .messages, .rex, .claude, .t3])
  #expect(SearchQuery("new neon", config: messages).shortcuts == [.t3])
}

@Test func browserPrefixes() throws {
  let config = try parse(
    """
    {"browsers":["company.thebrowser.Browser","company.thebrowser.Browser.mod","com.google.Chrome",
      "com.brave.Browser","com.microsoft.edgemac","com.vivaldi.Vivaldi","org.chromium.Chromium",
      "org.chromium.Chromium"],"windows":false}
    """)
  #expect(config.browsers == [.arc, .arcMod, .chrome, .brave, .edge, .vivaldi, .chromium])
  #expect(config.permissions == config.browsers.map { "Automation: " + $0.rawValue })
  var rows: [Source: [Entry]] = [:]
  for source in config.browsers {
    rows[source] = [Entry(source.rawValue, "Docs", "", "Switch", notes)]
  }
  for source in config.browsers {
    let query = SearchQuery(source.rawValue + ":Docs", config: config)
    #expect(query.source == source)
    #expect(query.prefix == source.rawValue.lowercased())
    #expect(query.find(in: rows).map(\.id) == [source.rawValue])
  }
  for id in ["com.apple.Safari", "org.mozilla.firefox"] {
    do {
      _ = try parse(#"{"browsers":["\#(id)"]}"#)
      Issue.record("Accepted unsupported browser")
    } catch {
      #expect(error.localizedDescription.contains(id))
      #expect(error.localizedDescription.contains("windows:"))
    }
  }
}

@Test func strictConfiguration() {
  for json in [
    "", "{", "[]", "null", #"{"files":false,}"#, #"{"agents":["t3",]}"#,
    #"{"unknown":true}"#, #"{"email":"gmail"}"#, #"{"email":null}"#,
    #"{"browsers":"com.google.Chrome"}"#, #"{"agents":["unknown"]}"#, #"{"chats":["slack"]}"#,
    #"{"windows":1}"#, #"{"files":"true"}"#, #"{"aliases":null}"#,
    #"{"aliases":[{"name":"a","open":"com.apple.Notes","extra":1}]}"#,
    #"{"aliases":[{"name":"a","open":"com.apple.Notes","with":null}]}"#,
    #"{"aliases":[{"name":"Straße","open":"com.apple.Notes"},{"name":"STRASSE","open":"https://ex.org"}]}"#,
    #"{"aliases":[{"name":"a","open":"com.apple.Notes"},{"name":"A","open":"https://ex.org"}]}"#,
  ] {
    #expect(throws: (any Error).self) { try parse(json) }
  }
  for name in Source.allCases.map(\.rawValue) + AgentTool.allCases.map(\.rawValue)
    + ["NEON", "Antigravity", "abc:", "", " "]
  {
    #expect(throws: (any Error).self) {
      try parse(#"{"aliases":[{"name":"\#(name)","open":"com.apple.Notes"}]}"#)
    }
  }
}

@Test func aliasDestinationsAndPriority() throws {
  let config = try parse(
    """
    {"agents":["t3"],"aliases":[
      {"name":"Notes","open":"com.apple.Notes"},
      {"name":"Memo","open":"/Applications/Notes.app"},
      {"name":"new","open":"https://example.org"},
      {"name":"new neon","open":"https://example.org/neon"}
    ]}
    """)
  for name in ["NOTES", "memo", "apps: notes"] {
    let row = try #require(SearchQuery(name, config: config).alias)
    #expect(row.url == notes)
    #expect(row.detail == notes.path)
  }
  let other = Entry("x", "new", "", "Open", notes, nickname: "new")
  let rows = SearchQuery("NeW", config: config).find(in: [.apps: [other]], actions: [other])
  #expect(rows.first?.detail == "https://example.org")
  #expect(SearchQuery("new neon", config: config).alias?.detail == "https://example.org/neon")
  for query in ["not", "notes xyz", "notesmore", "files: notes"] {
    #expect(SearchQuery(query, config: config).alias == nil)
  }
}

@Test func onlyAppsAndFixedHTTPS() {
  for open in [
    "https://", "https:///path", "http://a.org", "file:///Example.app", "javascript:alert(1)",
    "mailto:user@test", "open /Applications/Notes.app", "/bin/sh", "org.example.Missing",
    "/Applications/Missing.app", "https://alice@example.org", "https://example.org:999999/",
  ] {
    #expect(throws: (any Error).self) {
      try parse(#"{"aliases":[{"name":"go","open":"\#(open)"}]}"#)
    }
  }
  for pattern in [
    "https://{}/path", "https://a.{}.org/", "https://example.org:{}/",
    "https://{}@example.org/", "https://fixed.org", "http://example.org/{}", "file:///tmp/{}",
    "https://x.org@evil.org/{}", "https:///{}", "echo {}",
  ] {
    #expect(throws: (any Error).self) {
      try parse(#"{"aliases":[{"name":"go","open":"https://example.org","with":"\#(pattern)"}]}"#)
    }
  }
}

@Test func templateKeepsOneSegmentAndParameter() throws {
  let config = try parse(
    """
    {"agents":["t3"],"aliases":[{"name":"pr","open":"https://example.org/pulls",
      "with":"https://example.org/pull/{}?q={}&fixed=yes#top"}]}
    """)
  #expect(SearchQuery("pr", config: config).alias?.detail == "https://example.org/pulls")
  #expect(
    SearchQuery("PR 412", config: config).alias?.detail
      == "https://example.org/pull/412?q=412&fixed=yes#top")
  for input in [
    "../", "?x=", "#", "//evil.com", "a\nb", "x&evil=yes", "a+b", "%2f", "a\\b", "Neon 🌕",
  ] {
    let row = try #require(SearchQuery("pr " + input, config: config).alias)
    let parts = try #require(URLComponents(url: row.url, resolvingAgainstBaseURL: false))
    #expect(row.detail == row.url.absoluteString)
    #expect(parts.host == "example.org")
    #expect(parts.fragment == "top")
    #expect(parts.percentEncodedPath.split(separator: "/").count == 2)
    #expect(parts.path == "/pull/" + input)
    #expect(
      parts.queryItems == [
        URLQueryItem(name: "q", value: input), URLQueryItem(name: "fixed", value: "yes"),
      ])
  }
  for input in [".", ".."] {
    let row = try #require(SearchQuery("pr " + input, config: config).alias)
    #expect(row.url.path(percentEncoded: true).hasPrefix("/pull/%252E"))
    #expect(
      URLComponents(url: row.url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == input
    )
  }
}

@Test func keepLastGoodFile() throws {
  var state = ConfigState()
  func reload(_ json: String?) {
    state.reload(read: { json.map { Data($0.utf8) } }, resolveApp: { _ in nil })
  }
  reload("{")
  #expect(state.problem != nil)
  #expect(state.current.sources == [.apps, .windows])
  reload(#"{"agents":["codex"],"windows":false}"#)
  #expect(state.problem == nil)
  reload(#"{"email":"superhuman","aliases":[{"name":"go","open":"org.example.Missing"}]}"#)
  #expect(state.problem != nil)
  #expect(state.current.sources == [.apps, .agents, .files])
  reload("{}")
  #expect(state.problem == nil)
  #expect(state.current.sources == [.apps, .windows, .files])
  reload(nil)
  #expect(state.current.sources == Configuration.defaults.sources)
}
