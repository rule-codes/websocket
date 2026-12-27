import Async_Promise
import Byte
import Clock_Concurrency
import IETF_RFC_6455
import Random
import Stream

extension WebSocket {
    actor Line {
        let role: IETF.RFC.`6455`.Role

        let fragment: UInt64

        var generator: (any Random.Generator)?

        var closing: IETF.RFC.`6455`.Closing

        var failure: Failure?

        var inbox: IETF.RFC.`6455`.Message?

        var isBlocked = false

        var heard = 0

        var queue: [Parcel] = []

        var frames: ArraySlice<IETF.RFC.`6455`.Frame> = []

        var ticket = 0

        var issued = 0

        var written = 0

        var pongs: [[Byte]] = []

        var isPinging = false

        var isLeaving = false

        var farewell: IETF.RFC.`6455`.Close?

        var hasSaidFarewell = false

        var hasHungUp = false

        var current: Current?

        var changed = Async.Gate()

        init(side: Side, fragment: UInt64) {
            self.fragment = fragment
            switch side {
            case .client(let generator):
                self.generator = generator
                self.role = .client

            case .server:
                self.generator = nil
                self.role = .server
            }
            self.closing = IETF.RFC.`6455`.Closing(role: role)
        }
    }
}

extension WebSocket.Line {
    func change() {
        changed.open()
        changed = Async.Gate()
    }

    func wait() async {
        if changed.isOpen { changed = Async.Gate() }
        let gate = changed
        await withTaskCancellationHandler {
            await gate.wait()
        } onCancel: {
            gate.open()
        }
    }

    var isOpen: Bool { !isLeaving && failure == nil && closing.state == .open }

    var isOver: Bool {
        guard !closing.ended else { return true }
        guard hasSaidFarewell else { return false }
        return failure != nil || closing.disconnects
    }

    func over() async {
        while !isOver || hasSaidFarewell && !hasHungUp, !Task.isCancelled { await wait() }
    }

    func leave(_ close: IETF.RFC.`6455`.Close) {
        guard isOpen else { return }
        isLeaving = true
        queue.append(.close(close))
        change()
    }

    func fail(_ reason: WebSocket.Failure, saying close: IETF.RFC.`6455`.Close?) {
        guard !closing.ended else { return }
        if failure == nil { failure = reason }
        if let close {
            if closing.sent == nil { farewell = close }
        } else {
            closing.end()
        }
        change()
    }

    func end() {
        guard !closing.ended else { return }
        if closing.state == .open, failure == nil { failure = .lost }
        closing.end()
        change()
    }
}

extension WebSocket.Line {
    static let pongs = 32

    nonisolated func read<Reader: Stream.Reader & Sendable & ~Copyable>(
        _ reader: inout Reader?,
        settings: WebSocket.Settings
    ) async where Reader.End == Void {
        if let reader = reader.take() { await read(reader, settings: settings) }
    }

    nonisolated private func read<Reader: Stream.Reader & Sendable & ~Copyable>(
        _ below: consuming Reader,
        settings: WebSocket.Settings
    ) async where Reader.End == Void {
        let decoder = WebSocket.Decoder(role: role, settings: settings)
        var arrivals = Stream.Messages(below, decoder, limit: 32_768, piece: 16_384)
        do throws(Stream.Messages<Reader, WebSocket.Decoder>.Failure) {
            while let event = try await arrivals.next() { await hear(event) }
            await end()
        } catch {
            if case .message(let violation) = error {
                await fail(.violation(violation), saying: .plain(violation.code))
            } else {
                await end()
            }
        }
        await arrivals.surrender().close()
    }

    func hear(_ event: IETF.RFC.`6455`.Event?) async {
        heard += 1
        change()
        switch event {
        case .message(let message):
            await deliver(message)

        case .ping(let payload):
            if pongs.count == Self.pongs { pongs.removeFirst() }
            pongs.append(payload)

        case .close(let close):
            do throws(IETF.RFC.`6455`.Closing.Error) { try closing.receive(close) } catch { return }
            farewell = closing.answer

        case .pong, nil:
            return
        }
        change()
    }

    private func deliver(_ message: IETF.RFC.`6455`.Message) async {
        while inbox != nil, isOpen, !Task.isCancelled {
            isBlocked = true
            await wait()
        }
        isBlocked = false
        heard += 1
        guard inbox == nil, isOpen else { return }
        inbox = message
    }

    func next() async throws(WebSocket.Failure) -> IETF.RFC.`6455`.Message? {
        while true {
            if let message = inbox.take() {
                change()
                return message
            }
            if Task.isCancelled { throw .cancelled }
            if let failure { throw failure }
            guard isOpen else { return nil }
            await wait()
        }
    }
}

extension WebSocket.Line {
    nonisolated func write<Writer: Stream.Writer & Sendable & ~Copyable>(
        _ writer: inout Writer?
    ) async where Writer.End == Void {
        if let writer = writer.take() { await write(writer) }
    }

