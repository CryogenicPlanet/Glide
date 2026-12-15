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
    // Borderless shadows follow content alpha; recompute so they trace the rounded glass.
    hasShadow = true
    invalidateShadow()
    if pointer { orderFrontRegardless() } else { makeKeyAndOrderFront(nil) }
  }
  func resize(_ size: CGSize) {
    guard isVisible, let bounds = screen?.visibleFrame else { return }
    let x = trailing ? frame.maxX - size.width : frame.minX
    let origin = NSPoint(
      x: max(bounds.minX, min(x, bounds.maxX - size.width)),
      y: max(bounds.minY, min(frame.maxY, bounds.maxY) - size.height))
    setFrame(NSRect(origin: origin, size: size), display: true)
    invalidateShadow()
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
  static let chips: CGFloat = 56
  static let row: CGFloat = 40
  static let foot: CGFloat = 28
  /// Bezel: the gap between the glass edge and the inset wells.
  static let pad: CGFloat = 6
  /// Well padding around result rows.
  static let inset: CGFloat = 4
  static let key: CGFloat = 30
  static let gap: CGFloat = 4
  static let keys: CGFloat = 4 * key + 3 * gap + 12
  static let visibleRows = 6
  static let settings = CGSize(width: 440, height: 448)
  static let maximumHeight = max(
    settings.height,
    bar + pad * 2 + keys + chips + CGFloat(visibleRows) * row + inset * 2 + foot)
}

/// One concentric radius family. Each nested surface takes its parent's radius minus the gap
/// between them, so every corner in every state reads as the same curve.
enum Radius {
  static let shell: CGFloat = 18
  static let well: CGFloat = 12  // shell − pad
  static let row: CGFloat = 8  // well − inset
  static let control: CGFloat = 8
  static let cap: CGFloat = 5
}

func rounded(_ radius: CGFloat) -> RoundedRectangle {
  RoundedRectangle(cornerRadius: radius, style: .continuous)
}

extension Model {
  /// Result rows the list shows without scrolling. Zero while the query is empty.
  var shownRows: Int { query.isEmpty ? 0 : max(1, min(results.count, Metric.visibleRows)) }

  var size: CGSize {
    let chrome = Metric.pad * 2
    if preview { return CGSize(width: 420, height: 300) }
    if settings { return Metric.settings }
    if edit != nil { return CGSize(width: 400, height: Metric.bar + 146 + chrome) }
    let rows = shownRows
    let list = rows > 0 ? CGFloat(rows) * Metric.row + Metric.inset * 2 : 0
    let keys = pointerOnly ? Metric.keys : 0
    return CGSize(
      width: 420, height: Metric.bar + keys + Metric.chips + list + Metric.foot + chrome)
  }
}

// MARK: - Palette tokens
// Violet-black desk and warm ink after scalar.computer; per-source identity hues after chirp.wiki.
// Structure after a terminal console: a glass bezel holding darker inset screens, prompt-led input.

enum Ink {
  static let desk = Color(red: 0.110, green: 0.098, blue: 0.133)  // #1c1922
  /// Inset screen behind text. Darker than the bezel so copy holds up over bright wallpaper.
  static let well = Color(red: 0.063, green: 0.055, blue: 0.082)  // #100e15
  static let text = Color(red: 0.925, green: 0.902, blue: 0.863)  // #ece6dc
  static let soft = Color(red: 0.690, green: 0.663, blue: 0.710)  // #b0a9b5
  static let faint = Color(red: 0.605, green: 0.585, blue: 0.655)
  static let rule = Color(red: 0.200, green: 0.180, blue: 0.231)  // #332e3b
  static let signal = Color(red: 0.949, green: 0.714, blue: 0.188)  // #f2b630
  static let fault = Color(red: 1.0, green: 0.478, blue: 0.420)
  static let good = Color(red: 0.42, green: 0.80, blue: 0.58)
  /// Outer keyline: separates the glass from light backdrops.
  static let keyline = Color.black.opacity(0.55)
  /// Inner lip: separates the glass from dark backdrops.
  static let lip = Color.white.opacity(0.14)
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
    Text(text).font(.system(size: 10, weight: .semibold, design: .monospaced))
      .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 16)
      .background(.white.opacity(0.08), in: rounded(Radius.cap))
      .overlay(rounded(Radius.cap).strokeBorder(.white.opacity(0.12)))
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
      if !label.isEmpty { Text(label) }
    }
    .foregroundStyle(enabled ? Ink.soft : Ink.faint.opacity(0.6))
  }
}

