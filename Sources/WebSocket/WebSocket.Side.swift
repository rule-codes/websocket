public import Random

extension WebSocket {
    public enum Side: Sendable {
        case client(masking: any Random.Generator)
        case server
    }
}
