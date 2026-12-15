import Contacts
import Search
import SwiftUI

final class Palette: NSPanel {
  weak var model: Model?
  private var keyboard = false
  /// Anchored edge. The panel opens on the cursor's half of the active screen and grows away from that edge.
  private var trailing = false
  override var canBecomeKey: Bool { keyboard }
  override var canBecomeMain: Bool { false }

  func present(pointer: Bool) {
    guard let model else { return }
    // Pointer → keyboard while visible keeps the panel where it is, so the eye does not have to chase it.
    if isVisible && keyboard == false && !pointer {
      keyboard = true
      makeKeyAndOrderFront(nil)
      return
    }
    orderOut(nil)
    keyboard = !pointer
    let cursor = NSEvent.mouseLocation
    guard
      let frame = (NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main)?
        .visibleFrame
    else { return }
    trailing = cursor.x > frame.midX
    let size = model.size
    let inset: CGFloat = 20
    let top = min(frame.maxY - inset, max(frame.minY + Metric.maximumHeight, cursor.y + 48))
    let x = trailing ? frame.maxX - size.width - inset : frame.minX + inset
    setFrame(
      NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    if pointer { orderFrontRegardless() } else { makeKeyAndOrderFront(nil) }
  }
  func resize(_ size: CGSize) {
    guard isVisible, let bounds = screen?.visibleFrame else { return }
    let x = trailing ? frame.maxX - size.width : frame.minX
    let origin = NSPoint(
      x: max(bounds.minX, min(x, bounds.maxX - size.width)),
      y: max(bounds.minY, min(frame.maxY, bounds.maxY) - size.height))
    setFrame(NSRect(origin: origin, size: size), display: true)
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard keyboard, let model,
      event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
    else { return super.performKeyEquivalent(with: event) }
    switch event.charactersIgnoringModifiers {
    case "l": model.editAlias()
    case "r": model.refresh(rescan: true)
    case "i":
      model.settings = false
      model.edit = nil
      model.preview.toggle()
    case "q": NSApp.terminate(nil)
    case ",":
      model.preview = false
      model.edit = nil
      model.settings.toggle()
    default: return super.performKeyEquivalent(with: event)
    }
    return true
  }
  override func sendEvent(_ event: NSEvent) {
    if keyboard && event.type == .keyDown && event.keyCode == 53
      && (firstResponder as? NSTextView)?.hasMarkedText() != true
    {
      model?.escape()
      return
    }
    super.sendEvent(event)
  }
  override func cancelOperation(_ sender: Any?) { model?.escape() }
}

extension Model {
  /// Esc steps back one level: alias or settings → search, search → closed.
  func escape() {
    if edit != nil {
      edit = nil
    } else if settings || preview {
      settings = false
      preview = false
    } else {
      hide()
    }
  }
  var subpage: Bool { preview || settings || edit != nil }
}

// MARK: - Geometry

private enum Metric {
  static let bar: CGFloat = 40
  static let chips: CGFloat = 54
  static let row: CGFloat = 40
  static let foot: CGFloat = 26
  static let pad: CGFloat = 4
  static let key: CGFloat = 30
  static let gap: CGFloat = 4
  static let keys: CGFloat = 4 * key + 3 * gap + 10
  static let radius: CGFloat = 12
  static let visibleRows = 6
  static let settings = CGSize(width: 440, height: 440)
  static let maximumHeight = max(
    settings.height, bar + pad * 2 + keys + chips + CGFloat(visibleRows) * row + foot + 12)
}

extension Model {
  var size: CGSize {
    let chrome = Metric.pad * 2
    if preview { return CGSize(width: 420, height: 300) }
    if settings { return Metric.settings }
    if edit != nil { return CGSize(width: 400, height: Metric.bar + 132 + chrome) }
    let rows = query.isEmpty ? 0 : max(1, min(results.count, Metric.visibleRows))
    let keys = pointerOnly ? Metric.keys : 0
    return CGSize(
      width: 420,
      height: Metric.bar + keys + Metric.chips + CGFloat(rows) * Metric.row + Metric.foot + chrome
        + (rows > 0 ? 1 : 0))
  }
}

// MARK: - Palette tokens
// Violet-black desk and warm ink after scalar.computer; per-source identity hues after chirp.wiki.

enum Ink {
  static let desk = Color(red: 0.110, green: 0.098, blue: 0.133)  // #1c1922
  static let text = Color(red: 0.925, green: 0.902, blue: 0.863)  // #ece6dc
  static let soft = Color(red: 0.647, green: 0.620, blue: 0.667)  // #a59eaa
  static let faint = Color(red: 0.605, green: 0.585, blue: 0.655)
  static let rule = Color(red: 0.200, green: 0.180, blue: 0.231)  // #332e3b
  static let signal = Color(red: 0.949, green: 0.714, blue: 0.188)  // #f2b630
  static let fault = Color(red: 1.0, green: 0.478, blue: 0.420)
  static let good = Color(red: 0.42, green: 0.80, blue: 0.58)
}

/// Shared accent used by other views (Preview).
let blue = Ink.signal

func hue(_ source: Source?) -> Color {
  switch source {
  case .apps: Ink.text
  case .files: Color(red: 0.80, green: 0.76, blue: 0.70)
  case .arc: Color(red: 0.93, green: 0.47, blue: 0.62)
  case .chrome: Color(red: 0.56, green: 0.74, blue: 0.98)
  case .windows: Color(red: 0.42, green: 0.80, blue: 0.58)
  case .agents: Color(red: 0.71, green: 0.62, blue: 0.95)
  case .chats: Color(red: 0.98, green: 0.86, blue: 0.42)
  case nil: Ink.faint
  }
}

func tone(_ state: Availability) -> Color {
  switch state {
  case .granted, .ready: Ink.good
  case .needs: Ink.fault
  case .checking: Ink.soft
  case .partial, .unknown: Ink.signal
  case .closed, .unavailable, .restricted: Ink.faint
  }
}

let mono = Font.system(size: 10.5, weight: .medium, design: .monospaced)

/// A keycap glyph for shortcut hints.
struct Cap: View {
  let text: String
  var body: some View {
    Text(text).font(.system(size: 10, weight: .semibold, design: .rounded))
      .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 15)
      .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
      .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.10)))
  }
}

