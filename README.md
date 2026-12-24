# websocket

A WebSocket connection over any open byte stream, for a server and for a client.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/websocket", branch: "main")`
- `.product(name: "WebSocket", package: "websocket")`
- `.product(name: "WebSocket Client", package: "websocket")`, which needs `traits: ["Client"]` on the `.package` line
- `.product(name: "WebSocket Server", package: "websocket")`, which needs `traits: ["Server"]` on the `.package` line

## Products

- `WebSocket` (library)
- `WebSocket Client` (library)
- `WebSocket Server` (library)

## Traits

- `Client`
- `Server`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27
