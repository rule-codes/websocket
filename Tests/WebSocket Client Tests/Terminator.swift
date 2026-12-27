#if Client && os(Linux)
    import Byte
    import IO
    import Kernel
    import Process
    import Socket
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import Thread_Event_Stream
    import TLS

    struct Terminator: ~Copyable {
        let port: IETF.RFC.`768`.Port

        let trust: TLS.Trust

        let server: Task<Void, any Swift.Error>

        var end: Socket.Connection?

        struct Unavailable: Swift.Error {
            let output: String
        }

        static let script = """
            d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
            openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=localhost \\
              -addext subjectAltName=DNS:localhost,IP:127.0.0.1 -keyout "$d/key" -out "$d/chain" 2>/dev/null
            cat "$d/chain"
            exec 3<>"/dev/tcp/127.0.0.1/$1"
            openssl s_server -accept 127.0.0.1:0 -naccept 1 -tls1_3 -quiet -cert "$d/chain" -key "$d/key" <&3 >&3 2>/dev/null &
            exec 3>&-
            until [ -n "$port" ]; do
              kill -0 $! || exit 1
              sleep 0.01
              for i in $(readlink /proc/$!/fd/* | tr -dc '0-9\\n'); do
                port=$port$(awk -v i="$i" '$4 == "0A" && $10 == i { split($2, a, ":"); print a[2] }' /proc/net/tcp)
              done
            done
            echo "PORT $port"
            wait
            """

        init(io: IO<Socket.Capabilities>) async throws {
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            guard case .ipv4(let inner)? = try listener.address else { throw Unavailable(output: "no address") }
            let (answers, answer) = AsyncStream.makeStream(of: [UInt8].self)
            let configuration = Process.Spawn.Configuration(
                executable: "timeout",
                arguments: ["50", "bash", "-c", Self.script, "bash", "\(inner.port.rawValue)"],
                stdout: .pipe
            )
            let server = Task<Void, any Swift.Error> {
                defer { answer.finish() }
                _ = try await Process.Spawn.running(configuration) { child throws in
                    guard var reader = child.output.take() else { throw Unavailable(output: "no standard output") }
                    var said: [UInt8] = []
                    var ended = false
                    while !ended, said.last != UInt8(ascii: "\n") || !String(decoding: said, as: UTF8.self).contains("PORT ") {
                        let next = try await Stream.Laws.read(once: &reader, maximum: 4096)
                        said += next.bytes.map { UInt8(bitPattern: $0) }
                        ended = next.ended
                    }
                    answer.yield(said)
                    try await child.exited()
                    await reader.close()
                }
            }
            var iterator = answers.makeAsyncIterator()
            let output = await iterator.next() ?? []
            guard output.last == UInt8(ascii: "\n"), String(decoding: output, as: UTF8.self).contains("PORT ") else {
                throw Unavailable(output: String(decoding: output, as: UTF8.self))
            }
            let text = String(decoding: output, as: UTF8.self)
            guard let port = text.split(separator: "PORT ").last.flatMap({ UInt16($0.dropLast(), radix: 16) }) else {
                throw Unavailable(output: text)
            }
            let trust = try TLS.Trust(pem: output)
            let accepted = try await listener.accept()
            let connection = accepted.connection
            self.port = IETF.RFC.`768`.Port(port)
            self.trust = trust
            self.server = server
            self.end = consume connection
        }
    }
#endif
