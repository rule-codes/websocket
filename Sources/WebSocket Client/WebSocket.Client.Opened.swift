#if Client && !os(Windows)
    import IETF_RFC_9110
    import Stream
    import WebSocket

    extension WebSocket.Client {
        struct Opened<Reader: Stream.Reader & ~Copyable, Writer: Stream.Writer & ~Copyable>: ~Copyable {
            let stream: Stream.Duplex<Stream.Prefixed<Reader>, Writer>

            let subprotocol: IETF.RFC.`9110`.Token?
        }
    }
#endif
