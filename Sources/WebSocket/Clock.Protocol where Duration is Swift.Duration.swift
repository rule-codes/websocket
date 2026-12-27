package import Clock_Concurrency

extension Clock.`Protocol` where Duration == Swift.Duration {
    package func deadline(in limit: Duration) -> Clock.Deadline<Instant> {
        limit < .seconds(Int64.max / 2) ? .at(now.advanced(by: max(limit, .zero))) : .never
    }

    func wait(maximum limit: Duration, for work: nonisolated(nonsending) () async -> Void) async {
        do throws(Clock.Interruption<Never>) { try await within(deadline(in: limit), work) } catch {}
    }
}
