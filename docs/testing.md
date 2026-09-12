# Testing the iOS SDK

The package imports UIKit, so macOS host `swift test` and `swift build` are not
release gates. Run tests using an iOS Simulator SDK.

## Required gates

From the SDK repository root:

```bash
bin/test-ios
xcodebuild \
  -scheme ZeroBugs \
  -destination 'generic/platform=iOS Simulator' \
  build
```

Run both commands before a tag. Record the Xcode version, selected simulator,
test count, and failures or warnings that affect consumers.

## Required behavior coverage

Tests for a release must cover:

- Multipart field names and report-type wire values
- SDK-token request header and SDK-managed hosted endpoint
- Screenshot filename, MIME type, and binary multipart inclusion
- Header, URL query, and body redaction, including the 0bugs SDK token
- HTTP failure status/body handling and transport-error normalization
- Failed submission remaining open and surfacing an error
- Shake filtering and manual report presentation seams
- Localization resource availability for English, Spanish, Catalan, and
  Ukrainian
- Attachment limits and diagnostic-log multipart behavior when those paths
  change

Prefer Swift Testing, behavior-oriented names, injected request senders, and
pure state reducers. Do not make real network calls in package unit tests.
Device UI behavior remains a manual acceptance gate and belongs in the release
handoff.

For report-sheet layout changes, open the content-sized type selector, select a
report type, and verify the form fills the large sheet before and after showing
the keyboard. Scroll to the last attachment, dismiss, and reopen. The selector
height constraint must be inactive while the form's bottom constraint is active;
repeated measurements must update the same constraint rather than add new ones.

## Automatic log capture checks

`AutomaticLogCaptureTests` covers fragmented UTF-8/newlines, oversized partial
lines, level/subsystem/category filters, redaction, count/byte limits, ordering,
disabled/reconfigured collection, and pipe forwarding/restoration using a private
descriptor. Tests never redirect the test runner's standard streams.

Before release, also exercise an app using Apple `Logger` and `print` on a
physical device: configure capture at launch, emit public and private messages,
submit twice, clear logs, disable/re-enable capture, and verify the console still
works. OSLogStore availability/retention differs from deterministic unit-test
fixtures; do not treat missing debug/private entries as guaranteed SDK failures.

## Contract changes

If a test requires changing the embedded endpoint, header, multipart field,
error code, tenant rule, file limit, or response shape, stop and coordinate the
shared contract first. Read:

- `../../../contracts/sdk-ingestion.md`
- `../../../contracts/errors.md`
- `../../../docs/agents/release-coordination.md`
