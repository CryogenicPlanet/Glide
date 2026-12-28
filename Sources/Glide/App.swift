import Carbon
import Contacts
import CryptoKit
import MailIndex
import Search
import SwiftUI

// Keep blocking reads off the main actor while preserving the refresh task’s cancellation.
@concurrent private func readSource<T: Sendable>(_ read: @Sendable () throws -> T) async throws -> T
{
  try Task.checkCancellation()
  return try read()
}

func catalog() -> [Entry] {
  let aliases = [
    "com.openai.codex": "Codex · Astra · agent", "com.t3tools.t3code": "T3 · agent",
    "com.anthropic.claudefordesktop": "Claude Code · Fable · agent",
    "com.superlogical.rex": "agent",
    "com.apple.MobileSMS": "iMessage · chat", "com.automattic.beeper.desktop": "chat",
    "com.tinyspeck.slackmacgap": "chat",
  ]
  let roots = [
    "/Applications", "/System/Applications", "/System/Applications/Utilities",
    "/Applications/Utilities", NSHomeDirectory() + "/Applications",
  ]
  let urls = roots.flatMap { path in
    (try? FileManager.default.contentsOfDirectory(
      at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil, options: .skipsHiddenFiles))
      ?? []
  }
  return (urls + [URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")]).filter {
    $0.pathExtension == "app" && $0.lastPathComponent != "Glide.app"
  }.map { url in
    let id = Bundle(url: url)?.bundleIdentifier ?? ""
    let alias = aliases[id].map { "   ·   " + $0 } ?? ""
    return Entry(
      url.path, url.deletingPathExtension().lastPathComponent, "App" + alias, "Open", url,
      aliases: aliases[id]?.components(separatedBy: " · ").filter { $0 != "agent" && $0 != "chat" }
        ?? [])
  }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
}
@MainActor final class Model: ObservableObject {
  private static let rankingPreference = "rankingWeightsV1"
  private var rankedAt = Date()
  @Published var weights: RankingWeights =
    UserDefaults.standard.data(forKey: Model.rankingPreference)
    .flatMap { try? JSONDecoder().decode(RankingWeights.self, from: $0) } ?? RankingWeights()
  {
    didSet {
      if let data = try? JSONEncoder().encode(weights) {
        UserDefaults.standard.set(data, forKey: Self.rankingPreference)
      }
      rank()
    }
  }
  func resetWeights() { weights = RankingWeights() }
  func explanation(for item: Entry) -> String {
    guard let source = owners[item.id] else { return "Shortcut · explicit command" }
    return filter.explanation(
      for: item, source: source, usage: boosts[item.id] ?? 0, weights: weights, now: rankedAt)
  }
  @Published var opening = false
  @Published var pending = Set<Source>()
  @Published var windowsAccess: Availability = .checking
  @Published var contactsAccess: Availability = .checking
  @Published var browserAccess: [Source: Availability] = [:]
  @Published var messagesAccess: Availability = .checking
  @Published var beeperAccess: Availability = .checking
  @Published var notes: [Source: String] = [:]
  @Published private(set) var results: [Entry] = []
  private var groups: [Source: [Entry]] = [:]
  private var owners: [String: Source] = [:]
  func source(of item: Entry) -> Source? { owners[item.id] }
  @Published private(set) var configuration = ConfigState()
  var config: Configuration { configuration.current }
  var filter: SearchQuery { SearchQuery(query, config: config) }
  func reloadConfig() {
    ConfigFile.load(&configuration)
    if !config.chats.contains(.beeper) { token = "" }
  }
  private var closed = Set<Source>()
  var status: String {
    if let source = filter.source, closed.contains(source) {
      return "Open the browser, then refresh."
    }
    if filter.tool != nil && !filter.neon {
      return [notes[.agents], notes[.windows]].compactMap { $0 }.joined(separator: " · ")
    }
    if let source = filter.source { return notes[source] ?? "" }
    return config.sources.filter { notes[$0] != nil }.map(\.rawValue).joined(separator: " · ")
  }
  var loading: Bool {
    if filter.tool != nil && !filter.neon {
      return pending.contains(.agents) || pending.contains(.windows)
    }
    return filter.source.map { pending.contains($0) } ?? !pending.isEmpty
  }
  var canEdit: Bool {
    guard let selected, let owner = owners[selected.id] else { return false }
    return owner == .apps || owner == .agents || owner == .chats
  }
  @Published var query = "" {
    didSet {
      guard query != oldValue else { return }
      selectedID = nil
      error = nil
      scheduleMail()
      scheduleFiles()
      rank()
    }
  }
  @Published var selectedID: String?
  @Published var error: String?
  @Published var generation = 0
  @Published var token = ""
  @Published var settings = false
  @Published var preview = false
  var signals: [String: Signal] = [:]
  var comparison: AssistantPlan? {
    guard !query.isEmpty, let selected, owners[selected.id] == .chats, let rows = groups[.chats]
    else {
      return nil
    }
    let candidates = rows.filter { $0.title.lowercased() == selected.title.lowercased() }.compactMap
    { signals[$0.id] }
    return (2...8).contains(candidates.count) ? .compare(candidates) : nil
  }
  var previewTool: AssistantPlan.Tool {
    switch selected?.url.lastPathComponent {
    case "Claude.app": .claude
    case "Rex.app": .rex
    case "T3 Code (Nightly).app": .t3
    default: .codex
    }
  }
  @Published var edit: Entry?
  @Published var nickname = ""
  private func aliasKey(_ row: Entry) -> String {
    "alias-" + Data(SHA256.hash(data: Data(row.id.utf8))).base64EncodedString()
  }
  var selected: Entry? {
    guard let selectedID else { return results.first }
    return results.first(where: { $0.id == selectedID }) ?? results.first
  }
  func editAlias() {
    guard canEdit, let item = selected else {
      return
    }
    settings = false
    nickname = UserDefaults.standard.string(forKey: aliasKey(item)) ?? ""
    edit = item
  }
  func saveAlias() {
    guard let edit else { return }
    UserDefaults.standard.set(
      String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48)),
      forKey: aliasKey(edit))
    self.edit = nil
    query = ""
    refresh()
  }
  func decorate(_ rows: [Entry]) -> [Entry] {
    rows.map { row in
      guard let alias = UserDefaults.standard.string(forKey: aliasKey(row)), !alias.isEmpty else {
        return row
      }
      return row.withNickname(alias)
    }
  }
  private var destinations: [Source: Destinations] = [:]
  private var routes: [String: Chat.Route] = [:]
  private var apps: [Entry] = []
  private var jobs: [Task<Void, Never>] = []
  private var action: Task<Void, Never>?
  weak var panel: Palette?

  private var usage = Usage()
  private var boosts: [String: Int] = [:]
  private let mail = MailIndex()
  private var mailTask: Task<Void, Never>?
  private var mailLinks: [String: URL] = [:]
  @Published private(set) var mailStatus = SourceAccess("Email", .unknown, "Superhuman")
  private func scheduleMail() {
    mailTask?.cancel()
    pending.remove(.email)
    notes[.email] = nil
    mailLinks.removeAll()
    for row in groups.removeValue(forKey: .email) ?? [] {
      owners[row.id] = nil
      boosts[row.id] = nil
    }
    guard config.email else { return }
    let search = filter
    guard search.source == .email || (search.source == nil && search.text.count >= 3) else {
      return
    }
    guard MailIndex.supports(search.text) else {
      if search.source == .email { notes[.email] = "Enter up to 32 words or clear to browse" }
      return
    }
    let epoch = generation
    pending.insert(.email)
    mailTask = Task {
      do {
        try await Task.sleep(for: .milliseconds(130))
        let result = try await mail.search(search.text)
        guard epoch == generation, !Task.isCancelled else { return }
        pending.remove(.email)
        let available = result.accounts > 0
        let note =
          !available
          ? "No readable Superhuman inboxes"
          : result.skipped > 0 ? "Some email caches unavailable" : ""
        mailStatus = SourceAccess(
          "Email", !available ? .unavailable : result.skipped > 0 ? .partial : .ready,
          available ? "Superhuman · \(result.accounts) accounts" : "Superhuman")
        let rows = result.threads.map { thread in
          mailLinks[thread.id] = thread.link
          return Self.emailEntry(thread, query: search.text)
        }
        merge(.email, rows, search.source == .email || result.skipped > 0 ? note : "")
      } catch {
        guard epoch == generation, !Task.isCancelled else { return }
        pending.remove(.email)
        mailStatus = SourceAccess("Email", .unavailable, "Superhuman")
        notes[.email] = "Superhuman unavailable"
      }
    }
  }

  static func emailEntry(_ thread: MailThread, query: String) -> Entry {
    let date =
      Calendar.current.isDate(thread.date, equalTo: Date(), toGranularity: .year)
      ? thread.date.formatted(.dateTime.month(.abbreviated).day())
      : thread.date.formatted(.dateTime.month(.abbreviated).year())
    let detail = [thread.account, thread.sender, date].filter { !$0.isEmpty }.joined(
      separator: " · ")
    // The local index has already matched this query, including body-only hits.
    return Entry(
      thread.id, thread.subject, detail, "Open",
      URL(fileURLWithPath: "/Applications/Superhuman.app"), keywords: query, lastActive: thread.date
    )
  }

  private let files = FileLookup()
  private var fileTask: Task<Void, Never>?
  private func cancelFiles() {
    fileTask?.cancel()
    fileTask = nil
  }
  private func scheduleFiles() {
    cancelFiles()
    pending.remove(.files)
    notes[.files] = nil
    for row in groups.removeValue(forKey: .files) ?? [] {
      owners[row.id] = nil
      boosts[row.id] = nil
    }
    guard config.files else { return }
    let search = filter
    guard search.source == .files || search.source == nil, search.text.count >= 2 else { return }
    pending.insert(.files)
    let epoch = generation
    fileTask = Task {
      do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
      do {
        let rows = try await files.find(search.text)
        guard generation == epoch, !Task.isCancelled else { return }
        merge(.files, rows, "")
      } catch {
        guard generation == epoch, !Task.isCancelled else { return }
        notes[.files] = "Spotlight unavailable"
      }
      pending.remove(.files)
    }
  }

  private func rank() {
    rankedAt = Date()
    let search = filter
    results = search.find(
      in: groups, usage: boosts, weights: weights, now: rankedAt,
      actions: search.shortcuts.map(\.row))
  }
  func move(_ delta: Int) {
    let next = (results.firstIndex { $0.id == selectedID } ?? 0) + delta
    if results.indices.contains(next) { selectedID = results[next].id }
  }
  func show() {
    reloadConfig()
    query = ""
    refresh()
    panel?.present()
  }
  private func interrupt() {
    cancelFiles()
    mailTask?.cancel()
    generation += 1
    jobs.forEach { $0.cancel() }
    jobs = []
    action?.cancel()
    action = nil
    opening = false
  }
  func hide() {
    interrupt()
    panel?.orderOut(nil)
  }
  func refresh(rescan: Bool = false) {
    interrupt()
    selectedID = nil
    error = nil
    edit = nil
    preview = false
    settings = false
    signals = [:]
    routes = [:]
    groups = [:]
    owners = [:]
    destinations = [:]
    notes = [:]
    browserAccess = [:]
    if config.windows { windowsAccess = AXIsProcessTrusted() ? .granted : .needs }
    if config.chats.contains(.messages) {
      contactsAccess = .contacts(CNContactStore.authorizationStatus(for: .contacts))
    }
    messagesAccess = .checking
    beeperAccess = .checking
    closed = []
    usage.refresh()
    boosts = [:]
    pending = Set(config.sources)
    scheduleMail()
    scheduleFiles()
    if rescan { apps = [] }
    rank()
    let epoch = generation
    for source in config.sources where source != .files && source != .email {
      if let browser = source.browser,
        NSRunningApplication.runningApplications(withBundleIdentifier: browser).isEmpty
      {
        pending.remove(source)
        closed.insert(source)
        continue
      }
      jobs.append(
        Task {
          guard epoch == generation else { return }
          do {
            let (rows, note) = try await collect(source)
            guard epoch == generation else { return }
            merge(source, rows, note)
          } catch {
            guard epoch == generation else { return }
            notes[source] = (error as? LookupFailure)?.message ?? "Source unavailable."
          }
          pending.remove(source)
        })
    }
  }
  private func merge(_ source: Source, _ rows: [Entry], _ note: String) {
    groups[source] = rows
    for row in rows {
      owners[row.id] = source
      let score = usage.boost(row)
      if score > 0 { boosts[row.id] = score }
    }
    if !note.isEmpty { notes[source] = note }
    rank()
  }
  func collect(_ source: Source) async throws -> ([Entry], String) {
    switch source {
    case .files, .email: return ([], "")  // Query-dependent Spotlight work is scheduled separately.
    case .apps:
      if apps.isEmpty {
        let list = await Task.detached { catalog() }.value
        try Task.checkCancellation()
        apps = list
      }
      let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
      return (
        decorate(
          apps.map { row in
            Entry(
              row.id, row.title, row.detail, row.action, row.url, aliases: row.aliases,
              active: running.contains(row.id))
          }), ""
      )
    case .agents:
      let agents = config.agents
      let (threads, status) = try await readSource { try Threads.load(agents) }
      try Task.checkCancellation()
      return (decorate(threads), status)
    case .chats:
      var chats: [Chat] = []
      var notes: [String] = []
      if config.chats.contains(.messages) {
        let names = CNContactStore.authorizationStatus(for: .contacts)
        let local = try await readSource {
          let contacts = names == .authorized ? (try? Chat.contacts()) ?? [:] : [:]
          try Task.checkCancellation()
          return Result { try Chat.messages(names: contacts) }
        }
        try Task.checkCancellation()
        if names != .authorized { notes.append("Contacts unavailable for Messages names") }
        switch local {
        case .success(let messages):
          messagesAccess = .granted
          chats = messages
        case .failure(let failure):
          messagesAccess = failure is MessagesAccessDenied ? .needs : .unavailable
          notes.append(failure.localizedDescription)
        }
      }
      if config.chats.contains(.beeper) {
        let secret = token
        var useIndex = secret.isEmpty
        if !secret.isEmpty {
          do { chats += try await Beeper(token: secret).chats() } catch {
            notes.append("Beeper API failed")
            useIndex = true
          }
        }
        var beeperState = Availability.ready
        try Task.checkCancellation()
        if useIndex {
          do { chats += try await readSource { try Chat.beeperIndex() } } catch {
            beeperState = .unavailable
            notes.append("Beeper index unavailable")
          }
        }
        try Task.checkCancellation()
        beeperAccess = beeperState
      }
      let rows = chats.map { chat in
        let row = chat.row()
        routes[row.id] = chat.route
        switch chat.route {
        case .messages: signals[row.id] = Signal(chat.activity, history: true)
        case .beeper, .beeperLink: signals[row.id] = Signal(chat.activity, history: false)
        }
        return row
      }
      return (decorate(rows), notes.joined(separator: " · "))
    case .arc, .arcMod, .chrome, .brave, .edge, .vivaldi, .chromium, .windows:
      if source.browser != nil {
        let status = try await readSource { source.automationStatus() }
        try Task.checkCancellation()
        let state = Availability.automation(status)
        browserAccess[source] = state
        guard status == noErr else {
          throw LookupFailure("Automation · " + state.rawValue)
        }
      }
      let adapter = Destinations()
      destinations[source] = adapter
      let (rows, missed) = try await adapter.collect(source)
      return (rows, missed > 0 ? "\(missed) apps skipped" : "")
    }
  }
  func open(_ item: Entry) {
    guard !opening, !preview, !settings, edit == nil, results.contains(where: { $0.id == item.id })
    else { return }
    let isAlias = filter.alias?.id == item.id
    if isAlias && !item.url.isFileURL {
      if NSWorkspace.shared.open(item.url) {
        hide()
      } else {
        error = "Couldn’t open " + item.detail
      }
      return
    }
    let epoch = generation
    if let shortcut = Shortcut.allCases.first(where: { $0.id == item.id }) {
      opening = true
      action = Task {
        guard epoch == generation else { return }
        do {
          try await shortcut.perform(useAccessibility: config.windows)
          if epoch == generation { hide() }
        } catch {
          if epoch == generation {
            opening = false
            self.error = (error as? LookupFailure)?.message ?? "Couldn’t start that action."
          }
        }
      }
      return
    }
    guard let scope = isAlias ? .apps : owners[item.id] else { return }
    let mailLink = mailLinks[item.id]
    opening = true
    action = Task {
      do {
        guard epoch == generation else { return }
        if let route = routes[item.id] {
          switch route {
          case .messages(let address):
            guard Chat.valid(address), let url = URL(string: "sms:" + address),
              NSWorkspace.shared.open(url)
            else { throw LookupFailure("Couldn’t address Messages.") }
          case .beeperLink(let url):
            _ = try await NSWorkspace.shared.open(
              [url], withApplicationAt: item.url, configuration: .init())
          case .beeper(let id): try await Beeper(token: token).focus(id)
          }
        } else if scope == .agents && !item.id.hasPrefix("/") {
          if item.id.hasPrefix("rex:") {
            try await Rex.focus(String(item.id.dropFirst(4)))
          } else if let link = URL(string: item.id),
            ["codex", "t3code", "claude"].contains(link.scheme)
          {
            _ = try await NSWorkspace.shared.open(
              [link], withApplicationAt: item.url, configuration: .init())
          } else {
            throw LookupFailure("Invalid thread destination")
          }
        } else if scope == .email {
          guard let mailLink,
            let app = NSWorkspace.shared.urlForApplication(
              withBundleIdentifier: "com.superhuman.electron")
          else {
            throw LookupFailure("Open Superhuman and refresh email.")
          }
          _ = try await NSWorkspace.shared.open(
            [mailLink], withApplicationAt: app, configuration: .init())
        } else if scope == .files {
          guard FileManager.default.fileExists(atPath: item.url.path) else {
            throw LookupFailure("File moved or deleted. Refresh to retry.")
          }
          NSWorkspace.shared.activateFileViewerSelecting([item.url])
        } else if scope == .apps || scope == .agents {
          _ = try await NSWorkspace.shared.openApplication(at: item.url, configuration: .init())
        } else {
          guard let adapter = destinations[scope] else {
            throw LookupFailure("Refresh and select again.")
          }
          try await adapter.focus(item, source: scope)
        }
        if epoch == generation {
          if scope != .windows && !isAlias { usage.record(item) }
          hide()
        }
      } catch {
        if epoch == generation {
          opening = false
          self.error = error.localizedDescription
        }
      }
    }
  }
}
@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  func windowDidResignKey(_ notification: Notification) {
    Task { @MainActor in
      if window.isVisible && !window.isKeyWindow && !model.opening
        && !model.preview && !model.settings
      {
        model.hide()
      }
    }
  }
  let model = Model()
  var window: Palette!
  var hotKey: EventHotKeyRef?
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  @objc func toggle() {
    if window.isVisible { model.hide() } else { model.show() }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    if CommandLine.arguments.contains("--audit") {
      Task { await Audit.run() }
      return
    }
    NSApp.mainMenu = menu()
    window = Palette(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.level = .floating
    window.isMovableByWindowBackground = true
    window.hidesOnDeactivate = false
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.title = "Glide"
    window.isReleasedWhenClosed = false
    model.panel = window
    window.model = model
    window.delegate = self
    let view = NSHostingView(rootView: Panel(model: model))
    view.sizingOptions = []
    window.contentView = view
    let icon = Bundle.main.url(forResource: "Glide", withExtension: "icns")
      .flatMap { NSImage(contentsOf: $0) }
    icon?.size = NSSize(width: 21, height: 21)
    icon?.accessibilityDescription = "Glide"
    status.button?.image =
      icon ?? NSImage(systemSymbolName: "scope", accessibilityDescription: "Glide")
    status.button?.toolTip = "Glide · Search (⌃⌥G)"
    status.button?.target = self
    status.button?.action = #selector(toggle)
    var event = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var key = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr
        else { return OSStatus(eventNotHandledErr) }
        guard key.signature == 0x474c_4944, key.id == 1 else { return OSStatus(eventNotHandledErr) }
        MainActor.assumeIsolated { (NSApp.delegate as? Delegate)?.toggle() }
        return noErr
      }, 1, &event, nil, nil)
    let registered = RegisterEventHotKey(
      UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey),
      EventHotKeyID(signature: 0x474c_4944, id: 1),
      GetApplicationEventTarget(), 0, &hotKey)
    if CommandLine.arguments.contains("--request-access") {
      model.reloadConfig()
      Task { await Access.request(model.config) }
    } else if !CommandLine.arguments.contains("--background") {
      model.show()
    }
    if registered != noErr { model.error = "Shortcut busy · use the menu bar" }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    model.show()
    return false
  }
}
@main struct Glide {
  @MainActor static func main() {
    if let index = CommandLine.arguments.firstIndex(of: "--check-config") {
      ConfigFile.check(CommandLine.arguments.dropFirst(index + 1).first)
    }
    let app = NSApplication.shared
    let delegate = Delegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }
}
