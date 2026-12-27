#if Client && !os(Windows)
    public import IETF_RFC_6455
    public import IETF_RFC_9110
    public import IETF_RFC_9112
    public import Random
    public import TLS
    public import WebSocket

    extension WebSocket.Client {
        public enum Error: Swift.Error {
            case address
            case field(IETF.RFC.`9110`.Field.Name)
            case random(Random.Error)
            case unresolved
            case unsupportedAddressMechanism(versionFlag: Swift.String)
            case unreachable
            case secure(TLS.Error)
            case request(IETF.RFC.`9112`.Request.Head.Error)
            case answer(IETF.RFC.`9112`.Connection.Client.Decoder.Error)
            case refused(IETF.RFC.`9110`.Status, IETF.RFC.`9110`.Message.Headers)
            case handshake(IETF.RFC.`6455`.Handshake.Error)
            case lost
            case expired
        }
    }

    extension WebSocket.Client.Error: Swift.Equatable {}
    extension WebSocket.Client.Error: Swift.Hashable {}
#endif
