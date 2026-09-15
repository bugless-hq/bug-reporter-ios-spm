# 0bugs iOS SDK documentation

## Integrator documentation

- [Installation and environment setup](installation.md): Xcode and
  `Package.swift` installation, private-repository access, SDK-token
  configuration, and integration verification.
- [Integration and privacy](integration.md): reporting entry points, user
  context, logs, attachments, network capture, data lifecycle, and public API
  examples.
- [Troubleshooting](troubleshooting.md): package resolution, connectivity,
  project-key errors, missing reports, screenshots, and logs.
- [Network capture and privacy](network-capture.md): native metrics integration,
  interceptor limits, streaming/cancellation, capture policy and byte counts.
- [0.3.0 release notes](releases/0.3.0.md): success confirmation, diagnostics,
  migration, verification, and rollback.
- [0.3.2 release notes](releases/0.3.2.md): report UI localization, locale
  override, verification, and rollback.

## Maintainer documentation

- [Testing](testing.md): required simulator gates and the behavior coverage
  expected for ingestion, privacy, screenshots, and failure handling.
- [Releasing](releasing.md): private-repository semantic versioning, release
  order, verification, tag creation, and consumer handoff.

## Project-level authority

- [`../../../AGENTS.md`](../../../AGENTS.md) owns workspace coordination and safety.
- [`../../../contracts/sdk-ingestion.md`](../../../contracts/sdk-ingestion.md) owns
  ingestion compatibility.
- [`../../../contracts/errors.md`](../../../contracts/errors.md) owns shared error
  behavior.
- [`../../../docs/agents/release-coordination.md`](../../../docs/agents/release-coordination.md)
  owns cross-repository release order and authority.
The shared ingestion behavior is defined by the 0bugs platform contract. The
iOS SDK sends multipart reports to `POST /api/reports` using
`X-ZeroBugs-Project-Key`; it never uses dashboard authentication as SDK
authority.
