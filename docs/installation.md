# Installation and environment setup

## Requirements

- iOS 15 or newer
- Xcode 16.3 or newer
- Swift 6.1 or newer
- An iOS project and project key created in 0bugs

## Add the package with Xcode

1. Open the application project or workspace.
2. Select **File > Add Package Dependencies**.
3. Enter the repository URL:

   ```text
   https://github.com/0bugs-hq/bug-reporter-ios-spm
   ```

4. Choose **Exact Version** and enter `0.0.1`.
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
      exact: "0.0.1"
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
accept compatible patch releases may use an up-to-next-major rule:

```swift
.package(
  url: "https://github.com/0bugs-hq/bug-reporter-ios-spm.git",
  from: "0.0.1"
)
```

The Oli pilot uses the exact `0.0.1` version so its acceptance evidence maps to
one SDK commit.

## Configure the SDK

Configure 0bugs once per process before a report can be opened or submitted.
The URL must include `/api/reports`:

```swift
import ZeroBugs

let endpoint = URL(string: "https://api.example.com/api/reports")!
ZeroBugsReporter.configure(
  apiURL: endpoint,
  projectKey: "<ios-project-key>"
)
```

Use a dedicated project key for each app and environment. The key identifies
the server-side project; do not send an organization ID, dashboard cookie, or
user JWT from the SDK.

### Build-configuration example

Keep environment values outside Swift source. Add these custom keys to the
appropriate target Info.plist or generated build settings:

```xml
<key>ZeroBugsAPIURL</key>
<string>https://api.example.com/api/reports</string>
<key>ZeroBugsProjectKey</key>
<string>$(ZEROBUGS_PROJECT_KEY)</string>
```

Then read them during launch:

```swift
if
  let urlString = Bundle.main.object(
    forInfoDictionaryKey: "ZeroBugsAPIURL"
  ) as? String,
  let url = URL(string: urlString),
  let key = Bundle.main.object(
    forInfoDictionaryKey: "ZeroBugsProjectKey"
  ) as? String,
  !key.isEmpty
{
  ZeroBugsReporter.configure(apiURL: url, projectKey: key)
}
```

Fail closed when either value is absent. Never fall back from a production
build to a local or staging tenant.

## Simulator setup

When the 0bugs API is running on the same Mac as the iOS Simulator, use:

```text
http://127.0.0.1:3000/api/reports
```

Keep cleartext HTTP exceptions limited to Debug builds. A hosted staging or
production endpoint should use HTTPS.

## Physical-device setup

On a physical device, `127.0.0.1` is the phone itself. To reach a server on the
development Mac:

1. Put the Mac and device on the same network.
2. Make the API listen on a reachable interface, not loopback only.
3. Use the Mac's LAN address, for example
   `http://192.168.1.20:3000/api/reports`.
4. Add a clear, user-facing `NSLocalNetworkUsageDescription` to the Debug app.
5. Configure any required Debug-only App Transport Security exception.
6. Confirm macOS firewall rules allow the API process.

Do not commit a developer's LAN address. Prefer an Xcode launch environment
variable or a local `.xcconfig` excluded from source control.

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
