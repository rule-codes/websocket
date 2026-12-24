public import IETF_RFC_6455
public import Random

extension WebSocket {
    public enum Failure: Swift.Error, Hashable, Sendable {
        case violation(IETF.RFC.`6455`.Violation)
        case lost
        case silent
        case closed
        case cancelled
        case random(Random.Error)
    }
}