/// Keycaps followed by a label, e.g. ⌘L alias.
struct Hint: View {
  let keys: [String]
  let label: String
  var enabled = true
  var body: some View {
    HStack(spacing: 3) {
      ForEach(keys, id: \.self) { Cap(text: $0) }
      Text(label)
    }
    .foregroundStyle(enabled ? Ink.soft : Ink.faint.opacity(0.6))
  }
}

private struct Glass: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = .hudWindow
    view.blendingMode = .behindWindow
    view.state = .active
    return view
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Corner ticks: the annotation reticle that frames the panel.
private struct Reticle: Shape {
  func path(in rect: CGRect) -> Path {
    let arm: CGFloat = 7
    let r = rect.insetBy(dx: 3.5, dy: 3.5)
    var path = Path()
    for (x, dx) in [(r.minX, arm), (r.maxX, -arm)] {
      for (y, dy) in [(r.minY, arm), (r.maxY, -arm)] {
        path.move(to: CGPoint(x: x + dx, y: y))
        path.addLine(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: x, y: y + dy))
      }
    }
    return path
  }
}

// MARK: - Filters

/// A clickable scope. `key` is the prefix the query parser understands; nil clears the scope.
private struct Scope: Identifiable {
  let key: String?
  let label: String
  let color: Color
  var id: String { key ?? "all" }
  static let all: [Scope] =
    [Scope(key: nil, label: "All", color: Ink.text)]
    + Source.allCases.map {
      Scope(key: $0.rawValue.lowercased(), label: $0.rawValue, color: hue($0))
    }
    + [("codex", "Codex"), ("claude", "Claude"), ("t3", "T3"), ("rex", "Rex"), ("neon", "Neon")].map
  { Scope(key: $0.0, label: $0.1, color: hue(.agents)) }
}

// MARK: - Panel

struct Panel: View {
  @ObservedObject var model: Model
  @FocusState var focus: Bool
  @FocusState var naming: Bool
  @State private var numbers = false
  @State private var page = SettingsPage.sources
  @State private var hovered: String?
  /// Alias as it was when the editor opened, so the user sees what Save or Clear replaces.
  @State private var original = ""

  enum SettingsPage { case sources, ranking }

