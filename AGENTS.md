# iOS SDK Agent Guide

This project owns the ZeroBugs Swift Package SDK.

## Read First

- Local docs: `docs/README.md`
- Shared contracts: `../../contracts/README.md`
- Root coordination: `../../AGENTS.md`

## Ownership

iOS SDK agents may edit this folder. Treat `../../contracts/` as shared read-only context unless the task explicitly includes contract work.

## Key Commands

Run from `sdks/ios/`.

| Command | Purpose |
| --- | --- |
| `swift test` | Run Swift package tests. |
| `swift build` | Build the package. |

Use Xcode build tooling for simulator/device workflows when needed.
