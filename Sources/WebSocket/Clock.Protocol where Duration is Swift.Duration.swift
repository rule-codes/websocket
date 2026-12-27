import Clock_Concurrency

extension Clock.`Protocol` where Duration == Swift.Duration {
    func wait(maximum limit: Duration, for work: nonisolated(nonsending) () async -> Void) async {
        do throws(Clock.Interruption<Never>) { try await within(limit, work) } catch {}
    }
}
