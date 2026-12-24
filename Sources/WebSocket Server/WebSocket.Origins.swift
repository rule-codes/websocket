#if Server && !os(Windows)
    import IETF_RFC_3986
    public import IETF_RFC_6455
    public import IETF_RFC_9110
    public import WebSocket

    extension WebSocket {
        public enum Origins: Hashable, Sendable {
            case same
            case listed(Set<IETF.RFC.`9110`.Field.Value>)
            case all
        }
    }

    extension WebSocket.Origins {
        public func accept(_ handshake: IETF.RFC.`6455`.Handshake) -> Bool {
            guard let origin = handshake.origin else { return true }
            switch self {
            case .all:
                return true

            case .listed(let origins):
                return origins.contains(origin)

            case .same:
                do throws(IETF.RFC.`3986`.Error) {
                    let origin = try IETF.RFC.`3986`.URI(origin.text)
                    return origin.host == handshake.host.host && origin.port == handshake.host.port
                } catch {
                    return false
                }
            }
        }
    }
#endif
