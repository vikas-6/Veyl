import Foundation

struct Entry: Codable, Identifiable {
  let id: String
  let name: String
  let path: String
  var enabled = true
}

/// The active app has no expiry until it loses focus. A grace period lets the user return without another prompt while its windows stay hidden.
struct Access {
  // Use monotonic time so changing the system clock cannot extend a session.
  private var validThrough: [String: TimeInterval] = [:]
  private(set) var active: String?
  @discardableResult
  mutating func leave(at time: TimeInterval, grace: Int) -> String? {
    guard let id = active else { return nil }
    validThrough[id] = time + Double(grace)
    active = nil
    return id
  }
  mutating func allow(_ id: String) {
    active = id
    validThrough[id] = nil
  }
  func permitted(_ id: String, at time: TimeInterval) -> Bool {
    active == id || time < (validThrough[id] ?? -.infinity)
  }
  mutating func revoke(_ id: String) {
    if active == id { active = nil }
    validThrough[id] = nil
  }
  mutating func revoke() { self = Access() }
}

/// Apps can finish launching after the first hide request. Retry briefly, then tell the user if a window might still be visible.
enum HideDecision: Equatable {
  case stop
  case retry(TimeInterval)
  case warn

  static func next(attempt: Int, hidden: Bool, terminated: Bool, protected: Bool, active: Bool)
    -> Self
  {
    if hidden || terminated || !protected || active { return .stop }
    let delays = [0.08, 0.16, 0.32, 0.55]
    return delays.indices.contains(attempt) ? .retry(delays[attempt]) : .warn
  }
}
