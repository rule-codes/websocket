#if Client && Server && !os(Windows)
    import IETF_RFC_6455
    import JSON

    extension Autobahn {
        struct Unexpected: Swift.Error {
            let count: Swift.Int
        }

        struct Incomplete: Swift.Error {
            let cases: Swift.Int
        }

        static let total = 517

        static func judge(as role: IETF.RFC.`6455`.Role) throws {
            var text = ""
            while let line = Swift.readLine(strippingNewline: false) { text += line }
            let cases = try JSON.parse(text)[agent].object ?? []
            guard cases.count == total else { throw Incomplete(cases: cases.count) }
            var passed = 0
            var left = 0
            var unexpected = 0
            for (name, result) in cases {
                let behavior = Swift.String(result["behavior"])
                let closing = Swift.String(result["behaviorClose"])
                let succeeded =
                    ["OK", "NON-STRICT", "INFORMATIONAL"].contains(behavior) && ["OK", "INFORMATIONAL"].contains(closing)
                switch (succeeded, Expected.all.first { $0.covers(name, as: role) }) {
                case (true, nil):
                    passed += 1

                case (false, .some(let entry)):
                    if entry.isDeliberate {
                        left += 1
                    } else {
                        Swift.print("known fault: \(name), section \(entry.section): \(entry.reason)")
                    }

                case (false, nil):
                    unexpected += 1
                    Swift.print("unlisted failure: \(name): \(behavior), close \(closing)")

                case (true, .some):
                    unexpected += 1
                    Swift.print("listed case that passes: \(name)")
                }
            }
            Swift.print("cases \(cases.count), passed \(passed), failed \(cases.count - passed - left), left out \(left)")
            guard unexpected == 0 else { throw Unexpected(count: unexpected) }
        }
    }
#endif
