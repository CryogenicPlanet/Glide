import AppKit
import Contacts
import Search

enum Availability: String {
  case granted = "Granted"
  case needs = "Needs access"
  case checking = "Checking…"
  case closed = "Not running"
  case unknown = "Unverified"
  case restricted = "Restricted"
  case unavailable = "Unavailable"
  case ready = "Available"
  case partial = "Partial"

  static func automation(_ status: OSStatus) -> Self {
    switch status {
    case noErr: .granted
    case -1743, -1744: .needs
    case OSStatus(procNotFound): .closed
    default: .unknown
    }
  }
  static func contacts(_ status: CNAuthorizationStatus) -> Self {
    switch status {
    case .authorized: .granted
    case .denied, .notDetermined: .needs
    case .restricted: .restricted
    default: .unknown
    }
  }
}

struct SourceAccess: Identifiable {
  let id: String
  let state: Availability
  let detail: String
  init(_ title: String, _ state: Availability, _ detail: String) {
    id = title
    self.state = state
    self.detail = detail
  }
}

extension Model {
  var accessRows: [SourceAccess] {
    var rows: [SourceAccess] = []
    if config.windows { rows.append(SourceAccess("Windows", windowsAccess, "Accessibility")) }
    if config.chats.contains(.messages) {
      rows.append(SourceAccess("Messages", messagesAccess, "Full Disk Access"))
      rows.append(SourceAccess("Contacts", contactsAccess, "Contact names"))
    }
    if config.chats.contains(.beeper) {
      rows.append(SourceAccess("Beeper", beeperAccess, "Conversations"))
    }
    if config.email {
      rows.append(
        pending.contains(.email) ? SourceAccess("Email", .checking, "Superhuman") : mailStatus)
    }
    for browser in config.browsers {
      rows.append(
        SourceAccess(
          browser.rawValue,
          browserAccess[browser] ?? (pending.contains(browser) ? .checking : .closed), "Automation")
      )
    }
    for source in [Source.agents, .apps, .files] where config.sources.contains(source) {
      let status: Availability
      if pending.contains(source) {
        status = .checking
      } else if notes[source] != nil {
        status = source == .agents ? .partial : .unavailable
      } else if source == .files
        && (filter.text.count < 2 || (filter.source != nil && filter.source != .files))
      {
        status = .unknown
      } else {
        status = .ready
      }
      rows.append(
        SourceAccess(source.rawValue, status, source == .files ? "Spotlight" : "Local index"))
    }
    return rows
  }
}
