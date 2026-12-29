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
    print("Balance deltas, reset boundaries, denied access and invalid readings passed.")
  }
}
