public import IETF_RFC_6455

extension IETF.RFC.`6455`.Close {
    public static let normal = plain(.normalClosure)

    public static let away = plain(.goingAway)

    static func plain(_ code: IETF.RFC.`6455`.CloseCode) -> Self {
        do throws(IETF.RFC.`6455`.Frame.Error) { return try Self(code) } catch { return Self() }
    }
}
