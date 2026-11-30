---
owner: roy-elia
status: active
last_updated: 2026-11-30
source_of_truth: local
tags: [architecture]
---
# Clipper architecture

How the code fits together, written from a static reading of `main` on 2026-11-30. Nothing was built or run. Update this file in place when a component, data flow or invariant changes.

## Targets
| Target | Path | Role |
|---|---|---|
| `DropCore` | `Sources/DropCore/` | History store, capture rules, search ranking, sync model, MCP handling |
| `Clipper` | `Sources/Clipper/` | Menu-bar app: monitor, shelf UI, paste, integrations |
| `clipper-mcp-stdio` | `Sources/clipper-mcp-stdio/` | Forwards stdio MCP messages to the HTTP server |
| `DropCoreTests` | `Tests/DropCoreTests/` | Tests |

Requires macOS 14 (`Package.swift`). The on-device model features need macOS 26.

## Clip flow
1. Capture: `PasteboardMonitor.swift` polls the pasteboard, records the front app as the source and applies `CaptureRules.swift`.
2. Store: `HistoryStore.swift` keeps items newest first and removes duplicates by checksum.
3. Follow-ups: optional model check, link preview, Handoff, sync and Spotlight indexing.
4. Search: case-insensitive match on title and text; suggestions are ranked by `PickRanker.swift`.
5. Paste: write the pasteboard and send Command-V (`PasteInjector.swift`, needs Accessibility). The app's own writes are not captured again.

## Integrations
- MCP server: off by default, loopback only, checks Host, Origin and a per-client bearer token, and limits the request body size (`MCPServer.swift`, `HTTPGate.swift`, `MCPHandler.swift`).
- AppleScript (`Scripting.swift`), the `clipper://` URL scheme, Handoff, Spotlight and a CloudKit private database for sync.

## State
`~/Library/Application Support/Clipper/` (override with `CLIPPER_SUPPORT_DIR`): history (items, pinboards, deletions, colors), paste log, MCP clients, settings, sync state and a log file. History is unencrypted JSON with owner-only permissions. The log file location ignores the override.

## Privacy
- Concealed and transient pasteboard types, listed password apps and very large data are skipped.
- Detected secrets expire after 5 minutes by default; pinned and model-flagged clips are kept.
- Sync uses newest-wins and excludes secrets and large clips.
- Network use is opt-in link previews, CloudKit and the local MCP server.

## Invariants
- Pinned clips survive capacity and retention limits.

## Build and test
`scripts/test.sh` (fails if no tests run), `scripts/package.sh` (builds, signs with an ad-hoc fallback, verifies), `--selftest` on a private pasteboard. CI (`.github/workflows/ci.yml`) builds and tests on macOS.
