# 0bugs iOS SDK

The official Swift Package for collecting in-app bug reports and feedback with
[0bugs](https://github.com/0bugs-hq).

The SDK presents a native feedback flow, captures the current screen, includes
app and device metadata, and sends the report to the 0bugs project identified
by your project key. Reports can be opened by shaking the device or from your
own UI.

## Features

- Native report flow for bugs, suggestions, and questions
- Shake-to-report and manual presentation
- Automatic screenshot, app version, OS version, and device metadata
- User identity and custom attributes
- App logs and optional URLSession network capture
- Async text and JSON attachments
- English, Spanish, Catalan, and Ukrainian report UI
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

4. Select **Exact Version** and enter `0.0.1`.
5. Add the `ZeroBugs` product to your application target.

### Package.swift

```swift
dependencies: [
  .package(
    url: "https://github.com/0bugs-hq/bug-reporter-ios-spm.git",
    exact: "0.0.1"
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

The pilot repository is private. See the
[installation guide](docs/installation.md) for repository authentication,
environment configuration, and local development.

## Quick start

Get the iOS project key and ingestion URL from your 0bugs project settings,
then configure the SDK once during application launch:

```swift
import SwiftUI
import ZeroBugs

@main
struct ExampleApp: App {
  init() {
    if let endpoint = URL(string: "https://api.example.com/api/reports") {
      ZeroBugsReporter.configure(
        apiURL: endpoint,
        projectKey: "<ios-project-key>"
      )
    }
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
    }
  }
}
```

The endpoint must be the full report-ingestion URL ending in `/api/reports`.
The project key is sent as `X-ZeroBugs-Project-Key`; do not use an admin JWT or
an organization identifier in the SDK.

Shake the device to open the feedback flow. To expose reporting from a button
or settings screen as well:

```swift
Button("Send feedback") {
  ZeroBugsReporter.presentBugReportForm(completion: nil)
}
```

When the form opens, the SDK captures the current application window. The user
chooses the report type, enters an email and description, reviews the
screenshot, and sends the report.

## Add user context

Set known user data after sign-in so reports are easier to diagnose:

```swift
ZeroBugsReporter.set(userId: 42)
ZeroBugsReporter.set(username: "customer-handle")
ZeroBugsReporter.set(userEmail: "customer@example.com")
ZeroBugsReporter.setAttribute(key: "subscription", value: "pro")
```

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

The provider runs when the form opens. Keep it fast, return no more than three
text or JSON files, and keep the complete request below the limits configured
for your 0bugs tenant.

## Network capture

Network capture is opt-in and applies only to URLSession instances created from
a configuration you pass to the SDK:

```swift
let configuration = URLSessionConfiguration.default
var logging = NetworkLoggingConfig()
logging.excludedDomains = ["payments.example.com", "auth.example.com"]

ZeroBugsReporter.configureNetworkLogging(
  urlSessionConfig: configuration,
  loggingConfig: logging
)

let session = URLSession(configuration: configuration)
```

Common authentication headers, sensitive URL query items, and credential-shaped
body fields receive built-in redaction, but redaction is best effort. Treat all
captured fields as potentially sensitive. Exclude sensitive domains and paths,
review what your app sends, and obtain any consent required by your privacy
policy. See the [integration and privacy guide](docs/integration.md#network-capture).

## Local development

The iOS Simulator can reach an API running on the same Mac through loopback:

```swift
ZeroBugsReporter.configure(
  apiURL: URL(string: "http://127.0.0.1:3000/api/reports")!,
  projectKey: "<local-project-key>"
)
```

A physical device cannot use the Mac's `127.0.0.1`. Use the Mac's reachable LAN
address or an HTTPS development endpoint and configure the required local
network and App Transport Security permissions only for development builds.

## Documentation

- [Installation and environment setup](docs/installation.md)
- [Integration, privacy, and API examples](docs/integration.md)
- [Troubleshooting](docs/troubleshooting.md)

## SDK behavior and security

- Reports are scoped by the server-resolved project key.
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
