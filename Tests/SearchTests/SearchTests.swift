import Foundation
import Search
import Testing

private func row(_ name: String, _ detail: String = "App") -> Entry {
  Entry(name + detail, name, detail, "Open", URL(fileURLWithPath: "/" + name))
}
@Test func filteringPreservesTargets() {
  let rows = [
    row("Activity Monitor"), row("AirPort Utility"), row("ArcMod"), row("Arc"),
    row("ChatGPT", "App · Codex"), row("ColorSync Utility"), row("Finder"),
  ]
  #expect(Entry.find(rows, "Arc").map(\.title) == ["Arc", "ArcMod"])
  #expect(Entry.find(rows, "codex").first?.url.path == "/ChatGPT")
  #expect(Entry.find(rows, "Finder").first?.title == "Finder")
  #expect(Entry.find(rows, "nonsenseresult").isEmpty)
}
@Test func sourcesAndTies() {
  let rows = [row("Sam", "WhatsApp · Beeper"), row("Sam", "Instagram"), row("Sam", "iMessage")]
  #expect(Entry.find(rows, "sam").map(\.id) == rows.map(\.id))
  #expect(Entry.find(rows, "sam beeper").first?.id == rows.first?.id)
  #expect(Entry.find(rows, "sam imessage").first?.id == rows.last?.id)
}
@Test func chatPreference() {
  let active = Activity("Messages", days: 4, sentDays: 8, receivedDays: 10)
  let side = Activity("Instagram", days: 0)
  #expect(active.score > side.score)
  #expect(Activity("Instagram", days: 1, pinned: true).score > Activity("WhatsApp", days: 80).score)
  #expect(Activity("Messages", days: 0, archived: true).score < side.score)
}
@Test func privateDecision() throws {
  let plan = AssistantPlan.example
  let body = String(decoding: try plan.body(), as: UTF8.self)
  #expect(body.contains("main_chat"))
  #expect(!body.contains("handle"))
  func decide(_ option: String, _ confidence: Double) throws -> AssistantPlan.Suggestion {
    try plan.interpret(
      Data(
        """
        {"answers":[{"type":"choice","name":"main_chat","choice":"\(option)","confidence":\(confidence)}]}
        """.utf8))
  }
  #expect(try decide("r0", 0.92) == .main(0))
  #expect(try decide("r1", 0.62) == .uncertain)
  #expect(try decide("unknown", 0.97) == .uncertain)
  #expect(throws: AssistantPlan.Problem.self) { try decide("r9", 0.92) }
  #expect(throws: AssistantPlan.Problem.self) { try AssistantPlan.compare([]).body() }
}
@Test func aliasSuggestion() throws {
  let plan = AssistantPlan.aliases(.claude)
  let request = String(decoding: try plan.body(), as: UTF8.self)
  #expect(request.contains("Claude Code"))
  let payload = Data(
    #"{"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"{\"aliases\":[\"Fable\"]}"}]}]}"#
      .utf8)
  #expect(try plan.interpret(payload) == .aliases(["Fable"]))
  #expect(throws: AssistantPlan.Problem.self) {
    try plan.interpret(
      Data(
        String(decoding: payload, as: UTF8.self).replacingOccurrences(
          of: "Fable", with: "open://bad"
        ).utf8))
  }
}
@Test func syntheticRoundTrip() async throws {
  let plan = AssistantPlan.example
  let preview = try plan.body()
  let answer = try await plan.evaluate { request in
    #expect(request.url?.absoluteString == "https://api.openai.com/v1/decisions")
    #expect(request.httpBody == preview)
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    return Data(
      #"{"answers":[{"type":"choice","name":"main_chat","choice":"r1","confidence":0.91}]}"#.utf8)
  }
  #expect(answer == .main(1))
}

@Test func unifiedSearch() {
  let tab = row("Orbit", "Arc tab")
  let app = row("Orbit Studio")
  let groups: [Source: [Entry]] = [.apps: [app], .arc: [tab], .agents: [row("Orbit", "Codex")]]
  #expect(SearchQuery("orbit").find(in: groups).map(\.id) == ["OrbitCodex", tab.id, app.id])
  #expect(SearchQuery(" ARC: orbit ").find(in: groups).map(\.id) == [tab.id])
  #expect(SearchQuery("agents:").find(in: groups).map(\.id) == ["OrbitCodex"])
  #expect(SearchQuery("https://example.com").text == "https://example.com")
  #expect(SearchQuery(" ").find(in: groups).isEmpty)
}

@Test func explicitAliasWinsAcrossSources() {
  let url = URL(fileURLWithPath: "/ChatGPT.app")
  let app = Entry("app", "ChatGPT", "App", "Open", url, aliases: ["Codex"])
  let thread = Entry("thread", "Codex", "Agent", "Jump", url)
  let named = Entry("manual", "Project", "Agent", "Jump", url, nickname: "Codex")
  #expect(Entry.find([thread, app, named], "codex").map(\.id) == ["manual", "app", "thread"])
}

@Test func runningSessionsAndUsageRankComparableMatches() {
  let active = Entry(
    "working", "Orbit", "T3 · running", "Jump", URL(fileURLWithPath: "/T3"), active: true)
  let idle = row("Orbit", "Agent")
  let tab = row("Orbit", "Tab")
  let file = row("Orbit", "File")
  let groups: [Source: [Entry]] = [.files: [file], .arc: [tab], .agents: [idle, active]]
  let search = SearchQuery("orbit")
  #expect(search.find(in: groups).map(\.id) == [active.id, idle.id, tab.id, file.id])
  #expect(
    search.find(in: groups, usage: [idle.id: 999]).map(\.id) == [
      active.id, idle.id, tab.id, file.id,
    ])
  #expect(SearchQuery("files: Orbit").find(in: groups).map(\.id) == [file.id])
  let exact = row("Orb", "File")
  #expect(
    SearchQuery("orb").find(in: [.files: [exact], .agents: [active]], usage: [active.id: 99]).first?
      .id == active.id)
}