    nonisolated private func write<Writer: Stream.Writer & Sendable & ~Copyable>(
        _ writer: consuming Writer
    ) async where Writer.End == Void {
        do throws(Writer.Failure) {
            while let bytes = await part() { try await writer.write(bytes.span) }
        } catch {
            await end()
        }
        if await hasSaidFarewell {
            do throws(Writer.Failure) { try await writer.finish() } catch {}
        } else {
            await writer.close()
        }
        await hang()
    }

    private func hang() {
        hasHungUp = true
        change()
    }

    func send(_ message: IETF.RFC.`6455`.Message) async throws(WebSocket.Failure) {
        if let failure { throw failure }
        guard isOpen else { throw .closed }
        issued += 1
        let ticket = issued
        queue.append(.message(message, ticket: ticket))
        change()
        while written < ticket {
            if Task.isCancelled {
                queue.removeAll { $0.has(ticket: ticket) }
                throw .cancelled
            }
            if let failure { throw failure }
            guard closing.state == .open || isLast(ticket) else { throw .closed }
            await wait()
        }
    }

    private func isLast(_ ticket: Int) -> Bool {
        if !closing.ended, case .last(ticket) = current { true } else { false }
    }

    private func part() async -> [Byte]? {
        switch current.take() {
        case .last(let ticket):
            written = ticket
            change()

        case .farewell:
            hasSaidFarewell = true
            change()

        case .part, nil:
            break
        }
        while !Task.isCancelled, !isOver {
            do throws(Random.Error) {
                if let frame = try take() {
                    var bytes: [Byte] = []
                    IETF.RFC.`6455`.Frame.serialize(frame, into: &bytes)
                    return bytes
                }
            } catch {
                fail(.random(error), saying: nil)
                return nil
            }
            await wait()
        }
        return nil
    }

    private func take() throws(Random.Error) -> IETF.RFC.`6455`.Frame? {
        if closing.sent == nil, let close = farewell { return try say(close) }
        if closing.received == nil, let payload = pongs.first {
            pongs.removeFirst()
            return control(.pong, payload, try mask())
        }
        guard closing.sent == nil else { return nil }
        if isPinging {
            isPinging = false
            return control(.ping, [], try mask())
        }
        if frames.isEmpty, let parcel = queue.first {
            queue.removeFirst()
            switch parcel {
            case .close(let close): return try say(close)
            case .message(let message, let ticket): try open(message, ticket)
            }
        }
        guard let frame = frames.popFirst() else { return nil }
        current = frames.isEmpty ? .last(ticket: ticket) : .part
        return frame
    }

    private func open(_ message: IETF.RFC.`6455`.Message, _ ticket: Int) throws(Random.Error) {
        var fault: Random.Error?
        let parts = message.frames(maximum: fragment) {
            do throws(Random.Error) { return try mask() } catch {
                fault = error
                return nil
            }
        }
        if let fault { throw fault }
        self.ticket = ticket
        frames = parts[...]
    }

    private func say(_ close: IETF.RFC.`6455`.Close) throws(Random.Error) -> IETF.RFC.`6455`.Frame? {
        let mask = try mask()
        do throws(IETF.RFC.`6455`.Closing.Error) { try closing.send(close) } catch { return nil }
        farewell = nil
        frames = []
        queue = []
        current = .farewell
        change()
        return close.frame(mask: mask)
    }

    private func control(
        _ opcode: IETF.RFC.`6455`.Opcode,
        _ payload: [Byte],
        _ mask: IETF.RFC.`6455`.MaskingKey?
    ) -> IETF.RFC.`6455`.Frame? {
        do throws(IETF.RFC.`6455`.Frame.Error) {
            return try IETF.RFC.`6455`.Frame(opcode: opcode, mask: mask, payload: payload)
        } catch {
            return nil
        }
    }

    private func mask() throws(Random.Error) -> IETF.RFC.`6455`.MaskingKey? {
        guard var generator else { return nil }
        defer { self.generator = generator }
        var bytes: [UInt8] = [0, 0, 0, 0]
        var span = bytes.mutableSpan
        var raw = span.mutableBytes
        try generator.fill(&raw)
        return IETF.RFC.`6455`.MaskingKey(bytes: bytes)
    }
}

extension WebSocket.Line {
    nonisolated func beat(_ heartbeat: WebSocket.Heartbeat?, clock: some Clock.`Protocol`<Duration>) async {
        guard let heartbeat else { return }
        while true {
            guard let next = clock.deadline(in: heartbeat.interval).instant else { return }
            do { try await clock.sleep(until: next, tolerance: nil) } catch { return }
            guard let mark = await ping() else { return }
            await clock.wait(maximum: heartbeat.patience) { await sound(after: mark) }
            guard await isAlive(since: mark) else { return }
        }
    }

    private func ping() -> Int? {
        guard isOpen else { return nil }
        isPinging = true
        change()
        return heard
    }

    private func sound(after mark: Int) async {
        while heard == mark, !isBlocked, isOpen, !Task.isCancelled { await wait() }
    }

    private func isAlive(since mark: Int) -> Bool {
        guard !Task.isCancelled else { return false }
        guard heard == mark, !isBlocked, isOpen else { return true }
        fail(.silent, saying: nil)
        return false
    }
}
