import Foundation

@main struct Tests {
  static func main() throws {
    let now = ISO8601DateFormatter().date(from: "2026-01-01T23:30:00Z")!
    func load(_ n: Double, _ day: Int, _ prev: Summary? = nil, _ allowed: Bool = true) throws
      -> Summary
    {
      let text =
        #"{"data":{"accessPermitted":\#(allowed),"balances":{"DIEM":\#(n)},"nextEpochBegins":"2026-01-0\#(day)T00:00:00.000Z"}}"#
      return try reading(Data(text.utf8), at: now, previous: prev)
    }
    let first = try load(10, 2)
    let second = try load(7, 2, first)
    let fresh = try load(10, 3, second)
    precondition(first.countdown(now) == "00:30:00" && second.change == 3 && fresh.change == 0)
    precondition(
      (try? load(-1, 2)) == nil && (try? load(3, 1)) == nil && (try? load(1, 2, nil, false)) == nil)
    let credit = try load(11, 2, second)
    precondition(credit.changeLabel == "1.0000 higher" && second.changeLabel == "3.0000 lower")
    precondition(fresh.changeLabel == "Unchanged")
    precondition(first.expired(at: first.reset))
    precondition(first.countdown(first.reset.addingTimeInterval(-0.2)) == "00:00:01")
    precondition(first.countdown(first.reset) == "Refresh due")
    let low = try load(6, 2, first)
    var alerts = LowBalance(threshold: 7, initial: first)!
    precondition(alerts.crossed(second, at: now))
    precondition(!alerts.crossed(low, at: now))
    precondition(!alerts.crossed(credit, at: now))
    precondition(!alerts.crossed(second, at: second.reset))
    precondition(alerts.crossed(second, at: now))
    let newLow = try load(1, 3)
    precondition(!alerts.crossed(fresh, at: first.reset))
    precondition(alerts.crossed(newLow, at: first.reset))
    var reset = LowBalance(threshold: 7, initial: first)!
    precondition(!reset.crossed(newLow, at: first.reset))
    precondition(LowBalance(threshold: 0, initial: first) == nil)
    var reconnect = LowBalance(threshold: 7, initial: nil)!
    precondition(!reconnect.crossed(second, at: now))
    var h = History()
    let start = now.addingTimeInterval(-600)
    h.record(first, at: start)
    h.record(low, at: now)
    precondition(h.depletion == now.addingTimeInterval(900))
    h.record(credit, at: now.addingTimeInterval(60))
    precondition(h.depletion == nil)
    h.record(second, at: first.reset)
    precondition(h.points.count == 3)
    h.record(fresh, at: first.reset)
    precondition(h.depletion == nil)
    let later = now.addingTimeInterval(8 * 86400)
    h.record(Summary(balance: 9, reset: later.addingTimeInterval(900), baseline: 9), at: later)
    precondition(h.points.count == 1)
    print("Single crossing, credit, expiry, new epoch and reconnect passed.")
    print("Balance deltas, reset boundaries, denied access and invalid readings passed.")
  }
}
