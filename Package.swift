// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "websocket",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "WebSocket", targets: ["WebSocket"]),
        .library(name: "WebSocket Client", targets: ["WebSocket Client"]),
        .library(name: "WebSocket Server", targets: ["WebSocket Server"]),
    ],
    traits: [
        .trait(name: "Client", description: "WebSocket Client: opens an address of ws or wss, over socket, tls and RFC 9112"),
        .trait(name: "Server", description: "WebSocket Server: the answer of HTTP Server that hands a connection to WebSocket"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
        .package(url: "https://github.com/rule-codes/async", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/clock", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/domain-name-system",
            branch: "main",
            traits: [
                .defaults,
                .trait(name: "ISO_9945", condition: .when(traits: ["Client"])),
                .trait(name: "IETF_RFC_3986", condition: .when(traits: ["Client"])),
            ]
        ),
        .package(url: "https://github.com/rule-codes/either", branch: "main"),
        .package(url: "https://github.com/rule-codes/http", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/http-server",
            branch: "main",
            traits: [
                .defaults,
                .trait(name: "Socket", condition: .when(traits: ["Server"])),
            ]
        ),
        .package(url: "https://github.com/rule-codes/ietf-rfc-1035", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-1123", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3986", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-6455", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-768", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9110", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/ietf-rfc-9112",
            branch: "main",
            traits: [
                .defaults,
                .trait(name: "Coder", condition: .when(traits: ["Client"])),
            ]
        ),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9525", branch: "main"),
        .package(url: "https://github.com/rule-codes/io", branch: "main"),
        .package(url: "https://github.com/rule-codes/ip-address", branch: "main"),
        .package(url: "https://github.com/rule-codes/json", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main", traits: ["Event"]),
        .package(url: "https://github.com/rule-codes/process", branch: "main", traits: ["IO"]),
        .package(url: "https://github.com/rule-codes/random", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/socket",
            branch: "main",
            traits: [
                .defaults,
                .trait(name: "Event", condition: .when(traits: ["Client", "Server"])),
                .trait(name: "IPAddress", condition: .when(traits: ["Client"])),
            ]
        ),
        .package(url: "https://github.com/rule-codes/stream", branch: "main"),
        .package(url: "https://github.com/rule-codes/tls", branch: "main"),
    ],
    targets: [
        .target(
            name: "WebSocket",
            dependencies: [
                .product(name: "Async Promise", package: "async"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Clock Concurrency", package: "clock"),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "Random", package: "random"),
                .product(name: "Stream", package: "stream"),
                .product(name: "Product Macro", package: "product"),
            ]
        ),
        .target(
            name: "WebSocket Client",
            dependencies: [
                .target(name: "WebSocket"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Client"])),
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Client"])),
                .product(name: "Domain Name System", package: "domain-name-system", condition: .when(traits: ["Client"])),
                .product(name: "Domain Name System IETF RFC 3986", package: "domain-name-system", condition: .when(traits: ["Client"])),
                .product(name: "Domain Name System ISO 9945", package: "domain-name-system", condition: .when(traits: ["Client"])),
                .product(name: "Either", package: "either", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 1035", package: "ietf-rfc-1035", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 1123", package: "ietf-rfc-1123", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 768", package: "ietf-rfc-768", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 9112", package: "ietf-rfc-9112", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 9525", package: "ietf-rfc-9525", condition: .when(traits: ["Client"])),
                .product(name: "IO", package: "io", condition: .when(traits: ["Client"])),
                .product(name: "IP Address", package: "ip-address", condition: .when(traits: ["Client"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Client"])),
                .product(name: "Random", package: "random", condition: .when(traits: ["Client"])),
                .product(name: "Socket", package: "socket", condition: .when(traits: ["Client"])),
                .product(name: "Socket Event", package: "socket", condition: .when(traits: ["Client"])),
                .product(name: "Socket IP Address", package: "socket", condition: .when(traits: ["Client"])),
                .product(name: "Stream", package: "stream", condition: .when(traits: ["Client"])),
                .product(name: "TLS", package: "tls", condition: .when(traits: ["Client"])),
            ]
        ),
        .target(
            name: "WebSocket Server",
            dependencies: [
                .target(name: "WebSocket"),
                .product(name: "HTTP", package: "http", condition: .when(traits: ["Server"])),
                .product(name: "HTTP Server", package: "http-server", condition: .when(traits: ["Server"])),
                .product(name: "HTTP Server Socket", package: "http-server", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110", condition: .when(traits: ["Server"])),
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Server"])),
            ]
        ),
        .executableTarget(
            name: "websocket-autobahn",
            dependencies: [
                .target(name: "WebSocket"),
                .target(name: "WebSocket Client"),
                .target(name: "WebSocket Server"),
                .product(name: "HTTP", package: "http", condition: .when(traits: ["Server"])),
                .product(name: "HTTP Server", package: "http-server", condition: .when(traits: ["Server"])),
                .product(name: "HTTP Server Socket", package: "http-server", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Client", "Server"])),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455", condition: .when(traits: ["Client", "Server"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Client", "Server"])),
                .product(name: "TLS", package: "tls", condition: .when(traits: ["Client"])),
            ],
            path: "Tests/Autobahn/Echo"
        ),
        .testTarget(
            name: "WebSocket Tests",
            dependencies: [
                .target(name: "WebSocket"),
                .product(name: "Async Promise", package: "async"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Clock Concurrency", package: "clock"),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455"),
                .product(name: "Random", package: "random"),
                .product(name: "Stream", package: "stream"),
                .product(name: "Stream Test Support", package: "stream"),
            ]
        ),
        .testTarget(
            name: "WebSocket Client Tests",
            dependencies: [
                .product(name: "Async Promise", package: "async", condition: .when(traits: ["Client"])),
                .product(name: "Thread Event Stream", package: "thread", condition: .when(platforms: [.linux], traits: ["Client"])),
                .target(name: "WebSocket"),
                .target(name: "WebSocket Client"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Client"])),
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Client"])),
                .product(name: "Either", package: "either", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455", condition: .when(traits: ["Client"])),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110", condition: .when(traits: ["Client"])),
                .product(name: "IO", package: "io", condition: .when(traits: ["Client"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Client"])),
                .product(name: "Process", package: "process", condition: .when(platforms: [.linux], traits: ["Client"])),
                .product(name: "Random", package: "random", condition: .when(traits: ["Client"])),
                .product(name: "Socket", package: "socket", condition: .when(traits: ["Client"])),
                .product(name: "Socket Event", package: "socket", condition: .when(traits: ["Client"])),
                .product(name: "Stream", package: "stream", condition: .when(traits: ["Client"])),
                .product(name: "Stream Test Support", package: "stream", condition: .when(traits: ["Client"])),
                .product(name: "TLS", package: "tls", condition: .when(traits: ["Client"])),
            ]
        ),
        .testTarget(
            name: "WebSocket Server Tests",
            dependencies: [
                .target(name: "WebSocket"),
                .target(name: "WebSocket Client"),
                .target(name: "WebSocket Server"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Server"])),
                .product(name: "HTTP", package: "http", condition: .when(traits: ["Server"])),
                .product(name: "HTTP Server", package: "http-server", condition: .when(traits: ["Server"])),
                .product(name: "HTTP Server Socket", package: "http-server", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 6455", package: "ietf-rfc-6455", condition: .when(traits: ["Server"])),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110", condition: .when(traits: ["Server"])),
                .product(name: "IO", package: "io", condition: .when(traits: ["Server"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Server"])),
                .product(name: "Socket", package: "socket", condition: .when(traits: ["Server"])),
                .product(name: "Socket Event", package: "socket", condition: .when(traits: ["Server"])),
                .product(name: "Stream", package: "stream", condition: .when(traits: ["Server"])),
                .product(name: "TLS", package: "tls", condition: .when(traits: ["Client"])),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
