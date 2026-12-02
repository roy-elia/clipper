![CI](https://github.com/roy-elia/clipper/actions/workflows/ci.yml/badge.svg)

# Clipper

A macOS menu-bar clipboard manager with pinboards, a Paste Stack and a local MCP server, written in Swift 6.

**[▶ Try the live demo](https://roy-elia.github.io/?demo=clipper)** (a simulation that runs in the browser, no Mac needed; the app itself needs macOS) · [Demo walkthrough](#live-demo) · More projects: [roy-elia.github.io](https://roy-elia.github.io)

## At a glance

| | |
|---|---|
| **What it is** | A Mac clipboard manager: searchable clipboard history, pinboards, a queue for pasting clips in order, and a local server that lets AI tools search your clips |
| **Why it is interesting** | It is built around privacy: clips that look like passwords or API keys are flagged and kept away from AI tools and sync, and the AI server only answers this Mac, with a token |
| **Built with** | Swift 6, AppKit and SwiftUI, Model Context Protocol (MCP), CloudKit sync, Apple's FoundationModels |
| **Quality** | 102 automated tests, run in CI on every pull request and on `main`, plus a headless end-to-end self-test |
| **See it** | [Live demo](https://roy-elia.github.io/?demo=clipper) (in the browser, no Mac needed) · [Screenshots](#screenshots) · [Build and run](#build-run-and-test) |

## Screenshots

<a href="https://roy-elia.github.io/?demo=clipper"><img src="docs/screenshots/demo.gif" alt="Clipper demo: the clipboard panel's cards, with clips dragged out of the panel and onto a pinboard" width="640"></a>

<img src="docs/screenshots/panel.png" alt="The clipboard panel: search field, pinboard segmented control and a two-column grid of cards with a hidden secret, rich text, files, an image and code" width="50%">

<p>
  <img src="docs/screenshots/paste-stack.png" alt="Paste Stack queue" width="45%">
  <img src="docs/screenshots/ai-tools.png" alt="AI Tools settings with the local MCP address" width="52%">
</p>

The animation is the recording from the portfolio demo; click it to try the demo. The stills are rendered by the app itself with `.build/debug/Clipper --snapshot <dir>`.

## Live demo

**[Open the demo](https://roy-elia.github.io/?demo=clipper)**. It runs in the browser, so you don't need a Mac. It is an interactive recreation of Clipper, modelled on the Swift app, and the row of steps under the laptop guides you through it.

1. **Copy and paste.** Click **Copy** next to "Ship the sticky cart today". Open Clipper's shelf with ⇧⌘V (or the clip icon in the menu bar) and click the card: it pastes after "Title:" in Paste here.txt. Do the same with the link and the colour.
2. **Copy a secret.** Copy the API key on the last line. Clipper spots it as you copy: on the shelf it becomes a locked card, masked ••••.
3. **Organise.** Click **+** on the shelf to make a pinboard and drag a card onto its tab. Right-click cards › **Add to Paste Stack**, close the shelf, then press ⇧⌘C to paste them one at a time, in order.
4. **Ask Claude.** Pick a question in the panel on the right, such as "What did I copy last?". Claude reads your clips through Clipper's MCP server and never gets the secret. Claude's side is scripted; the answers are built from the clips on screen.
5. **Watch the real app.** Click **Watch the real app** for a screen recording of Clipper on a Mac, in chapters: copy, open the shelf, the card for each kind of clip, pinboards and the Paste Stack.

If Clipper is installed on your Mac, it catches ⇧⌘V before the browser does; use ⌃⇧V in the demo instead.

## Features

- Clipboard history in a compact menu-bar panel with search, pinboard tabs and a card grid (opens with Shift-Command-V), stored on disk with owner-only file permissions.
- Pinboards for organising clips.
- Paste Stack: an ordered first-in, first-out queue of clips pasted one after another.
- Secret detection: clips that look like credentials are flagged and kept out of MCP responses and sync (see Security).
- Optional on-device language-model check for ambiguous clips, via Apple's FoundationModels framework, when available.
- AppleScript support through `Resources/Clipper.sdef` (latest clip, clip at index, clip count, add clip, create pinboard).
- MCP server so AI tools can search and manage clips (see MCP below).
- Sync through a `SyncTransport` protocol with last-writer-wins merging. The CloudKit transport only works in a signed
  build that has an iCloud container entitlement; unsigned local builds do not sync.
- `--selftest` (headless end-to-end checks on a private pasteboard) and `--snapshot <dir>` (renders every screen to PNG).

## Architecture

| Target | Kind | Role |
|---|---|---|
| `DropCore` | library | Clip model, history store, pinboards, Paste Stack, secret detector, HTTP gate, MCP handler, sync logic |
| `Clipper` | executable | AppKit/SwiftUI app: panel UI, pasteboard monitor, hotkeys, MCP listener, CloudKit transport, scripting |
| `clipper-mcp-stdio` | executable | Bridge that lets stdio-only MCP clients talk to the HTTP server |
| `DropCoreTests` | tests | Unit tests for `DropCore` |

```mermaid
flowchart LR
    Client[AI tool] -->|stdio| Bridge[clipper-mcp-stdio]
    Bridge -->|HTTP POST /mcp| Server
    Client2[HTTP MCP client] -->|HTTP POST /mcp| Server
    subgraph App[Clipper app]
        Server[MCPServer + HTTPGate] --> Handler[MCPHandler]
        Handler --> Store[(HistoryStore)]
        UI[Panel UI + pasteboard monitor] --> Store
        Store <--> Sync[Sync] --> Transport[SyncTransport]
    end
    Transport --> CK[CloudKitTransport]
```

Logic that does not need AppKit lives in `DropCore` so it can be unit-tested. `Sync` talks to storage only
through the `SyncTransport` protocol (`push` and `pull(since:)`), which keeps CloudKit out of the tests.

## Security notes

- The MCP server is off until enabled in Settings. It listens on loopback only (`requiredInterfaceType = .loopback`)
  at `127.0.0.1:47821`.
- Every request needs `Authorization: Bearer <token>`. Tokens are compared in constant time. The token file is
  written with `0600` permissions.
- `HTTPGate` also rejects requests whose `Host` header is not `127.0.0.1`, `localhost` or `[::1]` on the server port,
  and any `Origin` that is not loopback, as a guard against DNS rebinding and browser-originated requests.
  It accepts only `POST /mcp`, caps bodies at 1,000,000 bytes and rejects `Transfer-Encoding`.
- `SecretDetector` is rule-based and local: private-key blocks, AWS key IDs, common API-token prefixes, JWTs,
  bearer values, `password=`-style assignments, card numbers (checked as card numbers) and long high-entropy tokens.
  It is heuristic, so it can miss secrets and flag harmless text.
- Clips flagged as secrets are withheld from MCP search and read results and are not pushed through sync.
  Unpinned secret clips can be purged after a time limit.

## Requirements

- macOS 14 or later (`platforms: [.macOS(.v14)]`)
- Swift tools 6.0 (`swift-tools-version:6.0`)
- The FoundationModels-based check needs an OS and device that provide it; the rest of the app does not.

## Build, run and test

```sh
swift build && .build/debug/Clipper          # menu-bar app, ⇧⌘V opens the panel
scripts/test.sh                              # unit tests (fails if none ran); 102 tests at last run
.build/debug/Clipper --selftest              # headless end-to-end checks
.build/debug/Clipper --snapshot <dir>        # renders every screen to PNG
```

`scripts/test.sh` passes Swift Testing framework paths from the Command Line Tools to `swift test`.

## MCP

Settings → "Let AI tools use my clips" starts a loopback-only server at `http://127.0.0.1:47821/mcp`.
Every request needs `Authorization: Bearer <token>` (copy it from Settings; stored 0600 in
`~/Library/Application Support/Clipper/mcp-token`). Tools: search, read_item, create_item, update_item,
delete_item, list_pinboards, create_pinboard, rename_pinboard, delete_pinboard, add_item_to_pinboard,
remove_item_from_pinboard.

For stdio clients:
```json
{ "mcpServers": { "clipper": {
  "command": "/path/to/.build/debug/clipper-mcp-stdio",
  "env": { "MCP_URL": "http://127.0.0.1:47821/mcp", "MCP_TOKEN": "<token>" } } } }
```

## Licence

MIT. See [LICENSE](LICENSE).
