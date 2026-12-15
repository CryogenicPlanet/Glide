import Foundation

public struct Activity: Sendable {
  public let days, sentDays, receivedDays: Int
  public let network: String
  public let pinned, archived: Bool
  public let lastActive: Date?
  public init(
    _ network: String, days: Int, sentDays: Int = 0, receivedDays: Int = 0, pinned: Bool = false,
    archived: Bool = false, lastActive: Date? = nil
  ) {
    self.days = max(0, days)
    self.sentDays = max(0, sentDays)
    self.receivedDays = max(0, receivedDays)
    switch network.lowercased() {
    case "instagramgo", "instagram": self.network = "Instagram"
    case "whatsapp": self.network = "WhatsApp"
    case "twitter", "x": self.network = "Twitter"
    case "imessage": self.network = "iMessage"
    default: self.network = network
    }
    self.pinned = pinned
    self.archived = archived
    self.lastActive = lastActive
  }

  public var score: Int {
    let channel: Int =
      switch network.lowercased() {
      case "whatsapp", "imessage", "messages", "sms", "rcs": 100
      case "instagram": 40
      case "twitter": 0
      default: 15
      }
    return channel + recency + exchange + (pinned ? 18 : 0) - (archived ? 210 : 0)
  }
  var exchange: Int { min(12, min(sentDays, receivedDays)) * 3 }
  var recency: Int {
    switch days {
    case 0: 160
    case 1...2: 140
    case 3...7: 118
    case 8...30: 68
    case 31...90: 28
    case 91...365: 5
    default: 0
    }
  }
  public var summary: String {
    let age = days == 0 ? "today" : days == 1 ? "yesterday" : "\(days)d ago"
    return age + (pinned ? " · pinned" : "") + (archived ? " · archived" : "")
      + (sentDays > 0 ? " · sent on \(sentDays)d" : "")
  }
}

/// Recent choices matter most. Repetition helps, but an old habit decays.
public struct SelectionHistory: Codable, Sendable {
  private struct Pick: Codable, Sendable {
    let key: String
    let time: Date
  }
  private var picks: [Pick] = []
  public init() {}
  public mutating func record(_ key: String, at time: Date) {
    picks.insert(Pick(key: key, time: time), at: 0)
    if picks.count > 100 { picks.removeLast() }
  }
  public func boosts(at now: Date) -> [String: Int] {
    var scores: [String: Int] = [:]
    for pick in picks {
      let hours = max(0, now.timeIntervalSince(pick.time) / 3600)
      let bonus = hours < 1 ? 65 : hours < 24 ? 48 : hours < 168 ? 28 : hours < 720 ? 12 : 0
      guard bonus > 0 else { continue }
      let previous = scores[pick.key] ?? 0
      scores[pick.key] = min(90, previous + (previous == 0 ? bonus : bonus / 3))
    }
    return scores
  }
}
