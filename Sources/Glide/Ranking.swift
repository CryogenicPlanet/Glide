import Search
import SwiftUI

/// No-code ranking editor. Every change applies immediately; the live preview shows the effect.
struct Ranking: View {
  @ObservedObject var model: Model
  /// Last change, shown as confirmation. Cleared by a scoped task keyed on `stamp`.
  @State private var feedback: String?
  @State private var stamp = 0

  private static let factors: [(String, String, WritableKeyPath<RankingWeights, Int>)] = [
    ("Recency", "Recently active threads and chats", \.recency),
    ("Usage", "Results you open often", \.usage),
    (
      "Activity", "Focused provider windows, running sessions and apps, and two-way chat activity",
      \.activity
    ),
  ]

  var changed: Int {
    model.config.sources.filter { model.weights[$0] != 0 }.count
      + Self.factors.filter { model.weights[keyPath: $0.2] != 100 }.count
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      header.padding(.horizontal, 12)
      if let selected = model.selected {
        VStack(alignment: .leading, spacing: 3) {
          Text(
            "#\((model.results.firstIndex { $0.id == selected.id } ?? 0) + 1)  " + selected.title
          )
          .font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
          Text(model.explanation(for: selected)).font(mono).foregroundStyle(Ink.soft)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
        .background(Ink.signal.opacity(0.10), in: rounded(Radius.row))
        .overlay(rounded(Radius.row).strokeBorder(Ink.signal.opacity(0.35))).padding(
          .horizontal, 12)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          section("SOURCE BOOST", "Points per source · exact aliases stay first")
          VStack(spacing: 2) {
            ForEach(model.config.sources, id: \.self) { source in
              slider(
                label: source.rawValue, color: hue(source), range: -300...300, step: 10,
                neutral: 0, value: model.weights[source], format: Self.points
              ) { model.weights[source] = $0 }
            }
          }
          section("SIGNALS", "How much each signal counts · 100% is normal")
          VStack(spacing: 2) {
            ForEach(Self.factors, id: \.0) { name, help, path in
              slider(
                label: name, color: Ink.signal, range: 0...200, step: 10, neutral: 100,
                value: model.weights[keyPath: path], format: { "\($0)%" }
              ) { model.weights[keyPath: path] = $0 }
              .help(help)
            }
          }
          preview
        }
        .font(.system(size: 12)).padding(.horizontal, 12).padding(.bottom, 12)
      }
      .scrollIndicators(.visible)
    }
    .task(id: stamp) {
      guard feedback != nil else { return }
      do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
      feedback = nil
    }
  }

  // MARK: Parts

  var header: some View {
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Nudge what rises to the top.").font(.system(size: 12, weight: .medium))
        Text(
          feedback
            ?? (changed == 0
              ? "All defaults" : "\(changed) setting\(changed == 1 ? "" : "s") changed")
        )
        .font(mono).foregroundStyle(feedback == nil ? Ink.faint : Ink.good)
        .animation(.easeOut(duration: 0.15), value: feedback)
      }
      Spacer()
      Button {
        model.resetWeights()
        note("Defaults restored")
      } label: {
        HStack(spacing: 4) {
          Image(systemName: "arrow.uturn.backward")
          Text("Reset all")
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(changed == 0 ? Ink.faint : Ink.desk)
        .padding(.horizontal, 9).frame(height: 24)
        .background(
          changed == 0 ? AnyShapeStyle(.white.opacity(0.06)) : AnyShapeStyle(Ink.signal),
          in: Capsule())
      }
      .disabled(changed == 0).help("Restore every ranking setting to its default")
    }
  }

  func section(_ title: String, _ subtitle: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(title).font(.system(size: 9.5, weight: .bold, design: .monospaced))
        .foregroundStyle(Ink.faint)
      Text(subtitle).font(.system(size: 10.5)).foregroundStyle(Ink.faint)
    }
  }

  static func points(_ value: Int) -> String {
    value > 0 ? "+\(value)" : value < 0 ? "−\(-value)" : "0"
  }

  func slider(
    label: String, color: Color, range: ClosedRange<Int>, step: Int, neutral: Int, value: Int,
    format: @escaping (Int) -> String, set: @escaping (Int) -> Void
  ) -> some View {
    let clamp = { (v: Int) in min(range.upperBound, max(range.lowerBound, v)) }
    let apply = { (v: Int) in
      let next = clamp(v)
      guard next != value else { return }
      set(next)
      note("\(label) → \(format(next))")
    }
    let modified = value != neutral
    return HStack(spacing: 6) {
      Circle().fill(color).frame(width: 6, height: 6)
      Text(label).font(.system(size: 12, weight: .medium)).frame(width: 62, alignment: .leading)
      Button {
        apply(value - step)
      } label: {
        Image(systemName: "minus").frame(width: 18, height: 18).contentShape(Circle())
      }.disabled(value <= range.lowerBound).help("Lower by \(step)")
      Slider(
        value: Binding(
          get: { Double(value) },
          set: { apply(Int(($0 / Double(step)).rounded()) * step) }),
        in: Double(range.lowerBound)...Double(range.upperBound)
      )
      .controlSize(.mini)
      .accessibilityLabel(label)
      .accessibilityValue(format(value))
      Button {
        apply(value + step)
      } label: {
        Image(systemName: "plus").frame(width: 18, height: 18).contentShape(Circle())
      }.disabled(value >= range.upperBound).help("Raise by \(step)")
      Text(format(value)).font(mono).foregroundStyle(modified ? Ink.signal : Ink.faint)
        .frame(width: 40, alignment: .trailing)
      Button {
        apply(neutral)
      } label: {
        Image(systemName: "arrow.uturn.backward").font(.system(size: 9, weight: .semibold))
          .frame(width: 16, height: 16).contentShape(Circle())
      }
      .opacity(modified ? 1 : 0).disabled(!modified).help("Back to \(format(neutral))")
    }
    .foregroundStyle(Ink.soft)
    .padding(.horizontal, 8).frame(height: 26)
    .background(
      modified ? Ink.signal.opacity(0.08) : .white.opacity(0.04),
      in: rounded(Radius.row)
    )
    .overlay(rounded(Radius.row).strokeBorder(Ink.signal.opacity(modified ? 0.3 : 0)))
  }

  /// Live top results for the current search, each with the reason it ranks where it does.
  @ViewBuilder var preview: some View {
    section("LIVE PREVIEW", model.query.isEmpty ? "" : "Top results for “\(model.query)”")
    if model.query.isEmpty || model.results.isEmpty {
      Text(
        model.query.isEmpty
          ? "Search first, then open Ranking to watch results move as you adjust."
          : "No results for this search."
      )
      .font(.system(size: 11)).foregroundStyle(Ink.faint)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(8).background(.white.opacity(0.03), in: rounded(Radius.row))
    } else {
      VStack(alignment: .leading, spacing: 2) {
        ForEach(Array(model.results.prefix(4).enumerated()), id: \.element.id) { index, row in
          HStack(alignment: .top, spacing: 8) {
            Text("\(index + 1)").font(mono).foregroundStyle(index == 0 ? Ink.signal : Ink.faint)
              .frame(width: 12)
            Circle().fill(hue(model.source(of: row))).frame(width: 6, height: 6).padding(.top, 5)
            VStack(alignment: .leading, spacing: 1) {
              Text(row.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                .truncationMode(.middle)
              Text(model.explanation(for: row)).font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
          }
          .padding(.horizontal, 8).padding(.vertical, 5)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(.white.opacity(0.03), in: rounded(Radius.row))
          .animation(.easeOut(duration: 0.2), value: row.id)
        }
      }
    }
  }

  func note(_ text: String) {
    feedback = text
    stamp += 1
  }
}