@Test func filesStayBelowEveryLiveMatch() {
  let thread = row("Work", "T3")
  let chat = row("Team", "Beeper T3")
  let tab = row("Other", "T3 tab")
  let window = row("Other", "T3 window")
  let app = row("T3 Code")
  let files = (0..<100).map { row("T3", "File \($0)") }
  var sources: [Source: [Entry]] = [
    .agents: [thread], .chats: [chat], .arc: [tab], .windows: [window], .apps: [app],
  ]
  let search = SearchQuery("T3")
  let before = search.find(in: sources)
  #expect(before.map(\.id) == [app.id, thread.id, chat.id, tab.id, window.id])
  sources[.files] = files
  let after = search.find(in: sources, usage: [files[0].id: 500])
  #expect(after.prefix(5).map(\.id) == before.map(\.id))
  #expect(after[3].id == tab.id)
}

@Test func explicitCommands() {
  #expect(Shortcut.matching("new chat") == [.messages, .beeper])
  #expect(Shortcut.matching("NEW CLAUDE") == [.rex, .claude])
  #expect(Shortcut.matching("new t3 code") == [.t3])
  #expect(Shortcut.matching("new text file") == [.text])
  #expect(Shortcut.matching("new codex") == [.codex])
  #expect(Shortcut.matching("new rex -- arbitrary command").isEmpty)
}

@Test func conversationRanking() {
  func chat(_ title: String, _ activity: Activity) -> Entry {
    Entry(
      activity.network, title, activity.network, "Focus", URL(fileURLWithPath: "/Beeper"),
      chat: activity)
  }
  let wa = chat("Sam Rivera", Activity("WhatsApp", days: 0, sentDays: 22, receivedDays: 24))
  let ig = chat("Sam", Activity("instagramgo", days: 3, sentDays: 3, receivedDays: 2))
  let tw = chat("Sam", Activity("Twitter", days: 12, sentDays: 3, receivedDays: 3))
  let im = chat("Sam", Activity("iMessage", days: 1))
  let groups: [Source: [Entry]] = [.chats: [tw, ig, im, wa]]
  #expect(SearchQuery("Sam").find(in: groups).map(\.id) == [wa.id, im.id, ig.id, tw.id])
  #expect(SearchQuery("sam instagram").find(in: groups).map(\.id) == [ig.id])
  #expect(SearchQuery("sam twitter").find(in: groups).map(\.id) == [tw.id])
  let old = chat("Sam", Activity("WhatsApp", days: 300, archived: true))
  #expect(SearchQuery("sam").find(in: [.chats: [old, ig]]).first?.id == ig.id)
}

