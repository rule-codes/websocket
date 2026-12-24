#if Client && os(Linux)
    import IO
    import Kernel
    import Process
    import Socket
    import Socket_Event
    import Stream
    import TLS

    struct Terminator: ~Copyable {
        let port: IETF.RFC.`768`.Port

        let trust: TLS.Trust

        let process: Process.Reader

        var end: Socket.Connection?

        struct Unavailable: Swift.Error {
            let output: String
        }

        static let script = """
            d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
            openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=localhost \\
              -addext subjectAltName=DNS:localhost -keyout "$d/key" -out "$d/chain" 2>/dev/null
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
            let process = try Process.Spawn.reading(
                .init(executable: "timeout", arguments: ["50", "bash", "-c", Self.script, "bash", "\(inner.port.rawValue)"], stdout: .pipe)
            )
            var output: [UInt8] = []
            while output.last != UInt8(ascii: "\n") || !String(decoding: output, as: UTF8.self).contains("PORT ") {
                let piece = try process.read(upTo: 4096)
                guard !piece.isEmpty else { throw Unavailable(output: String(decoding: output, as: UTF8.self)) }
                output += piece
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
            self.process = process
            self.end = consume connection
        }
    }
#endif
