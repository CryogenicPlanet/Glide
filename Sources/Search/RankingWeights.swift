import Foundation

public struct RankingWeights: Codable, Equatable, Sendable {
  private var offsets: [String: Int] = [:]
  public var recency = 100
  public var usage = 100
  public var activity = 100

  public init() {}

  public subscript(source: Source) -> Int {
    get { min(300, max(-300, offsets[source.rawValue] ?? 0)) }
    set { offsets[source.rawValue] = newValue == 0 ? nil : min(300, max(-300, newValue)) }
  }

  func scale(_ points: Int, by percent: Int) -> Int {
    points * min(200, max(0, percent)) / 100
  }
}
