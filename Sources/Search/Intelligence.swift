import Foundation

/// Only these fields may cross the chat classification boundary. No free text.
public struct Signal: Codable, Sendable {
  public enum Channel: String, Codable, Sendable { case messages, whatsapp, instagram, other }
  public let channel: Channel
  public let ageDays: Int
  public let sentDays90, receivedDays90: Int?
  public let pinned, archived: Bool
  public init(_ activity: Activity, history: Bool) {
    switch activity.network.lowercased() {
    case "imessage", "sms", "rcs", "messages": channel = .messages
    case "instagram": channel = .instagram
    case "whatsapp": channel = .whatsapp
    default: channel = .other
    }
    ageDays = max(0, min(activity.days, 365))
    sentDays90 = history ? min(90, max(0, activity.sentDays)) : nil
    receivedDays90 = history ? min(90, max(0, activity.receivedDays)) : nil
    pinned = activity.pinned
    archived = activity.archived
  }
}

public enum AssistantPlan: Sendable {
  public enum Tool: String, Sendable {
    case codex = "ChatGPT (Codex)", claude = "Claude Code", rex = "Rex", t3 = "T3 Code"
  }
  case aliases(Tool)
  case compare([Signal])
  public enum Problem: Error { case invalidCandidates, invalidAnswer }
  public enum Suggestion: Equatable { case main(Int), uncertain, aliases([String]) }
  public static let example = Self.compare([
    Signal(Activity("iMessage", days: 2, sentDays: 12, receivedDays: 16), history: true),
    Signal(Activity("WhatsApp", days: 1), history: false),
    Signal(Activity("Instagram", days: 0), history: false),
  ])
  public var endpoint: String {
    switch self {
    case .aliases: "https://api.openai.com/v1/responses"
    case .compare: "https://api.openai.com/v1/decisions"
    }
  }
  public func body() throws -> Data {
    let json: [String: Any]
    switch self {
    case .compare(let signals):
      guard (2...8).contains(signals.count) else { throw Problem.invalidCandidates }
      let choices =
        signals.indices.map { ["value": "r\($0)", "description": "Route \($0)"] } + [
          ["value": "unknown", "description": "Evidence is weak, missing or tied"]
        ]
      let data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(signals))
      json = [
        "model": "gpt-6-luna",
        "input": [
          ["role": "user", "content": [["type": "input_json", "data": ["routes": data]]]]
        ],
        "questions": [
          [
            "type": "choice", "name": "main_chat",
            "instructions":
              "Which zero-based route is likely the main direct chat? Prefer sustained reciprocal activity, pins and recency. Discount archived or incidental Instagram chats. Missing activity counts are unknown, not zero. Abstain if unclear.",
            "choices": choices,
          ]
        ],
      ]
    case .aliases(let tool):
      json = [
        "model": "gpt-6.3-astra", "store": false,
        "input": "Suggest up to 4 short spoken aliases for " + tool.rawValue
          + ". Include model names where relevant. Astra means Codex and Fable means Claude. No commands.",
        "text": [
          "format": [
            "type": "json_schema", "name": "tool_aliases", "strict": true,
            "schema": [
              "type": "object",
              "properties": ["aliases": ["type": "array", "items": ["type": "string"]]],
              "required": ["aliases"], "additionalProperties": false,
            ],
          ]
        ],
      ]
    }
    return try JSONSerialization.data(
      withJSONObject: json, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  }
  public func interpret(_ data: Data) throws -> Suggestion {
    switch self {
    case .compare(let routes):
      struct Reply: Decodable {
        struct Answer: Decodable {
          let type, name, choice: String
          let confidence: Double
        }
        let answers: [Answer]
      }
      let response = try JSONDecoder().decode(Reply.self, from: data)
      guard response.answers.count == 1, let a = response.answers.first, a.type == "choice",
        a.name == "main_chat", (0...1).contains(a.confidence)
      else { throw Problem.invalidAnswer }
      if a.choice == "unknown" || a.confidence < 0.8 { return .uncertain }
      guard let index = routes.indices.first(where: { "r\($0)" == a.choice }) else {
        throw Problem.invalidAnswer
      }
      return .main(index)
    case .aliases:
      struct Reply: Decodable {
        struct Item: Decodable {
          struct Part: Decodable {
            let type: String
            let text: String?
          }
          let type: String
          let content: [Part]?
        }
        let status: String
        let output: [Item]
      }
      struct Names: Decodable { let aliases: [String] }
      let reply = try JSONDecoder().decode(Reply.self, from: data)
      let messages = reply.output.filter { $0.type == "message" }
      guard reply.status == "completed", messages.count == 1, let content = messages.first?.content,
        content.count == 1, content.first?.type == "output_text", let text = content.first?.text
      else { throw Problem.invalidAnswer }
      let names = try JSONDecoder().decode(Names.self, from: Data(text.utf8)).aliases
      guard names.count <= 4,
        names.allSatisfy({ name in
          (1...32).contains(name.count) && name.contains(where: { $0.isLetter })
            && name.allSatisfy { $0.isLetter || $0.isNumber || " -".contains($0) }
        })
      else { throw Problem.invalidAnswer }
      return .aliases(names)
    }
  }
}

extension AssistantPlan {
  /// Intentionally unsigned. The caller must supply a transport. Glide ships without a live one.
  public func prepare() throws -> URLRequest {
    guard let url = URL(string: endpoint) else { throw Problem.invalidCandidates }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try body()
    return request
  }
  public func evaluate(using transport: @Sendable (URLRequest) async throws -> Data) async throws
    -> Suggestion
  {
    let request = try prepare()
    try Task.checkCancellation()
    let data = try await transport(request)
    try Task.checkCancellation()
    return try interpret(data)
  }
}
