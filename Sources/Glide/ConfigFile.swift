import AppKit
import Search

@MainActor enum ConfigFile {
  static let standard = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/glide/config.json")

  @discardableResult static func load(_ state: inout ConfigState, from file: URL = standard) -> Bool
  {
    var found = true
    state.reload {
      do { return try Data(contentsOf: file) } catch CocoaError.fileReadNoSuchFile {
        found = false
        return nil
      }
    } resolveApp: { name in
      let app =
        name.contains("/")
        ? URL(fileURLWithPath: (name as NSString).expandingTildeInPath, isDirectory: true)
        : NSWorkspace.shared.urlForApplication(withBundleIdentifier: name)
      guard let url = app,
        (try? url.resourceValues(forKeys: [.isApplicationKey]).isApplication) == true,
        let executable = Bundle(url: url)?.executableURL,
        FileManager.default.isExecutableFile(atPath: executable.path)
      else { return nil }
      return url
    }
    return found
  }

  static func check(_ path: String?) -> Never {
    let url = path.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? standard
    var state = ConfigState()
    let found = load(&state, from: url)
    let problems =
      found
      ? [state.problem].compactMap { $0 } : ["No configuration file was found at \(url.path)."]
    let ok = problems.isEmpty
    let report: [String: Any] = [
      "ok": ok, "path": url.path, "problems": problems,
      "aliases": state.current.aliases.map { ["name": $0.name, "opens": $0.open] },
      "permissions": ok ? state.current.permissions : [],
    ]
    let data = try! JSONSerialization.data(
      withJSONObject: report, options: [.sortedKeys, .withoutEscapingSlashes])
    print(String(decoding: data, as: UTF8.self))
    exit(!found ? 2 : ok ? 0 : 1)
  }
}