  var body: some View {
    VStack(spacing: 0) {
      bar.frame(height: Metric.bar)
      if model.preview {
        rule
        Preview(model: model)
      } else if model.settings {
        rule
        settings
      } else if let edit = model.edit {
        rule
        alias(edit)
      } else {
        if model.pointerOnly { keys.frame(height: Metric.keys) }
        chips.frame(height: Metric.chips)
        if !model.query.isEmpty {
          rule
          matches
        }
        footer.frame(height: Metric.foot)
      }
      Spacer(minLength: 0)
    }
    .padding(Metric.pad)
    .frame(width: model.size.width, height: model.size.height)
    .foregroundStyle(Ink.text)
    .background {
      ZStack {
        Glass()
        Ink.desk.opacity(0.72)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: Metric.radius, style: .continuous))
    .overlay {
      // Gloss: a bright hairline on the upper lip over a dim outer edge. Flat strokes, no gradients.
      RoundedRectangle(cornerRadius: Metric.radius, style: .continuous)
        .strokeBorder(.white.opacity(0.10))
      VStack {
        Color.white.opacity(0.22).frame(height: 0.5).padding(.horizontal, Metric.radius)
        Spacer()
      }.padding(.top, 1).allowsHitTesting(false)
      Reticle().stroke(Ink.signal.opacity(0.55), lineWidth: 1).allowsHitTesting(false)
    }
    .buttonStyle(.plain).environment(\.colorScheme, .dark).tint(Ink.signal)
    .onChange(of: model.size) { _, size in model.panel?.resize(size) }
    .onChange(of: model.generation) {
      focus = !model.pointerOnly
      numbers = false
      hovered = nil
    }
    .onChange(of: model.pointerOnly) { _, pointer in if !pointer { focus = true } }
    // Leaving a subpage returns the caret to the search field.
    .onChange(of: model.subpage) { _, open in if !open && !model.pointerOnly { focus = true } }
  }

  var rule: some View { Ink.rule.frame(height: 1).padding(.horizontal, 6) }

  // MARK: Bar

  var bar: some View {
    HStack(spacing: 8) {
      if model.subpage {
        icon("chevron.left", "Back to search (Esc)") { model.escape() }
        Text(model.preview ? "Model preview" : model.settings ? "Settings" : "Alias")
          .font(.system(size: 13, weight: .semibold))
        Spacer()
        if !model.pointerOnly { Hint(keys: ["esc"], label: "back").font(mono) }
      } else if model.pointerOnly {
        mark
        Text(model.query.isEmpty ? "Tap letters to search" : model.query)
          .font(.system(size: 15))
          .foregroundStyle(model.query.isEmpty ? Ink.faint : Ink.text)
          .lineLimit(1).truncationMode(.head)
        Spacer(minLength: 4)
        if model.loading { ProgressView().controlSize(.mini).help("Still searching sources") }
        icon("keyboard", "Type with the keyboard (⌃⌥G)") { model.useKeyboard() }
        Button {
          openSettings(.ranking)
        } label: {
          Label("Ranking", systemImage: "slider.horizontal.3")
            .font(.system(size: 11.5, weight: .medium)).foregroundStyle(Ink.text).fixedSize()
        }
        icon("gearshape", "Sources and access") { openSettings(.sources) }
      } else {
        mark
        TextField(
          "",
          text: $model.query,
          prompt: Text("Search apps, tabs, chats, agents").foregroundStyle(Ink.faint)
        )
        .textFieldStyle(.plain).font(.system(size: 15)).focused($focus)
        .disabled(model.edit != nil || model.opening)
        .onAppear { focus = true }
        .onSubmit { if let selected = model.selected { model.open(selected) } }
        .onKeyPress(.downArrow) {
          model.move(1)
          return .handled
        }
        .onKeyPress(.upArrow) {
          model.move(-1)
          return .handled
        }
        if model.loading { ProgressView().controlSize(.mini).help("Still searching sources") }
        Button {
          openSettings(.ranking)
        } label: {
          Label("Ranking", systemImage: "slider.horizontal.3")
            .font(.system(size: 11.5, weight: .medium)).foregroundStyle(Ink.text).fixedSize()
        }
        icon("gearshape", "Settings (⌘,)") { openSettings(.sources) }
      }
      if !model.subpage && (!model.query.isEmpty || model.pointerOnly) {
        icon("arrow.clockwise", "Refresh (⌘R)") { model.refresh(rescan: true) }
      }
      icon("xmark", "Close") { model.hide() }
    }
    .padding(.horizontal, 10)
  }