@Test func timestampsAndChoices() throws {
  let now = Date(timeIntervalSince1970: 1_700_000_000)
  let url = URL(fileURLWithPath: "/T3")
  let a = Entry("a", "Orbit", "T3", "Jump", url, lastActive: now.addingTimeInterval(-120))
  let b = Entry("b", "Orbit", "T3", "Jump", url, lastActive: now.addingTimeInterval(-20))
  let query = SearchQuery("T3")
  let groups: [Source: [Entry]] = [.agents: [a, b]]
  #expect(query.find(in: groups, now: now).first?.id == "b")
  var history = SelectionHistory()
  history.record("a", at: now)
  let loaded = try JSONDecoder().decode(SelectionHistory.self, from: JSONEncoder().encode(history))
  #expect(query.find(in: groups, usage: loaded.boosts(at: now), now: now).first?.id == "a")
  #expect(loaded.boosts(at: now.addingTimeInterval(31 * 86400)).isEmpty)
}

@Test func neonRoutesOnlyToT3Antigravity() {
  let t3 = Entry("t3", "Orbit", "T3", "Jump", URL(fileURLWithPath: "/T3"), isNeon: true)
  let groups: [Source: [Entry]] = [
    .agents: [row("Neon Orbit", "Codex"), t3], .apps: [row("Antigravity")], .files: [row("neon")],
  ]
  for q in [
    "Neon", "Neon Orbit", "Orbit in Neon", "Antigravity", "agents: Neon Orbit", "Neon: Orbit",
  ] {
    #expect(SearchQuery(q).find(in: groups).map(\.id) == ["t3"])
  }
  #expect(SearchQuery("neon nonexistent").find(in: groups).isEmpty)
  #expect(SearchQuery("files: neon").find(in: groups).count == 1)
}

@Test func filtersUseToolIdentity() {
  let url = URL(fileURLWithPath: "/tool")
  let agents = AgentTool.allCases.map {
    Entry($0.rawValue, "Same title", "codex rex claude t3", "Jump", url, tool: $0)
  }
  let groups: [Source: [Entry]] = [.agents: agents, .arc: [row("Same title", "Arc")]]
  for tool in AgentTool.allCases {
    for suffix in ["", "Same", " Same title"] {
      #expect(
        SearchQuery(tool.rawValue.uppercased() + ":" + suffix).find(in: groups).map(\.id) == [
          tool.rawValue
        ])
    }
  }
  #expect(SearchQuery("arc:same").find(in: groups).count == 1)
  #expect(SearchQuery("rex:noresult").find(in: groups).isEmpty)
}

@Test func personBeatsIncidentalTaskAndOldSocialMatches() {
  let url = URL(fileURLWithPath: "/tool")
  func chat(_ title: String, _ network: String, _ days: Int) -> Entry {
    Entry(
      network, title, network, "Focus", url,
      chat: Activity(
        network, days: days, sentDays: days > 0 ? 20 : 0, receivedDays: days > 0 ? 20 : 0,
        pinned: days > 0))
  }
  let direct = chat("Alex Rivera", "iMessage", 0)
  let chats = [
    chat("Alex", "Twitter", 3), chat("Alex", "Instagram", 8), chat("Alex", "WhatsApp", 40), direct,
  ]
  let prompt = Entry(
    "task", String(repeating: "work ", count: 50) + "Alex", "Codex", "Jump", url, active: true,
    tool: .codex)
  let partial = Entry(
    "other", "Implement alexandrite theme", "T3", "Jump", url, active: true, lastActive: Date())
  let groups: [Source: [Entry]] = [.agents: [prompt, partial], .chats: chats]
  let matches = SearchQuery("Alex").find(
    in: groups, usage: ["Twitter": 90, "WhatsApp": 90, "Instagram": 90])
  #expect(matches.first?.id == direct.id)
  #expect(!matches.contains { $0.id == prompt.id })
}

@Test func providerDoesNotFloodRoot() {
  let sessions = (0..<20).map {
    Entry(
      String($0), "Task \($0)", "T3 Code", "Jump", URL(fileURLWithPath: "/tool"), active: $0 == 15,
      tool: .t3)
  }
  let groups: [Source: [Entry]] = [
    .agents: sessions, .apps: [row("T3 Code")], .arc: [row("T3 docs")],
  ]
  let matches = SearchQuery("T3").find(in: groups)
  #expect(matches.first?.id == "15")
  #expect(matches.count == 5)
  #expect(SearchQuery("t3:").find(in: groups).count == 20)
  #expect(SearchQuery("agents:t3").find(in: groups).count == 20)
  #expect(SearchQuery("tri").find(in: groups).isEmpty)
  #expect(SearchQuery("neon:orbit").neon)
  #expect(SearchQuery("neon:orbit").text == "orbit")
}

