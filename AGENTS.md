# iOS SDK Agent Guide

This project owns the ZeroBugs Swift Package SDK.

## Read First

- Local docs: `docs/README.md`
- Shared contracts: `../../contracts/README.md`
- Root coordination: `../../AGENTS.md`

## Instruction Routing

| When the task involves | Read before editing |
| --- | --- |
| Report fields, authentication, status codes, or tenant behavior | `../../contracts/sdk-ingestion.md`, `../../contracts/errors.md`, and `../../docs/agents/tenancy-security.md` |
| Captured logs, screenshots, attachments, or customer data | `docs/integration.md` and `../../docs/agents/tenancy-security.md` |
| Tests or a behavioral change | `docs/testing.md` |
| A version, tag, dependency rule, push, or package release | `docs/releasing.md` and `../../docs/agents/release-coordination.md` |
| Pilot acceptance or a physical-device report | `../../docs/roadmap/oli-pilot/ios-sdk.md` and `../../docs/agents/task-handoff.md` |

## Ownership

iOS SDK agents may edit this folder. Treat `../../contracts/` as shared read-only context unless the task explicitly includes contract work.

Run `bin/agent-status` before editing. Preserve the reported dirty baseline and
inspect any overlapping diff before patching it.

## Key Commands

Run from `sdks/ios/`.

| Command | Purpose |
| --- | --- |
| `bin/test-ios` | Build and run package tests in an available iOS Simulator. |
| `xcodebuild -scheme ZeroBugs -destination 'generic/platform=iOS Simulator' build` | Build the package for iOS Simulator. |

Plain host `swift test`/`swift build` is not a valid gate because this package
imports UIKit. Use Xcode's iOS SDK through the commands above.

## SDK Safety Rules

- The SDK authenticates only with `X-ZeroBugs-Project-Key`; never send user JWTs
  or caller-selected organization/project ownership fields.
- Preserve ingestion-contract field names and error behavior. Coordinate a
  contract change before changing the wire format.
- Redact Authorization, Cookie, project keys, tokens, passwords, and sensitive
  query/body fields by default. Any public opt-out must be explicit, bounded,
  covered by tests, and documented as retaining potentially sensitive data.
- Keep the hosted ingestion URL internal to the SDK. Public configuration must
  require only the project SDK token; coordinate an SDK release when the
  embedded HTTPS endpoint changes.
- Tests must cover request construction, project-key headers, redaction,
  screenshot/log multipart fields, and server error handling.
- Every public type, property, initializer, enum case, and method must have
  concise Swift documentation comments that are updated with its behavior.
- Run `bin/test-ios` and the generic iOS Simulator build. Device-facing changes also require an Xcode
  simulator or physical-device smoke check recorded in the handoff.
- Keep the package repository private unless a task explicitly authorizes a
  visibility change. Private consumers and CI need repository-scoped read
  access; never document or commit credential values.
- Follow `docs/releasing.md` for semantic versioning. A tag must point to a
  reviewed commit that passed the required package gates.
- Do not push, tag, publish a package, or change production configuration unless
  the task explicitly authorizes it.
