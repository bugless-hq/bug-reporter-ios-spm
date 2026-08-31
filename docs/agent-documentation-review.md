# Agent documentation structure review

Reviewed: 2026-09-01.

## Findings and improvements

| Finding | Improvement | Status |
| --- | --- | --- |
| The SDK guide linked the root generally but did not route contract, privacy, release, or pilot tasks to the authoritative project documents. | Add an instruction-routing table to `AGENTS.md` with direct root contract, security, release, handoff, and pilot links. | Implemented |
| Customer integration docs and maintainer instructions were presented as one flat list. | Split `docs/README.md` into integrator, maintainer, and project-authority sections. | Implemented |
| There was no release runbook for a private Swift package. | Add `docs/releasing.md` with semantic version, authorization, verification, immutable-tag, and private-access rules. | Implemented |
| Required tests were named in `AGENTS.md`, but there was no durable coverage map or guidance for test seams. | Add `docs/testing.md` and link it from `AGENTS.md`. | Implemented |
| Installation and troubleshooting still instructed pilot consumers to follow `main`. | Pin pilot documentation to the exact `0.0.1` release. | Implemented |
| The root iOS reference used stale lowercase source paths and retained already-decided package/minimum-version questions. | Correct the root reference and record the private pilot baseline. | Implemented in the platform workspace |
| The private SDK repository has no automated GitHub Actions gate. | Add a macOS workflow that runs the simulator tests and generic simulator build before future tags. | Proposed after `0.0.1` |
| Test coverage is currently concentrated in one file. | Split tests by request, multipart, redaction, UI state, and localization once the suite grows beyond the pilot set. | Proposed |
| Public API compatibility is described in prose but has no generated API baseline. | Add an API-diff check before the first non-pilot release. | Proposed |

## Ownership boundary

- The SDK repository owns public Swift APIs, package resources, integrator
  documentation, tests, version tags, and private consumer guidance.
- The contracts repository owns ingestion and error wire behavior.
- The platform root owns release authority, production safety, and the Oli
  pilot acceptance record.
- The Oli repository owns its dependency rule, release configuration, privacy
  disclosure, application build, and physical-device acceptance.

This review does not authorize CI changes, repository visibility changes, app
publishing, or production configuration changes.
