# 0bugs iOS SDK

The official Swift Package for collecting in-app bug reports and feedback with
[0bugs](https://github.com/0bugs-hq).

The SDK presents a native feedback flow, captures the current screen, includes
app and device metadata, and sends the report to the 0bugs project identified
by your SDK token. Reports can be opened by shaking the device or from your
own UI.

## Features

- Native report flow for bugs, suggestions, and questions
- Shake-to-report and manual presentation
- Automatic screenshot, app version, OS version, and device metadata
- User identity and custom attributes
- App logs and optional URLSession network capture
- Async text and JSON attachments
- Report UI translated into 20 languages, including Arabic, Hebrew, and Brazilian Portuguese
- No third-party package dependencies

## Requirements

- iOS 15 or newer
- Xcode 16.3 or newer
- Swift 6.1 or newer

## Installation

### Xcode

1. Open your project in Xcode.
2. Select **File > Add Package Dependencies**.
3. Enter:

   ```text
   https://github.com/0bugs-hq/bug-reporter-ios-spm
   ```

4. Select **Exact Version** and enter `0.3.0`.
5. Add the `ZeroBugs` product to your application target.

### Package.swift

```swift
dependencies: [
  .package(
    url: "https://github.com/0bugs-hq/bug-reporter-ios-spm.git",
    exact: "0.3.0"
  )
],
targets: [
  .target(
    name: "YourApp",
    dependencies: [
      .product(
        name: "ZeroBugs",
        package: "bug-reporter-ios-spm"
      )
    ]
  )
]
```

If the repository is private, your GitHub account needs access. See the
[installation guide](docs/installation.md) for repository authentication,
SDK-token configuration, and integration verification.

## Quick start

Get the SDK token from your 0bugs project settings, then configure the SDK once
during application launch:

```swift
import SwiftUI
import ZeroBugs

@main
struct ExampleApp: App {
  init() {
    ZeroBugsReporter.configure(sdkToken: "<sdk-token>")
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
    }
  }
}
```

The hosted ingestion URL is managed by the SDK. The SDK token is sent as
`X-ZeroBugs-Project-Key`; do not use an admin JWT or an organization identifier
in the SDK.

Shake the device to open the feedback flow. To expose reporting from a button
or settings screen as well:

```swift
Button("Send feedback") {
  ZeroBugsReporter.presentBugReportForm(completion: nil)
}
```

When the form opens, the SDK captures the current application window. The user
chooses the report type, optionally enters an email, adds a description, reviews
the screenshot, and sends the report.

## Add user context

Set known user data after sign-in so reports are easier to diagnose:

```swift
ZeroBugsReporter.set(userId: 42)
ZeroBugsReporter.setAttribute(key: "user_handle", value: "customer-handle")
ZeroBugsReporter.set(userEmail: "customer@example.com")
ZeroBugsReporter.setAttribute(key: "subscription", value: "pro")
```

Email is optional and editable in the report form. Pass `nil` to
`set(userEmail:)` to clear its prefill. Handles are custom attributes, not
dedicated report properties.

Clear report context and captured logs when the user signs out:

```swift
ZeroBugsReporter.reset()
ZeroBugsReporter.clearAllLogs()
ZeroBugsReporter.set(gatherAttachmentsBlock: { [] })
```

Only attach identity or attributes that your privacy policy allows you to send.

## Add diagnostic logs

```swift
ZeroBugsReporter.log("Checkout opened")
ZeroBugsReporter.log("Payment request failed", level: .error)
```

The SDK keeps a bounded in-memory log history and includes it with the next
report. Never write passwords, tokens, health data, payment details, or other
sensitive values to diagnostic logs.

## Add attachments

Register an async provider when a report should include app-generated text or
JSON diagnostics:

```swift
ZeroBugsReporter.set(gatherAttachmentsBlock: {
  let data = Data("{\"syncState\":\"idle\"}".utf8)
  return [Attachment(data: data, filename: "diagnostics.json")]
})
```

The provider runs when the form opens. Keep it fast, return no more than ten
text or JSON files, and keep each file at or below 10 MB and the complete
request below 20 MB. The ten-file cap requires the updated backend

## Network capture

Prefer the metadata-only delegate: it leaves native streaming,
cancellation, cookies, caching and authentication intact and never reads
headers or bodies. With default redaction it removes URL credentials, query
strings and fragments.

```swift
let session = URLSession(
  configuration: .ephemeral,
  delegate: ZeroBugsNetworkMetricsDelegate(),
  delegateQueue: nil
)
```

If you already have a session delegate, forward its metrics callback as shown
in [network capture](docs/network-capture.md); do not replace your delegate.

For basic foreground HTTP data tasks only, opt-in interception can additionally
capture headers and explicitly enabled bodies:

```swift
let configuration = URLSessionConfiguration.default
var logging = NetworkLoggingConfig()
logging.logHeaders = false // Bodies are also off by default.
logging.excludedDomains = ["payments.example.com", "auth.example.com"]

ZeroBugsReporter.configureNetworkLogging(
  urlSessionConfig: configuration,
  loggingConfig: logging
)

let session = URLSession(configuration: configuration)
```

Common authentication headers, URL query strings, and credential-shaped
body fields receive built-in redaction, but redaction is best effort. Treat all
captured fields as potentially sensitive. Exclude sensitive domains and paths,
review what your app sends, and obtain any consent required by your privacy
policy. Redaction defaults on and can be explicitly disabled for controlled
diagnostics; doing so can retain and upload credentials and personal data.
Read the [interceptor limitations](docs/network-capture.md#interceptor-limitations)
before enabling it.

## Documentation

- [Installation and environment setup](docs/installation.md)
- [Integration, privacy, and API examples](docs/integration.md)
- [Troubleshooting](docs/troubleshooting.md)

## SDK behavior and security

- Reports are scoped by the server-resolved SDK token.
- The SDK does not send dashboard sessions or user JWTs.
- Screenshots and attachments may contain personal data; disclose and minimize
  collection appropriately.
- Revoked keys and suspended tenants cannot submit new reports.
- Failed submissions remain in the form and display an error to the user.

## Development

Run package tests in an available iOS Simulator:

```bash
bin/test-ios
```

Build without running tests:

```bash
xcodebuild \
  -scheme ZeroBugs \
  -destination 'generic/platform=iOS Simulator' \
  build
```

## License

0bugs iOS SDK is available under the terms in [LICENSE](LICENSE).
