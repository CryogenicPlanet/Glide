// Called by dev after verifying both signatures. Keep the bundle path stable.
import AppKit
import Darwin

func stop(_ reason: String) -> Never {
  FileHandle.standardError.write(Data((reason + "\n").utf8))
  exit(1)
}
guard CommandLine.arguments.count == 3 else { stop("Expected payload and installed bundle") }
let payload = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: CommandLine.arguments[2])
let running = NSRunningApplication.runningApplications(withBundleIdentifier: "local.glide.dev")
guard running.allSatisfy({ $0.bundleURL?.path == target.path && !$0.isActive }) else {
  stop("Close the active Glide panel or other copy before updating.")
}
let windows =
  CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
  as? [[String: Any]] ?? []
for app in running {
  if windows.contains(where: {
    ($0[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier
      && ($0[kCGWindowLayer as String] as? Int) == Int(NSWindow.Level.floating.rawValue)
  }) {
    stop("Close the Glide panel before updating.")
  }
  guard app.terminate() else { stop("Could not quit Glide safely.") }
  let deadline = Date().addingTimeInterval(5)
  while !app.isTerminated && Date() < deadline {
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
  }
  guard app.isTerminated else { stop("Glide is still running.") }
}
if FileManager.default.fileExists(atPath: target.path) {
  guard
    renamex_np(
      payload.appendingPathComponent("Contents").path,
      target.appendingPathComponent("Contents").path, UInt32(RENAME_SWAP)) == 0
  else { stop("Could not exchange bundle contents. Previous app retained.") }
} else {
  try FileManager.default.moveItem(at: payload, to: target)
}
