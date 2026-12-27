import Clock_Concurrency
import Testing
import WebSocket

@Suite struct `Clock.Protocol where Duration is Swift.Duration Tests` {
    static let start = Clock.Test().now

    static let limits: [(Duration, Clock.Deadline<Clock.Test.Instant>)] = [
        (.seconds(5), .at(start.advanced(by: .seconds(5)))),
        (.zero, .at(start)),
        (.seconds(-5), .at(start)),
        (Duration(attoseconds: .min), .at(start)),
        (.seconds(Int64.max / 2) - .seconds(1), .at(start.advanced(by: .seconds(Int64.max / 2 - 1)))),
        (.seconds(Int64.max / 2), .never),
        (Duration(attoseconds: .max), .never),
    ]

    @Test(arguments: limits)
    func `a wait that no clock can reach never ends, and one below zero is over`(limit: Duration, deadline: Clock.Deadline<Clock.Test.Instant>) {
        #expect(Clock.Test().deadline(in: limit) == deadline)
    }
}
