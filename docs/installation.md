# Installation and environment setup

## Requirements

- iOS 15 or newer
- Xcode 16.3 or newer
- Swift 6.1 or newer
- An iOS project and SDK token created in 0bugs

## Add the package with Xcode

1. Open the application project or workspace.
2. Select **File > Add Package Dependencies**.
3. Enter the repository URL:

   ```text
   https://github.com/0bugs-hq/bug-reporter-ios-spm
   ```

4. Choose **Exact Version** and enter `0.2.0` (latest published).
5. Select the `ZeroBugs` product and add it to the application target that owns
   the app lifecycle.
6. Confirm `import ZeroBugs` builds in that target.

If the repository is private, Xcode must be signed into a GitHub account with
repository access. Open **Xcode > Settings > Accounts**, add the account, and
retry package resolution. CI needs a read-only credential or GitHub App that
can clone the private repository; do not use a developer's broad personal token.

## Add the package in Package.swift

For the private pilot:

```swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
  name: "YourPackage",
  platforms: [.iOS(.v15)],
  products: [
    .library(name: "YourPackage", targets: ["YourPackage"])
  ],
  dependencies: [
    .package(
      url: "https://github.com/0bugs-hq/bug-reporter-ios-spm.git",
      exact: "0.2.0"
    )
  ],
  targets: [
    .target(
      name: "YourPackage",
      dependencies: [
        .product(
          name: "ZeroBugs",
          package: "bug-reporter-ios-spm"
        )
      ]
    )
  ]
)
```

Do not ship an app against a moving branch. Applications that intentionally
accept compatible patch releases may use an up-to-next-minor rule:

```swift
.package(
  url: "https://github.com/0bugs-hq/bug-reporter-ios-spm.git",
  .upToNextMinor(from: "0.2.0")
)
```

Pin pilot acceptance to an exact released version so evidence maps to one SDK
commit. Network-capture fixes are prepared for **0.2.1 (not yet released)**;
see the [release checklist](releases/0.2.1.md). Do not reference an unpublished
tag. For pre-release testing only, select PR #2's exact reviewed commit in
Xcode or use `.package(url: "...", revision: "<PR commit SHA>")`.

Token-only initialization does not enable network or automatic console capture.
Before enabling diagnostics, choose the [metadata-only network integration](network-capture.md).
Keep the app-owned metrics workaround when using 0.2.0; its interceptor buffers
streams and does not reliably honor capture flags.

## Configure the SDK

Configure 0bugs once per process before a report can be opened or submitted.

```swift
import ZeroBugs

ZeroBugsReporter.configure(sdkToken: "<sdk-token>")
```

The SDK manages the hosted ingestion URL. Use a dedicated SDK token for each
app and environment. The token identifies the server-side project; do not send
an organization ID, dashboard cookie, or user JWT from the SDK.

### Build-configuration example

Keep environment values outside Swift source. Add these custom keys to the
appropriate target Info.plist or generated build settings:

```xml
<key>ZeroBugsSDKToken</key>
<string>$(ZEROBUGS_SDK_TOKEN)</string>
```

Then read them during launch:

```swift
if
  let sdkToken = Bundle.main.object(
    forInfoDictionaryKey: "ZeroBugsSDKToken"
  ) as? String,
  !sdkToken.isEmpty
{
  ZeroBugsReporter.configure(sdkToken: sdkToken)
}
```

Fail closed when the SDK token is absent. Never fall back from a production
build to a staging project's token.

## Verify the integration

1. Build and launch the app.
2. Navigate to a screen that can be safely captured.
3. Shake the device. In Simulator, use **Device > Shake**.
4. Select a report type, enter an email and description, and send.
5. Open the matching iOS project in 0bugs.
6. Confirm the report metadata and screenshot render.

Also add a manual feedback button so reporting remains accessible when shake is
unavailable:

```swift
ZeroBugsReporter.presentBugReportForm(completion: nil)
```

Continue with the [integration guide](integration.md) or consult
[troubleshooting](troubleshooting.md) if the report does not arrive.