/// Behind-window blur, masked to the shell's continuous corners so the blur itself is round.
/// A SwiftUI clip alone does not reach behind-window blending, which leaves square blur corners.
private struct Glass: NSViewRepresentable {
  let radius: CGFloat
  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = .hudWindow
    view.blendingMode = .behindWindow
    view.state = .active
    view.appearance = NSAppearance(named: .vibrantDark)
    view.maskImage = Self.mask(radius)
    return view
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {}

  /// Nine-slice mask. Continuous corners run about 1.53 × radius along each edge, so the caps are
  /// wide enough to keep the whole curve out of the stretched middle.
  static func mask(_ radius: CGFloat) -> NSImage {
    let cap = (radius * 1.6).rounded(.up)
    let edge = cap * 2 + 1
    let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      context.addPath(rounded(radius).path(in: rect).cgPath)
      context.setFillColor(NSColor.black.cgColor)
      context.fillPath()
      return true
    }
    image.capInsets = NSEdgeInsets(top: cap, left: cap, bottom: cap, right: cap)
    image.resizingMode = .stretch
    return image
  }
}

/// Faint registration dots behind the result list: a screen, not a sheet.
private struct DotGrid: View {
  var body: some View {
    Canvas { context, size in
      let step: CGFloat = 12
      let xs = stride(from: step / 2, to: size.width, by: step)
      let ys = stride(from: step / 2, to: size.height, by: step)
      let dots = xs.flatMap { x in
        ys.map { y in CGRect(x: x - 0.5, y: y - 0.5, width: 1, height: 1) }
      }
      context.fill(
        Path { path in dots.forEach { path.addEllipse(in: $0) } },
        with: .color(.white.opacity(0.055)))
    }
    .allowsHitTesting(false)
  }
}

/// An inset screen inside the glass bezel.
private struct Well: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var solid
  var grid = false
  func body(content: Content) -> some View {
    content
      .background {
        ZStack {
          rounded(Radius.well).fill(solid ? Ink.well : Ink.well.opacity(0.6))
          if grid && !solid { DotGrid() }
        }
      }
      .clipShape(rounded(Radius.well))
      .overlay(rounded(Radius.well).strokeBorder(.white.opacity(solid ? 0.12 : 0.075)))
  }
}

extension View {
  fileprivate func well(grid: Bool = false) -> some View { modifier(Well(grid: grid)) }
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
  @Environment(\.accessibilityReduceTransparency) private var solid
  @State private var numbers = false
  @State private var page = SettingsPage.sources
  @State private var hovered: String?
  /// Alias as it was when the editor opened, so the user sees what Save or Clear replaces.
  @State private var original = ""

  enum SettingsPage { case sources, ranking }

  var body: some View {
    VStack(spacing: 0) {
      bar.frame(height: Metric.bar).well()
      if model.preview {
        Preview(model: model).frame(
          maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
        )
        .well().padding(.top, Metric.pad)
      } else if model.settings {
        settings.padding(.top, 2)
      } else if let edit = model.edit {
        alias(edit).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .well().padding(.top, Metric.pad)
      } else {
        if model.pointerOnly { keys.frame(height: Metric.keys) }
        chips.frame(height: Metric.chips)
        if model.shownRows > 0 {
          matches.frame(height: CGFloat(model.shownRows) * Metric.row)
            .padding(.vertical, Metric.inset).well(grid: true)
        }
        footer.frame(height: Metric.foot)
        Spacer(minLength: 0)
      }
    }
    .padding(Metric.pad)
    .frame(width: model.size.width, height: model.size.height)
    .foregroundStyle(Ink.text)
    .background {
      if solid {
        Ink.desk
      } else {
        ZStack {
          Glass(radius: Radius.shell)
          Ink.desk.opacity(0.46)
        }
      }
    }
    .clipShape(rounded(Radius.shell))
    .overlay {
      // Double bezel, flat strokes only: a dark keyline for light backdrops, a lit lip for dark ones.
      rounded(Radius.shell).strokeBorder(Ink.keyline, lineWidth: 1)
      rounded(Radius.shell - 1).strokeBorder(solid ? Ink.rule : Ink.lip, lineWidth: 1).padding(1)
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
        ranking
        icon("gearshape", "Sources and access") { openSettings(.sources) }
      } else {
        mark
        TextField(
          "",
          text: $model.query,
          prompt: Text("Search everything").foregroundStyle(Ink.faint)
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
        ranking
        icon("gearshape", "Settings (⌘,)") { openSettings(.sources) }
      }
      if !model.subpage && (!model.query.isEmpty || model.pointerOnly) {
        icon("arrow.clockwise", "Refresh (⌘R)") { model.refresh(rescan: true) }
      }
      icon("xmark", "Close") { model.hide() }
    }
    .padding(.leading, 12).padding(.trailing, 6)
  }

