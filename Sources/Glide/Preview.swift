import Search
import SwiftUI
import UniformTypeIdentifiers

struct Preview: View {
  @ObservedObject var model: Model
  @AppStorage("projectKeyFile") private var file = ""
  @State private var aliases = false
  var body: some View {
    let plan: AssistantPlan = aliases ? .aliases(model.previewTool) : model.comparison ?? .example
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Button("MAIN CHAT") { aliases = false }.foregroundStyle(aliases ? Color.secondary : blue)
        Button("ALIASES") { aliases = true }.foregroundStyle(aliases ? Color.blue : .secondary)
        Spacer()
        Button(file.isEmpty ? "Choose key file…" : "Forget file path") {
          if !file.isEmpty {
            file = ""
            return
          }
          let panel = NSOpenPanel()
          panel.canChooseDirectories = false
          panel.allowsMultipleSelection = false
          panel.directoryURL = FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask
          ).first?.appendingPathComponent("Skydive")
          panel.prompt = "Remember location"
          if panel.runModal() == .OK, let url = panel.url { file = url.path }
        }
      }.font(.system(size: 11, weight: .bold, design: .monospaced))
      Text("OFFLINE  /  " + (file.isEmpty ? "No key selected" : "Path saved · key unread"))
        .foregroundStyle(blue)
      ScrollView {
        VStack(alignment: .leading, spacing: 6) {
          Text(
            aliases
              ? "Only a tool name and fixed instructions. Suggestions require review."
              : model.comparison == nil
                ? "Synthetic example. Select a matching name in Chats to preview 2–8 routes."
                : "Local preview for rows with the same name. Check identity first. No names or message content included."
          )
          Text("POST " + plan.endpoint).bold()
          Text((try? String(decoding: plan.body(), as: UTF8.self)) ?? "Unavailable").textSelection(
            .enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.id(aliases)
    }.font(.system(size: 11, design: .monospaced)).padding(8)
  }
}
