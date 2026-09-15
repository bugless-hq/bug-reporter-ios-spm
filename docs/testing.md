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

Review the exported source surface before release. Every public type, property,
initializer, enum case, and method must have a concise Swift documentation
comment that reflects current behavior.

## Required behavior coverage

Tests for a release must cover:

- Multipart field names and report-type wire values
- Optional/blank email submission, supplied-email validation, clearing the email
  prefill on logout, and handles appearing only in custom attributes
- SDK-token request header and SDK-managed hosted endpoint
- Screenshot filename, MIME type, and binary multipart inclusion
- Header, URL query, and body redaction, including the 0bugs SDK token
- HTTP failure status/body handling and transport-error normalization
- Failed submission remaining open and surfacing an error
- Shake filtering and manual report presentation seams
- Localization resource availability for all 20 SDK languages and all report
  sheet keys, regional locale matching, unsupported-language fallback, and
  locale capture when the report sheet opens
- Attachment limits and diagnostic-log multipart behavior when those paths
  change

Prefer Swift Testing, behavior-oriented names, injected request senders, and
pure state reducers. Do not contact external services in package tests.
Network transport behavior uses a controllable loopback-only HTTP server.
Device UI behavior remains a manual acceptance gate and belongs in the release
handoff.

In a host app, verify restored login and sign-in prefill the report email,
editing or clearing it remains possible, and logout clears the next report's
prefill. Send an email-free report only against an API with the optional-email
migration.

For report-sheet layout changes, open the content-sized type selector, select a
report type, and verify the form fills the large sheet before and after showing
the keyboard. Scroll to the last attachment, dismiss, and reopen. The selector
height constraint must be inactive while the form's bottom constraint is active;
repeated measurements must update the same constraint rather than add new ones.

## Success sheet

Success tests cover the non-dismissal result, failure behavior, localized copy,
custom title/subtitle, and one opening haptic per controller. A simulator render
check hosts the success state in a 390 × 844 window and verifies content height
is compact. Before release, manually send a report with the keyboard visible,
verify the animated large-to-compact transition, Understood and swipe dismissal,
long translations, accessibility text sizes, and repeated presentations. Check
the rigid opening haptic on a physical device; Simulator cannot reproduce it.

The success action uses a semibold “Understood” label and accent-tinted
`glassProminent` on iOS 26 (`borderedProminent` on earlier versions). The default
subtitle is “Thanks for your report. We’ll stay in touch.” Both are translated
into all 20 SDK languages.

Success height reporting uses the measured content geometry's appearance and
size-change callbacks rather than an ancestor preference listener. Keep the
positive-height and compact-height assertions: they caught the missing callback
regression during preparation of 0.3.0. Success tests run serially because the
custom-copy check changes global reporter configuration.

## Automatic log capture checks

`AutomaticLogCaptureTests` covers fragmented UTF-8/newlines, oversized partial
lines, level/subsystem/category filters, default and disabled redaction,
count/byte limits, ordering,
disabled/reconfigured collection, and pipe forwarding/restoration using a private
descriptor. Tests never redirect the test runner's standard streams.

Before release, also exercise an app using Apple `Logger` and `print` on a
physical device: configure capture at launch, emit public and private messages,
submit twice, clear logs, disable/re-enable capture, and verify the console still
works. OSLogStore availability/retention differs from deterministic unit-test
fixtures; do not treat missing debug/private entries as guaranteed SDK failures.

## Network transport regressions

`NetworkCaptureTests` uses `LocalHTTPServer` bound to loopback on an ephemeral
port. It covers all eight header/body flag combinations against stored entries,
manual entries through the public facade, query/header/structured-body redaction,
explicit unredacted capture, negative/zero/hard limits, real metadata byte counts,
and URLSession.shared bypass.
The stream's final event is sent only after the caller receives the first event;
cancellation waits for the server to observe connection closure before attempting
another send. Both checks run with interception and native metadata integration.
A 2 MB response must arrive intact while retained body diagnostics stay at 32 bytes.

Other transport cases cover concurrent/reconfigured sessions, excluded paths,
background bypass, redirects, HTTP and transport errors, timeout, cache reuse,
cookie persistence inside one ephemeral configuration and isolation from another.
Native delegate tests exercise Basic authentication, redirect veto and cache veto.
Cache assertions wait for asynchronous URLCache storage rather than assuming it
finishes at the same instant as body delivery. Fixtures use no external endpoints.

The library's minimum deployment target remains iOS 15. Run these regressions on
both a current and older installed simulator when changing network interception.
Simulator evidence does not verify device TLS/client-certificate setups, background
restoration or every other SDK's interceptor: those integrations must use the native
metadata path and receive app-specific validation.

The success action is full-width with a semibold title, using the host accent
color and `glassProminent` on iOS 26 (`borderedProminent` on earlier systems).
The form's separate close icon remains unchanged.

## Contract changes

If a test requires changing the embedded endpoint, header, multipart field,
error code, tenant rule, file limit, or response shape, stop and coordinate the
shared contract first. Read:

- `../../../contracts/sdk-ingestion.md`
- `../../../contracts/errors.md`
- `../../../docs/agents/release-coordination.md`
