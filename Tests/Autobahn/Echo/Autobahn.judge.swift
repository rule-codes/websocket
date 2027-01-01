#if Client && Server && !os(Windows)
    import JSON

    extension Autobahn {
        struct Unexpected: Swift.Error {
            let count: Swift.Int
        }

        struct Incomplete: Swift.Error {
            let cases: Swift.Int
        }

        static let total = 517

        static let compression = ["12.", "13."]

        static func judge() throws {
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
                let isCompression = compression.contains { name.hasPrefix($0) }
                switch (succeeded, isCompression) {
                case (true, false):
                    passed += 1

                case (false, true) where behavior == "UNIMPLEMENTED":
                    left += 1

                case (false, _):
                    unexpected += 1
                    Swift.print("unexpected failure: \(name): \(behavior), close \(closing)")

                case (true, true):
                    unexpected += 1
                    Swift.print("compression case that passes: \(name)")
                }
            }
            Swift.print("cases \(cases.count), passed \(passed), failed \(cases.count - passed - left), left out \(left)")
            guard unexpected == 0 else { throw Unexpected(count: unexpected) }
        }
    }
#endif