  func openSettings(_ target: SettingsPage) {
    page = target
    model.preview = false
    model.edit = nil
    model.settings = true
  }

  /// Reticle glyph; lit in the scope's hue while a prefix (e.g. "arc:") narrows the search.
  var mark: some View {
    Image(systemName: "scope")
      .font(.system(size: 13, weight: .semibold))
      .foregroundStyle(model.filter.source == nil ? Ink.soft : hue(model.filter.source))
      .frame(width: 18)
  }

  func icon(_ name: String, _ help: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: name).font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(Ink.soft).frame(width: 24, height: 24).contentShape(Rectangle())
    }.help(help).accessibilityLabel(help)
  }

  // MARK: Filter chips

  var chips: some View {
    let active = model.filter.prefix
    return VStack(alignment: .leading, spacing: 4) {
      ForEach(
        [
          ["all", "apps", "chats", "windows", "arc", "chrome", "files"],
          ["agents", "t3", "codex", "claude", "rex", "neon"],
        ], id: \.self
      ) { keys in
        HStack(spacing: 4) {
          ForEach(keys.compactMap { key in Scope.all.first { $0.id == key } }) { scope in
            let on = scope.key == active
            Button {
              model.query = model.filter.applying(on ? nil : scope.key)
              if !model.pointerOnly { focus = true }
            } label: {
              HStack(spacing: 4) {
                if scope.key != nil {
                  Circle().fill(on ? Ink.desk : scope.color).frame(width: 5, height: 5)
                }
                Text(scope.label).font(.system(size: 11, weight: on ? .semibold : .medium))
              }
              .foregroundStyle(on ? Ink.desk : Ink.soft)
              .padding(.horizontal, 6).frame(height: 22)
              .background(
                on ? AnyShapeStyle(scope.color) : AnyShapeStyle(.white.opacity(0.06)),
                in: Capsule()
              )
              .contentShape(Capsule())
            }
            .help(
              scope.key.map { on ? "Clear the \($0): filter" : "Only \(scope.label) · type \($0):" }
                ?? "Search every source")
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 8)
      }
    }
    .disabled(model.opening)
  }

  // MARK: Pointer keys

  /// Fixed rows with fixed widths: switching to digits never moves a key under the pointer.
  var keys: some View {
    let lines =
      numbers
      ? ["1234567890", "-./:@#_+?", "&=,!()'\"*"] : ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    return VStack(spacing: Metric.gap) {
      ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
        HStack(spacing: Metric.gap) {
          ForEach(Array(line.enumerated()), id: \.offset) { _, ch in
            key(String(ch), width: 34) { model.query.append(ch) }
          }
        }.frame(maxWidth: .infinity)
      }
      HStack(spacing: Metric.gap) {
        key(numbers ? "abc" : "123", width: 50, quiet: true) { numbers.toggle() }
        key(":", width: 34) { model.query += ":" }
        key("space", width: 142, quiet: true) { model.query += " " }
        key("⌫", width: 56, quiet: true) {
          if !model.query.isEmpty { model.query.removeLast() }
        }
        key("clear", width: 64, quiet: true) { model.query = "" }
      }.frame(maxWidth: .infinity)
    }
    .padding(.vertical, 5)
    .disabled(model.opening)
  }

  func key(_ text: String, width: CGFloat, quiet: Bool = false, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Text(text)
        .font(.system(size: quiet ? 11 : 14, weight: .medium, design: .monospaced))
        .foregroundStyle(quiet ? Ink.soft : Ink.text)
        .frame(width: width, height: Metric.key)
        .background(.white.opacity(quiet ? 0.045 : 0.075), in: RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .top) {
          // Key gloss: a single lit top edge.
          Color.white.opacity(0.10).frame(height: 0.5).padding(.horizontal, 5)
        }
        .contentShape(Rectangle())
    }
  }

  // MARK: Results

  @ViewBuilder var matches: some View {
    if model.results.isEmpty {
      HStack(spacing: 6) {
        if model.loading { ProgressView().controlSize(.mini) }
        Text(
          model.loading
            ? "Searching \(model.pending.map(\.rawValue).sorted().joined(separator: ", "))…"
            : "Nothing matches “\(model.filter.text)”"
        )
        .lineLimit(1)
      }
      .font(.system(size: 12)).foregroundStyle(Ink.soft)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
      .frame(height: Metric.row)
    } else {
      let current = model.selected?.id
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(model.results) { row in
              Button {
                model.open(row)
              } label: {
                line(row, row.id == current)
              }
              .id(row.id)
              .help(model.explanation(for: row))
              .onHover { inside in
                if inside { hovered = row.id } else if hovered == row.id { hovered = nil }
              }
            }
          }
        }
        .scrollIndicators(.hidden)
        .onChange(of: model.selected?.id) { _, id in if let id { proxy.scrollTo(id) } }
        .onChange(of: model.results.count) {
          if let id = model.selectedID { proxy.scrollTo(id) }
        }
        .onChange(of: model.query) {
          if let first = model.results.first { proxy.scrollTo(first.id, anchor: .top) }
        }
      }
    }
  }

  /// Plain-language origin of a row: which source produced it and, for agents, which tool.
  func origin(_ row: Entry) -> (label: String, color: Color) {
    if row.id.hasPrefix("action:") { return ("NEW", Ink.signal) }
    if row.id == "chirp" { return ("LINK", Ink.signal) }
    let source = model.source(of: row)
    let base = source?.rawValue.uppercased() ?? "RESULT"
    let tool = row.isNeon ? "NEON" : row.tool?.rawValue.uppercased()
    let label = tool.map { source == .agents ? $0 : base + "·" + $0 } ?? base
    return (label, hue(source))
  }

  func editable(_ row: Entry) -> Bool {
    let source = model.source(of: row)
    return source == .apps || source == .agents || source == .chats
  }

  func line(_ row: Entry, _ selected: Bool) -> some View {
    let source = model.source(of: row)
    let tag = origin(row)
    let hover = hovered == row.id
    return HStack(spacing: 9) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: row.url.path)).resizable()
        .frame(width: 20, height: 20)
        .overlay(alignment: .bottomTrailing) {
          Circle().fill(hue(source)).frame(width: 6, height: 6)
            .overlay(Circle().stroke(Ink.desk, lineWidth: 1)).offset(x: 2, y: 2)
        }
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 5) {
          Text(row.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
            .lineLimit(1).truncationMode(.middle)
          if row.active && source != .files {
            Text("LIVE").font(.system(size: 8.5, weight: .bold, design: .monospaced))
              .foregroundStyle(Ink.good)
          }
        }
        HStack(spacing: 5) {
          Text(tag.label).font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(tag.color)
            .padding(.horizontal, 4).frame(height: 13)
            .background(tag.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
          Text(row.detail).font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(selected ? Ink.text.opacity(0.72) : Ink.faint).lineLimit(1)
            .truncationMode(.middle)
        }
      }
      Spacer(minLength: 4)
      if hover && editable(row) {
        Button {
          if model.pointerOnly { model.useKeyboard() }
          model.selectedID = row.id
          model.editAlias()
        } label: {
          Image(systemName: "pencil").font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Ink.soft).frame(width: 20, height: 20)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
        }.help("Set an alias (⌘L when selected)")
      }
      HStack(spacing: 4) {
        Text(row.action.lowercased()).font(mono)
        if selected && !model.pointerOnly { Cap(text: "↵") }
      }.foregroundStyle(selected ? Ink.signal : Ink.faint)
    }
    .padding(.leading, 12).padding(.trailing, 10)
    .frame(height: Metric.row)
    .background {
      if selected {
        RoundedRectangle(cornerRadius: 7).fill(Ink.signal.opacity(0.14))
          .overlay(alignment: .leading) {
            Capsule().fill(Ink.signal).frame(width: 2.5, height: 20).padding(.leading, 3)
          }
      } else if hover {
        RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.045))
      }
    }
    .contentShape(Rectangle())
  }

  // MARK: Footer

  var footer: some View {
    let blocked = model.accessRows.filter { $0.state == .needs }
    return HStack(spacing: 10) {
      if let error = model.error {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.fault)
        Text(error).foregroundStyle(Ink.fault).help(error)
      } else if model.opening {
        ProgressView().controlSize(.mini)
        Text("Opening \(model.selected?.title ?? "")…").foregroundStyle(Ink.signal)
      } else {
        if !model.query.isEmpty && blocked.isEmpty && !model.loading {
          Text(model.results.count == 1 ? "1 result" : "\(model.results.count) results")
            .foregroundStyle(Ink.soft)
        } else if model.pointerOnly {
          Text("Pointer mode").foregroundStyle(Ink.soft)
        }
        if model.loading {
          Text("Loading…").foregroundStyle(Ink.signal.opacity(0.85))
            .help(model.pending.map(\.rawValue).sorted().joined(separator: ", "))
        }
        if !blocked.isEmpty {
          Button {
            openSettings(.sources)
          } label: {
            HStack(spacing: 3) {
              Image(systemName: "lock.fill")
              Text("Needs access (\(blocked.count))").fixedSize()
            }.foregroundStyle(Ink.fault)
          }.help(blocked.map { "\($0.id): \($0.detail)" }.joined(separator: "\n"))
        } else if !model.status.isEmpty && !model.query.isEmpty {
          Text((model.filter.source == nil ? "partial: " : "") + model.status)
            .foregroundStyle(Ink.signal.opacity(0.85)).help(model.status)
        }
      }
      Spacer(minLength: 6)
      if model.pointerOnly {
        Hint(keys: ["⌃⌥G"], label: "type")
      } else {
        Hint(keys: ["↑", "↓"], label: "")
        Hint(keys: ["↵"], label: "open", enabled: model.selected != nil)
        Hint(keys: ["⌘L"], label: "alias", enabled: model.canEdit)
          .help(model.canEdit ? "Alias the selected row" : "Aliases work on apps, agents and chats")
        Hint(keys: ["esc"], label: "")
      }
    }
    .font(mono).lineLimit(1).truncationMode(.tail).padding(.horizontal, 12)
  }

  // MARK: Alias

  func alias(_ edit: Entry) -> some View {
    let trimmed = model.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Image(nsImage: NSWorkspace.shared.icon(forFile: edit.url.path)).resizable()
          .frame(width: 16, height: 16)
        Text(edit.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
          .truncationMode(.middle)
        Text(origin(edit).label).font(.system(size: 9, weight: .bold, design: .monospaced))
          .foregroundStyle(origin(edit).color)
      }
      HStack(spacing: 4) {
        Text("Current alias:").foregroundStyle(Ink.faint)
        Text(original.isEmpty ? "none" : original)
          .foregroundStyle(original.isEmpty ? Ink.faint : Ink.signal)
      }.font(.system(size: 11))
      TextField(
        "", text: $model.nickname,
        prompt: Text("Type an alias, e.g. “work”").foregroundStyle(Ink.faint)
      )
      .textFieldStyle(.plain).font(.system(size: 14))
      .padding(.horizontal, 8).frame(height: 28)
      .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.signal.opacity(0.5)))
      .focused($naming).onSubmit { model.saveAlias() }
      .onAppear {
        original = model.nickname
        naming = true
      }
      HStack(spacing: 8) {
        Button {
          model.edit = nil
        } label: {
          Hint(keys: ["esc"], label: "Cancel")
        }
        Button {
          model.nickname = ""
          model.saveAlias()
        } label: {
          Text("Clear alias").foregroundStyle(original.isEmpty ? Ink.faint : Ink.fault)
        }.disabled(original.isEmpty).help("Remove the alias from this row")
        Spacer()
        Button {
          model.saveAlias()
        } label: {
          HStack(spacing: 4) {
            Text(trimmed.isEmpty ? (original.isEmpty ? "Save" : "Save (clears)") : "Save")
            Cap(text: "↵")
          }
          .foregroundStyle(Ink.desk).padding(.horizontal, 10).frame(height: 24)
          .background(Ink.signal, in: RoundedRectangle(cornerRadius: 6))
        }.disabled(trimmed == original)
      }.font(.system(size: 11.5, weight: .medium))
    }.padding(.horizontal, 12).padding(.top, 8)
  }

  // MARK: Settings

  var settings: some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        tab("Sources", .sources, "1")
        tab("Ranking", .ranking, "2")
        Spacer()
      }.padding(.horizontal, 10).padding(.vertical, 6)
      switch page {
      case .sources: sources
      case .ranking: Ranking(model: model)
      }
    }
  }

  func tab(_ title: String, _ target: SettingsPage, _ shortcut: Character) -> some View {
    let on = page == target
    return Button {
      page = target
    } label: {
      HStack(spacing: 5) {
        Text(title).font(.system(size: 12, weight: on ? .semibold : .medium))
        if !model.pointerOnly { Cap(text: "⌘\(shortcut)").opacity(0.7) }
      }
      .foregroundStyle(on ? Ink.text : Ink.soft)
      .padding(.horizontal, 9).frame(height: 24)
      .background(on ? AnyShapeStyle(.white.opacity(0.10)) : AnyShapeStyle(.clear), in: Capsule())
      .contentShape(Capsule())
    }
    .keyboardShortcut(KeyEquivalent(shortcut), modifiers: .command)
  }

  var sources: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        Text("ACCESS").font(.system(size: 9.5, weight: .bold, design: .monospaced))
          .foregroundStyle(Ink.faint)
        VStack(spacing: 2) {
          ForEach(model.accessRows) { row in
            HStack(spacing: 8) {
              Circle().fill(tone(row.state)).frame(width: 7, height: 7)
              Text(row.id).font(.system(size: 12, weight: .medium))
                .frame(width: 74, alignment: .leading)
              Text(row.detail).font(.system(size: 11)).foregroundStyle(Ink.faint)
              Spacer(minLength: 4)
              if row.state == .needs, let fix = fix(row.id) {
                Button(action: fix) {
                  Text("Grant…").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Ink.desk).padding(.horizontal, 8).frame(height: 20)
                    .background(Ink.signal, in: RoundedRectangle(cornerRadius: 5))
                }.help("Open System Settings for \(row.detail)")
              }
              Text(row.state.rawValue).font(mono).foregroundStyle(tone(row.state))
                .frame(width: 86, alignment: .trailing)
            }
            .padding(.horizontal, 8).frame(height: 26)
            .background(.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 6))
          }
        }
        let notes = Source.allCases.compactMap { source in model.notes[source].map { (source, $0) }
        }
        if !notes.isEmpty {
          Text("NOTES").font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(Ink.faint)
          VStack(alignment: .leading, spacing: 4) {
            ForEach(notes, id: \.0) { source, note in
              HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(hue(source)).frame(width: 6, height: 6)
                Text(source.rawValue).font(.system(size: 12, weight: .medium))
                  .frame(width: 62, alignment: .leading)
                Text(note).font(.system(size: 11)).foregroundStyle(Ink.soft)
                  .fixedSize(horizontal: false, vertical: true)
              }
            }
          }
        }
        Ink.rule.frame(height: 1)
        SecureField("Beeper Desktop API token, this session only", text: $model.token)
          .textFieldStyle(.plain).padding(.horizontal, 8).frame(height: 26)
          .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
        Button {
          model.refresh()
          model.settings = true
        } label: {
          HStack(spacing: 4) {
            Image(systemName: "arrow.clockwise")
            Text("Recheck sources")
          }.foregroundStyle(Ink.signal)
        }
      }.font(.system(size: 12)).padding(.horizontal, 12).padding(.bottom, 10)
    }.scrollIndicators(.hidden)
  }

  func fix(_ id: String) -> (() -> Void)? {
    switch id {
    case "Windows": return { Access.accessibility() }
    case "Messages": return { Access.settings("AllFiles") }
    case "Arc", "Chrome":
      guard let source = Source(rawValue: id) else { return nil }
      return {
        let epoch = model.generation
        Task {
          let status = await Task.detached { source.automationStatus(request: true) }.value
          guard epoch == model.generation, model.settings else { return }
          if status == -1743 {
            Access.settings("Automation")
          } else {
            model.refresh()
            model.settings = true
          }
        }
      }
    case "Contacts":
      return {
        Task {
          if CNContactStore.authorizationStatus(for: .contacts) == .denied {
            Access.settings("Contacts")
            return
          }
          _ = try? await CNContactStore().requestAccess(for: .contacts)
          model.refresh()
          model.settings = true
        }
      }
    default: return nil
    }
  }
}
