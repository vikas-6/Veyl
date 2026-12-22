import Foundation

var state = Access()
var checks = 0
func check(_ result: Bool) {
  precondition(result)
  checks += 1
}
check(!state.permitted("first", at: 0))
state.allow("first")
check(state.permitted("first", at: 5))
check(!state.permitted("second", at: 5))
state.leave(at: 7, grace: 0)
check(!state.permitted("first", at: 7))
state.allow("first")
state.leave(at: 10, grace: 30)
check(state.permitted("first", at: 39))
check(!state.permitted("first", at: 40))
state.allow("second")
state.revoke()
check(!state.permitted("first", at: 15))
check(!state.permitted("second", at: 15))
check(state.active == nil)
let sample = Entry(id: "test", name: "Test", path: "/Applications/Test.app")
let result = try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(sample))
check(result.enabled && result.id == sample.id && result.path == sample.path)
check(
  HideDecision.next(attempt: 0, hidden: false, terminated: false, protected: true, active: false)
    == .retry(0.08))
check(
  HideDecision.next(attempt: 1, hidden: true, terminated: false, protected: true, active: false)
    == .stop)
check(
  HideDecision.next(attempt: 4, hidden: false, terminated: false, protected: true, active: true)
    == .stop)
check(
  HideDecision.next(attempt: 4, hidden: false, terminated: false, protected: false, active: false)
    == .stop)
check(
  HideDecision.next(attempt: 4, hidden: false, terminated: true, protected: true, active: false)
    == .stop)
check(
  HideDecision.next(attempt: 4, hidden: false, terminated: false, protected: true, active: false)
    == .warn)
print("\(checks) checks passed")
state.allow("code")
state.leave(at: 20, grace: 300)
state.allow("notes")
state.revoke("code")
check(!state.permitted("code", at: 21))
check(state.permitted("notes", at: 21))
state.revoke("notes")
check(!state.permitted("notes", at: 22))
print("Termination and grace period checks passed")

for seconds in [0, 15, 30, 60, 300] {
  var session = Access()
  session.allow("editor")
  check(session.leave(at: 100, grace: seconds) == "editor")
  check(session.active == nil)
  check(session.leave(at: 101, grace: seconds) == nil)
  check(session.permitted("editor", at: 100) == (seconds > 0))
  check(!session.permitted("editor", at: 100 + Double(seconds)))
}
print("Immediate concealment decision and expiry checks passed")