@Test func rexWindowIsScopedByOwner() {
  let url = URL(fileURLWithPath: "/Rex")
  let rex = Entry("window", "OrbitAgent", "Rex", "Raise", url, tool: .rex)
  let windows: [Source: [Entry]] = [.windows: [rex, row("Rex OrbitAgent")]]
  #expect(SearchQuery("rex:OrbitAgent").find(in: windows).map(\.id) == ["window"])
  #expect(SearchQuery("rex: OrbitAgent").find(in: windows).map(\.id) == ["window"])
  #expect(SearchQuery("neon:").find(in: windows).isEmpty)
}

@Test func providerWindowBeatsHistoryAndOtherTools() {
  let now = Date()
  let url = URL(fileURLWithPath: "/tool")
  let windows = [
    Entry("background", "T3 Code", "Window", "Raise", url, tool: .t3),
    Entry("focused", "Glide", "Window", "Raise", url, active: true, tool: .t3),
  ]
  let history = (0..<8).map {
    Entry("old\($0)", "T3", "Codex · ChatGPT", "Jump", url, tool: .codex)
  }
  let live = Entry("live", "Project", "T3", "Jump", url, active: true, lastActive: now, tool: .t3)
  let groups: [Source: [Entry]] = [
    .agents: history + [live], .windows: windows, .apps: [row("T3 Code")],
  ]
  for q in ["T3", "t3 code"] {
    let ids = SearchQuery(q).find(in: groups, usage: ["old0": 90, "live": 90], now: now).map(\.id)
    #expect(Array(ids.prefix(3)) == ["focused", "live", "background"])
  }
  #expect(SearchQuery("t3:").find(in: groups).allSatisfy { $0.tool == .t3 })
  #expect(SearchQuery("codex:T3").find(in: groups).count == 8)
}

@Test func chipChangesRetainTerms() {
  let search = SearchQuery("rex:Glide project")
  for key in Configuration.defaults.sources.map({ $0.rawValue.lowercased() })
    + AgentTool.allCases.map(\.rawValue)
    + ["neon"]
  {
    let scoped = SearchQuery(search.applying(key))
    #expect(scoped.prefix == key)
    #expect(scoped.applying(nil) == "Glide project")
  }
  #expect(SearchQuery("arc:").applying(nil).isEmpty)
}

@Test func rankingControlsExplainAndPersist() throws {
  let url = URL(fileURLWithPath: "/tool")
  let live = Entry("focused", "Glide", "T3", "Raise", url, active: true, tool: .t3)
  let session = Entry(
    "session", "Glide", "T3", "Jump", url, active: true, lastActive: Date(), tool: .t3)
  let candidates: [Source: [Entry]] = [.agents: [session], .windows: [live]]
  let query = SearchQuery("t3")
  var weights = RankingWeights()
  #expect(query.find(in: candidates, weights: weights).first?.id == live.id)
  #expect(
    query.explanation(for: live, source: .windows, usage: 0, weights: weights).contains("1100 pts"))
  weights[.windows] = -500
  #expect(weights[.windows] == -300)
  #expect(query.find(in: candidates, weights: weights).first?.id == session.id)
  weights.activity = 0
  weights.recency = 0
  weights.usage = 0
  #expect(
    query.explanation(for: session, source: .agents, usage: 90, weights: weights).contains(
      "535 pts"))
  #expect(
    try JSONDecoder().decode(RankingWeights.self, from: JSONEncoder().encode(weights)) == weights)
}

@Test func chatAliasKeepsHandleAndActivity() {
  let chat = Entry(
    "direct", "Person", "WhatsApp · Beeper", "Focus", URL(fileURLWithPath: "/app"),
    keywords: "handle123", chat: Activity("WhatsApp", days: 0)
  ).withNickname("orbit")
  let groups: [Source: [Entry]] = [.chats: [chat], .apps: [row("Orbit")]]
  #expect(SearchQuery("orbit").find(in: groups).first?.id == "direct")
  #expect(SearchQuery("chats:handle123").find(in: groups).first?.chat?.network == "WhatsApp")
  #expect(SearchQuery("apps:orbit").find(in: groups).count == 1)
}

