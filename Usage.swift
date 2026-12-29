import Foundation

struct Summary {
  let balance: Double
  let reset: Date
  let baseline: Double
  var change: Double { baseline - balance }
  var changeLabel: String {
    if change == 0 { return "Unchanged" }
    return String(format: "%.4f %@", abs(change), change > 0 ? "lower" : "higher")
  }
  func expired(at date: Date) -> Bool { date >= reset }
  var label: String { String(format: "%.2f D", balance) }
  static var example: Summary {
    Summary(balance: 7.36, reset: Date().addingTimeInterval(15420), baseline: 10)
  }
  func countdown(_ date: Date) -> String {
    let seconds = Int(ceil(reset.timeIntervalSince(date)))
    if seconds <= 0 { return "Refresh due" }
    return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
  }
}
enum ReadingError: Error { case denied, invalid }
struct Response: Decodable {
  struct Payload: Decodable {
    struct Balances: Decodable { let DIEM: Double }
    let accessPermitted: Bool
    let balances: Balances
    let nextEpochBegins: String
  }
  let data: Payload
}
func reading(_ data: Data, at now: Date, previous: Summary?) throws -> Summary {
  let payload = try JSONDecoder().decode(Response.self, from: data).data
  guard payload.accessPermitted else { throw ReadingError.denied }
  let iso = ISO8601DateFormatter()
  iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  let amount = payload.balances.DIEM
  guard
    let reset = iso.date(from: payload.nextEpochBegins)
      ?? ISO8601DateFormatter().date(from: payload.nextEpochBegins), reset > now, amount.isFinite,
    amount >= 0
  else { throw ReadingError.invalid }
  let baseline = previous.flatMap { $0.reset == reset ? $0.baseline : nil } ?? amount
  return Summary(balance: amount, reset: reset, baseline: baseline)
}

struct LowBalance {
  let threshold: Double
  private var previous: Summary?
  init?(threshold: Double, initial: Summary?) {
    guard threshold.isFinite, threshold > 0 else { return nil }
    self.threshold = threshold
    self.previous = initial
  }
  mutating func crossed(_ current: Summary, at now: Date) -> Bool {
    guard !current.expired(at: now) else { return false }
    defer { previous = current }
    guard let last = previous, last.reset == current.reset else { return false }
    return last.balance > threshold && current.balance <= threshold
  }
}

struct BalancePoint {
  let time: Date
  let amount: Double
  let reset: Date
}
struct History {
  private(set) var points = [BalancePoint]()
  mutating func record(_ reading: Summary, at now: Date) {
    guard !reading.expired(at: now), points.last.map({ $0.time < now }) ?? true else { return }
    points.removeAll { $0.time < now.addingTimeInterval(-7 * 86400) }
    points.append(BalancePoint(time: now, amount: reading.balance, reset: reading.reset))
  }
  var depletion: Date? {
    guard let last = points.last, last.amount > 0 else { return nil }
    let samples = points.suffix(31).reversed()
    var start = last
    for point in samples {
      if point.reset != last.reset || point.amount < start.amount
        || start.time.timeIntervalSince(point.time) > 600
      {
        break
      }
      start = point
    }
    let duration = last.time.timeIntervalSince(start.time)
    let drop = start.amount - last.amount
    guard duration >= 600, drop > 0 else { return nil }
    let seconds = last.amount * duration / drop
    guard seconds.isFinite, seconds < last.reset.timeIntervalSince(last.time) else { return nil }
    return last.time.addingTimeInterval(seconds)
  }
}
