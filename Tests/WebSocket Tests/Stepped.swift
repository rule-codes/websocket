import Clock_Concurrency

struct Stepped: Clock.`Protocol` {
    let base = Clock.Test()

    private let sleeps = AsyncStream<Clock.Test.Instant>.makeStream()

    var now: Clock.Test.Instant { base.now }

    func sleep(until deadline: Clock.Test.Instant, tolerance: Duration?) async throws {
        sleeps.continuation.yield(deadline)
        try await base.sleep(until: deadline, tolerance: tolerance)
    }

    func step() async {
        for await deadline in sleeps.stream { return await base.advance(to: deadline) }
    }
}
