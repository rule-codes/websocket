# websocket

A WebSocket connection over any open byte stream, for a server and for a client.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/websocket", branch: "main")`
- `.product(name: "WebSocket", package: "websocket")`
- `.product(name: "WebSocket Client", package: "websocket")`, which needs `traits: ["Client"]` on the `.package` line
- `.product(name: "WebSocket Server", package: "websocket")`, which needs `traits: ["Server"]` on the `.package` line

Module `Async` here has the same name as the one of vapor/core; to use both, write:

`.product(name: "Async", package: "core", moduleAliases: ["Async": "VaporAsync"])`

Module `Either` here has the same name as the one of pointfreeco/swift-prelude; to use both, write:

`.product(name: "Either", package: "swift-prelude", moduleAliases: ["Either": "PointFreeEither"])`

Module `Lazy` here has the same name as the one of guillermomuntaner/Burritos; to use both, write:

`.product(name: "Burritos", package: "Burritos", moduleAliases: ["Lazy": "BurritosLazy"])`

Module `Storage` here has the same name as the one of supabase/supabase-swift; to use both, write:

`.product(name: "Storage", package: "supabase-swift", moduleAliases: ["Storage": "SupabaseStorage"])`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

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

## Interface

### WebSocket

- `WebSocket` (enum)
- `WebSocket.Connection` (struct)
- `WebSocket.Failure` (enum)
- `WebSocket.Heartbeat` (struct)
- `WebSocket.Messages` (struct)
- `WebSocket.Messages.Element` (typealias)
- `WebSocket.Messages.Failure` (typealias)
- `WebSocket.Messages.Iterator` (struct)
- `WebSocket.Settings` (struct)
- `WebSocket.Side` (enum)

### WebSocket_Client

- `WebSocket.Client` (struct)
- `WebSocket.Client.Error` (enum)

### WebSocket_Server

- `WebSocket.Origins` (enum)
