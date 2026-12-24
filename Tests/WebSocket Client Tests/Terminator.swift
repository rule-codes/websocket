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
            exec 3<>"/dev/tcp/127.0.0.1/$2"
            timeout 50 openssl s_server -accept "127.0.0.1:$1" -naccept 1 -tls1_3 -quiet -cert "$d/chain" -key "$d/key" \\
              <&3 >&3 2>/dev/null &
            exec 3>&-
            until grep -q "0100007F:$(printf %04X "$1") 00000000:0000 0A" /proc/net/tcp; do
              kill -0 $! || exit 1
              sleep 0.01
            done
            echo READY
            wait
            """

        init(io: IO<Socket.Capabilities>) async throws {
            let spare = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let port = try Self.port(of: spare)
            await spare.close()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            let inner = try Self.port(of: listener)
            let process = try Process.Spawn.reading(
                .init(executable: "bash", arguments: ["-c", Self.script, "bash", "\(port.rawValue)", "\(inner.rawValue)"], stdout: .pipe)
            )
            var output: [UInt8] = []
            while !String(decoding: output, as: UTF8.self).contains("READY\n") {
                let piece = try process.read(upTo: 4096)
                guard !piece.isEmpty else { throw Unavailable(output: String(decoding: output, as: UTF8.self)) }
                output += piece
            }
            let trust = try TLS.Trust(pem: output)
            let accepted = try await listener.accept()
            let connection = accepted.connection
            self.port = port
            self.trust = trust
            self.process = process
            self.end = consume connection
        }

        static func port(of listener: borrowing Socket.Listener) throws -> IETF.RFC.`768`.Port {
            guard case .ipv4(let address)? = try listener.address else { throw Unavailable(output: "no address") }
            return address.port
        }
    }
#endif
