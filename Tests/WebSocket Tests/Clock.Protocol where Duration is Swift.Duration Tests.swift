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
        (.seconds(3_155_760_000 as Int64) - .seconds(1), .at(start.advanced(by: .seconds(3_155_759_999 as Int64)))),
        (.seconds(3_155_760_000 as Int64), .never),
        (Duration(attoseconds: .max), .never),
    ]

    @Test(arguments: limits)
    func `a wait that no clock can reach never ends, and one below zero is over`(limit: Duration, deadline: Clock.Deadline<Clock.Test.Instant>) {
        #expect(Clock.Test().deadline(in: limit) == deadline)
    }

    #if os(macOS) || os(Linux)
        @Test
        func `a clock at its last instant has no later one`() async {
            let last = Clock.Test()
            await last.advance(by: .seconds(Int64.max))
            #expect(last.deadline(in: .zero) == .at(last.now))
            await #expect(processExitsWith: .failure) {
                let last = Clock.Test()
                await last.advance(by: .seconds(Int64.max))
                _ = last.deadline(in: .seconds(1))
            }
        }
    #endif
}
