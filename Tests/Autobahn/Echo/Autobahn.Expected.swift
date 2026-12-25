#if Client && Server && !os(Windows)
    import IETF_RFC_6455

    extension Autobahn {
        struct Expected {
            let group: Swift.String

            let roles: Swift.Set<IETF.RFC.`6455`.Role>

            let section: Swift.String

            let reason: Swift.String

            let isDeliberate: Swift.Bool

            func covers(_ name: Swift.String, as role: IETF.RFC.`6455`.Role) -> Swift.Bool {
                roles.contains(role) && (name == group || name.hasPrefix("\(group)."))
            }

            static let all: [Self] = ["12", "13"].map { group in
                Self(
                    group: group,
                    roles: [.client, .server],
                    section: "9",
                    reason: "no extension is offered or accepted, so permessage-deflate (RFC 7692) is absent",
                    isDeliberate: true
                )
            }
        }
    }
#endif