@Test func incidentalSearchSubstringDoesNotDisplaceArc() {
  let session = Entry(
    "session", "Glide search improvements", "T3", "Jump",
    URL(fileURLWithPath: "/T3"), active: true, lastActive: Date(), tool: .t3)
  let matches = SearchQuery("Arc").find(in: [
    .apps: [row("Arc"), row("Arc Beta")], .agents: [session],
  ])
  #expect(matches.prefix(2).map(\.title) == ["Arc", "Arc Beta"])
}

@Test func splitProjectNameRanksLiveWindowAboveIncidentalMatches() {
  let url = URL(fileURLWithPath: "/Rex.app")
  let window = Entry(
    "window", "Clean up ArcModAgent fixtures", "Window 1 · Rex",
    "Raise", url, active: true, tool: .rex)
  let tab = Entry("tab", "Model settings", "Arc tab · example.org", "Switch", url)
  let incidental = Entry("history", "Research models", "Codex", "Jump", url, tool: .codex)
  let similar = Entry("project", "Update ArcModAgent tests", "T3", "Jump", url, tool: .t3)
  let groups: [Source: [Entry]] = [
    .windows: [window], .arc: [tab], .agents: [incidental, similar],
  ]
  for text in ["arc mod", "ARC  Mod", "arcmod"] {
    let results = SearchQuery(text).find(in: groups, usage: ["tab": 90])
    #expect(results.first?.id == window.id)
  }
  #expect(SearchQuery("arc:mod").find(in: groups).map(\.id) == ["tab"])
  #expect(SearchQuery("rex:arc mod").find(in: groups).map(\.id) == ["window"])
  let query = SearchQuery("arc mod")
  #expect(
    query.find(in: [.windows: [window], .arc: [tab]], usage: ["tab": 90]).first?.id == window.id)
  #expect(
    query.find(in: [.windows: [window], .apps: [row("X").withNickname("arc mod")]]).first?.title
      == "X")
  var weights = RankingWeights()
  weights.activity = 0
  #expect(query.find(in: groups, weights: weights).first?.id == similar.id)
}

@Test func compoundSearchRequiresAWordBoundaryAndKeepsLiteralPhrases() {
  let query = SearchQuery("arc mod")
  let middle = row("Search models")
  let joined = row("Build ArcModAgent")
  let phrase = row("Build Arc Mod tools")
  let tab = row("Models", "Arc tab")
  let groups: [Source: [Entry]] = [.apps: [middle, joined, phrase], .arc: [tab]]
  #expect(query.find(in: groups).map(\.id) == [phrase.id, joined.id, tab.id, middle.id])
  #expect(SearchQuery("mod arc").find(in: [.apps: [joined], .arc: [tab]]).first?.id == tab.id)
}

@Test func emailDoesNotFloodUnifiedSearch() {
  let now = Date()
  let rows = (0..<10).map { i in
    Entry(
      "email:\(i)", "Project \(i)", "Inbox", "Open", URL(fileURLWithPath: "/Superhuman.app"),
      keywords: "budget", lastActive: now.addingTimeInterval(Double(i - 10) * 86400))
  }
  let app = row("Budget")
  let groups: [Source: [Entry]] = [.apps: [app], .email: rows]
  let mixed = SearchQuery("budget").find(in: groups, now: now)
  #expect(mixed.first?.id == app.id)
  #expect(mixed.count == 4)
  let scoped = SearchQuery("email: budget").find(in: groups, now: now)
  #expect(scoped.count == 10)
  #expect(scoped.first?.id == "email:9")
  #expect(SearchQuery("email:").find(in: groups).count == 10)
  #expect(SearchQuery("apps:budget").find(in: groups).count == 1)
}

@Test func emailSubjectAndSenderOutrankBody() {
  let url = URL(fileURLWithPath: "/Superhuman.app")
  let rows = [
    Entry("body", "Trip", "Inbox", "Open", url, keywords: "sam"),
    Entry("sender", "Plans", "Inbox · Sam", "Open", url, keywords: "sam"),
    Entry("subject", "Sam", "Inbox", "Open", url, keywords: "sam"),
  ]
  #expect(
    SearchQuery("email:sam").find(in: [.email: rows]).map(\.id) == ["subject", "sender", "body"])
}