  var ranking: some View {
    Button {
      openSettings(.ranking)
    } label: {
      Label("Ranking", systemImage: "slider.horizontal.3")
        .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.text).fixedSize()
        .padding(.horizontal, 8).frame(height: 22)
        .background(.white.opacity(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.10)))
        .clipShape(Capsule())
        .contentShape(Capsule())
    }.help("Ranking weights")
  }

  func openSettings(_ target: SettingsPage) {
    page = target
    model.preview = false
    model.edit = nil
    model.settings = true
  }

  /// Prompt glyph; takes the scope's hue while a prefix (e.g. "arc:") narrows the search.
  var mark: some View {
    Text("❯")
      .font(.system(size: 14, weight: .heavy, design: .monospaced))
      .foregroundStyle(model.filter.source == nil ? Ink.signal : hue(model.filter.source))
      .frame(width: 14)
      .accessibilityHidden(true)
  }

  func icon(_ name: String, _ help: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: name).font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(Ink.soft).frame(width: 26, height: 26).contentShape(Circle())
    }.help(help).accessibilityLabel(help)
  }

  // MARK: Filter chips

  /// Chips show the literal prefix they type, so the pointer teaches the keyboard syntax.
  var chips: some View {
    let active = model.filter.prefix
    return VStack(alignment: .leading, spacing: 5) {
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
                Text(scope.id)
                  .font(.system(size: 10.5, weight: on ? .bold : .medium, design: .monospaced))
              }
              .foregroundStyle(on ? Ink.desk : Ink.text.opacity(0.82))
              .padding(.horizontal, 7).frame(height: 22)
              .background(
                on ? AnyShapeStyle(scope.color) : AnyShapeStyle(.white.opacity(0.065)),
                in: Capsule()
              )
              .overlay(Capsule().strokeBorder(.white.opacity(on ? 0 : 0.085)))
              .clipShape(Capsule())
              .contentShape(Capsule())
            }
            .accessibilityLabel(scope.label)
            .help(
              scope.key.map { on ? "Clear the \($0): filter" : "Only \(scope.label) · type \($0):" }
                ?? "Search every source")
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 4)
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
    .padding(.top, 8).padding(.bottom, 4)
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
        .background(
          solid ? Ink.well : Ink.well.opacity(quiet ? 0.4 : 0.55), in: rounded(Radius.control)
        )
        .overlay(rounded(Radius.control).strokeBorder(.white.opacity(quiet ? 0.07 : 0.10)))
        .contentShape(rounded(Radius.control))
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
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14)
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
    return HStack(spacing: 10) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: row.url.path)).resizable()
        .frame(width: 22, height: 22)
        .overlay(alignment: .bottomTrailing) {
          Circle().fill(hue(source)).frame(width: 7, height: 7)
            .overlay(Circle().stroke(Ink.well, lineWidth: 1.5)).offset(x: 2, y: 2)
        }
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 5) {
          Text(row.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
            .lineLimit(1).truncationMode(.middle)
          if row.active && source != .files {
            HStack(spacing: 3) {
              Circle().fill(Ink.good).frame(width: 4, height: 4)
              Text("LIVE")
            }
            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
            .foregroundStyle(Ink.good)
          }
        }
        HStack(spacing: 5) {
          Text(tag.label).font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(tag.color)
            .padding(.horizontal, 5).frame(height: 14)
            .background(tag.color.opacity(0.15), in: Capsule())
          Text(row.detail).font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(selected ? Ink.text.opacity(0.75) : Ink.faint).lineLimit(1)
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
            .foregroundStyle(Ink.soft).frame(width: 22, height: 22)
            .background(.white.opacity(0.08), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.10)))
        }.help("Set an alias (⌘L when selected)")
      }
      HStack(spacing: 4) {
        Text(row.action.lowercased()).font(mono)
        if selected && !model.pointerOnly { Cap(text: "↵") }
      }.foregroundStyle(selected ? Ink.signal : Ink.faint)
    }
    .padding(.leading, 10).padding(.trailing, 8)
    .frame(height: Metric.row)
    .background {
      if selected {
        rounded(Radius.row).fill(Ink.signal.opacity(solid ? 0.22 : 0.15))
          .overlay(rounded(Radius.row).strokeBorder(Ink.signal.opacity(0.6)))
      } else if hover {
        rounded(Radius.row).fill(.white.opacity(0.06))
      }
    }
    .padding(.horizontal, Metric.inset)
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
        } else if model.pointerOnly && blocked.isEmpty && !model.loading {
          Text("Pointer mode").foregroundStyle(Ink.soft)
        }
        if model.loading && blocked.isEmpty {
          Text("Loading…").foregroundStyle(Ink.signal.opacity(0.9))
            .help(model.pending.map(\.rawValue).sorted().joined(separator: ", "))
        }
        if !blocked.isEmpty {
          Button {
            openSettings(.sources)
          } label: {
            HStack(spacing: 4) {
              Image(systemName: "lock.fill")
              Text("Needs access (\(blocked.count))").fixedSize()
            }
            .foregroundStyle(Ink.fault)
            .padding(.horizontal, 7).frame(height: 18)
            .background(Ink.fault.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(Ink.fault.opacity(0.35)))
            .clipShape(Capsule())
          }.help(blocked.map { "\($0.id): \($0.detail)" }.joined(separator: "\n"))
        } else if !model.status.isEmpty && !model.query.isEmpty {
          Text((model.filter.source == nil ? "partial: " : "") + model.status)
            .foregroundStyle(Ink.signal.opacity(0.9)).help(model.status)
        }
      }
      Spacer(minLength: 6)
      if model.pointerOnly {
        Hint(keys: ["⌃⌥G"], label: "type")
      } else {
        HStack(spacing: 8) {
          Hint(keys: ["↑", "↓"], label: "")
          Hint(keys: ["↵"], label: "open", enabled: model.selected != nil)
          Hint(keys: ["⌘L"], label: "alias", enabled: model.canEdit)
            .help(
              model.canEdit ? "Alias the selected row" : "Aliases work on apps, agents and chats")
          Hint(keys: ["esc"], label: "")
        }.fixedSize()
      }
    }
    .font(mono).lineLimit(1).truncationMode(.tail).padding(.horizontal, 10)
  }

  // MARK: Alias

  func alias(_ edit: Entry) -> some View {
    let trimmed = model.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    let tag = origin(edit)
    return VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 7) {
        Image(nsImage: NSWorkspace.shared.icon(forFile: edit.url.path)).resizable()
          .frame(width: 18, height: 18)
        Text(edit.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
          .truncationMode(.middle)
        Text(tag.label).font(.system(size: 9, weight: .bold, design: .monospaced))
          .foregroundStyle(tag.color)
          .padding(.horizontal, 5).frame(height: 14)
          .background(tag.color.opacity(0.15), in: Capsule())
      }
      HStack(spacing: 4) {
        Text("Current alias:").foregroundStyle(Ink.faint)
        Text(original.isEmpty ? "none" : original)
          .foregroundStyle(original.isEmpty ? Ink.faint : Ink.signal)
      }.font(.system(size: 11, design: .monospaced))
      HStack(spacing: 8) {
        Text("❯").font(.system(size: 13, weight: .heavy, design: .monospaced))
          .foregroundStyle(Ink.signal).accessibilityHidden(true)
        TextField(
          "", text: $model.nickname,
          prompt: Text("Type an alias, e.g. “work”").foregroundStyle(Ink.faint)
        )
        .textFieldStyle(.plain).font(.system(size: 14))
        .focused($naming).onSubmit { model.saveAlias() }
        .onAppear {
          original = model.nickname
          naming = true
        }
      }
      .padding(.horizontal, 10).frame(height: 30)
      .background(.white.opacity(0.06), in: rounded(Radius.control))
      .overlay(rounded(Radius.control).strokeBorder(Ink.signal.opacity(0.55)))
      HStack(spacing: 10) {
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
          HStack(spacing: 5) {
            Text(trimmed.isEmpty ? (original.isEmpty ? "Save" : "Save (clears)") : "Save")
            Text("↵").font(.system(size: 11, weight: .bold, design: .monospaced))
          }
          .foregroundStyle(Ink.desk).padding(.horizontal, 12).frame(height: 26)
          .background(Ink.signal.opacity(trimmed == original ? 0.45 : 1), in: Capsule())
        }.disabled(trimmed == original)
      }.font(.system(size: 11.5, weight: .semibold))
    }.padding(12)
  }

  // MARK: Settings

  var settings: some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        tab("Sources", .sources, "1")
        tab("Ranking", .ranking, "2")
        Spacer()
      }.padding(.horizontal, 4).frame(height: 36)
      Group {
        switch page {
        case .sources: sources
        case .ranking: Ranking(model: model).padding(.top, 10)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .well()
    }
  }

  func tab(_ title: String, _ target: SettingsPage, _ shortcut: Character) -> some View {
    let on = page == target
    return Button {
      page = target
    } label: {
      HStack(spacing: 5) {
        Text(title).font(.system(size: 12, weight: on ? .semibold : .medium))
        if !model.pointerOnly { Cap(text: "⌘\(shortcut)").opacity(0.75) }
      }
      .foregroundStyle(on ? Ink.desk : Ink.soft)
      .padding(.horizontal, 10).frame(height: 26)
      .background(on ? AnyShapeStyle(Ink.text) : AnyShapeStyle(.white.opacity(0.05)), in: Capsule())
      .overlay(Capsule().strokeBorder(.white.opacity(on ? 0 : 0.08)))
      .clipShape(Capsule())
      .contentShape(Capsule())
    }
    .keyboardShortcut(KeyEquivalent(shortcut), modifiers: .command)
  }

  func heading(_ text: String) -> some View {
    Text(text).font(.system(size: 9.5, weight: .bold, design: .monospaced))
      .foregroundStyle(Ink.faint)
  }

  var sources: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        heading("ACCESS")
        VStack(spacing: 3) {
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
                    .foregroundStyle(Ink.desk).padding(.horizontal, 9).frame(height: 20)
                    .background(Ink.signal, in: Capsule())
                }.help("Open System Settings for \(row.detail)")
              }
              Text(row.state.rawValue).font(mono).foregroundStyle(tone(row.state))
                .frame(width: 86, alignment: .trailing)
            }
            .padding(.horizontal, 9).frame(height: 28)
            .background(.white.opacity(0.04), in: rounded(Radius.row))
          }
        }
        let notes = Source.allCases.compactMap { source in model.notes[source].map { (source, $0) }
        }
        if !notes.isEmpty {
          heading("NOTES")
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
          .textFieldStyle(.plain).padding(.horizontal, 9).frame(height: 28)
          .background(.white.opacity(0.06), in: rounded(Radius.control))
          .overlay(rounded(Radius.control).strokeBorder(.white.opacity(0.08)))
        Button {
          model.refresh()
          model.settings = true
        } label: {
          HStack(spacing: 4) {
            Image(systemName: "arrow.clockwise")
            Text("Recheck sources")
          }
          .foregroundStyle(Ink.signal)
          .padding(.horizontal, 10).frame(height: 24)
          .background(Ink.signal.opacity(0.12), in: Capsule())
          .overlay(Capsule().strokeBorder(Ink.signal.opacity(0.35)))
          .clipShape(Capsule())
        }
      }.font(.system(size: 12)).padding(12)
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
