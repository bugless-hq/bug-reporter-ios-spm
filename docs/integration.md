# Integration and privacy

## Present the report flow

Set the report UI accent using a SwiftUI `Color` on the main actor before
presenting a report:

```swift
ZeroBugsReporter.accentColor = .purple
// For a UIKit color: ZeroBugsReporter.accentColor = Color(uiColor: brandColor)
```

The default is blue. Each new report sheet uses the configured color for
text cursors, enabled navigation actions (including Send), and toggles.
Changing it takes effect the next time a report sheet opens.

Opening the reporter plays one soft haptic on supported devices. After a report
is successfully sent, the keyboard closes and the form becomes a compact,
scrollable confirmation with a large accent-colored checkmark and a Close button.
The sheet uses a content-height detent on iOS 16+ and a medium detent on iOS 15.
It stays visible until dismissed. Success callbacks still run immediately after
submission; they do not wait for Close. A failed submission keeps the form and
its fields available for retry.

Defaults are “Report submitted” (a heading without a period) and “Thanks for
helping us improve. You can close this window now.” Both are localized in
English, Spanish, Catalan, and Ukrainian. To customize them, pass already-localized
strings from your host app on the main actor before opening the reporter:

```swift
ZeroBugsReporter.successTitle = String(localized: "feedback.success.title")
ZeroBugsReporter.successSubtitle = String(localized: "feedback.success.subtitle")
```

Set either property to nil to restore its SDK default. Copy and accent color
are captured when each sheet is created. Haptics depend on device support and
system settings; they cannot be felt in Simulator.

After `ZeroBugsReporter.configure(sdkToken:)` runs, a device shake
automatically opens the report-type selector unless the user disabled shake
reporting from that selector.

Present the same flow from your own UI:

```swift
ZeroBugsReporter.presentBugReportForm(completion: nil)
```

Run work after a successful manual submission:

```swift
ZeroBugsReporter.presentBugReportForm {
  Task { @MainActor in
    // Update application UI or analytics.
  }
}
```

To register one callback for successful shake submissions:

```swift
ZeroBugsReporter.set(submissionCallback: {
  // This callback is Sendable; hop to MainActor for UI work.
})
```

The SDK prevents a second report sheet from being presented over an existing
0bugs sheet.

The report sheet inherits the host app's light or dark appearance. Its report
type selector and form use scrollable content so controls remain reachable on
compact screens and with larger Dynamic Type sizes. The form header stays in
place while its fields and attachments scroll, and focusing a field brings it
into view above the keyboard.

## User context

```swift
ZeroBugsReporter.set(userId: 42)
ZeroBugsReporter.setAttribute(key: "user_handle", value: "customer-handle")
ZeroBugsReporter.set(userEmail: "customer@example.com")
ZeroBugsReporter.setAttribute(key: "plan", value: "pro")
ZeroBugsReporter.setAttribute(key: "workspace", value: "mobile")
```

Email is optional. `set(userEmail:)` prefills the editable form; pass `nil` on
logout to clear it. Blank email is omitted from submissions. Handles belong in
custom attributes; there is no dedicated username API or report property.

Passing `nil` removes an attribute:

```swift
ZeroBugsReporter.setAttribute(key: "workspace", value: nil)
```

Only send context you are allowed to associate with a support report. Avoid
access tokens, session identifiers, precise location, health information, and
payment data.

On logout, clear user metadata and diagnostic state:

```swift
ZeroBugsReporter.reset()
ZeroBugsReporter.clearAllLogs()
ZeroBugsReporter.set(gatherAttachmentsBlock: { [] })
```

If the next user should have different report callbacks or attachment
providers, configure them again after login.

## Application logs

```swift
ZeroBugsReporter.log("Profile screen opened")
ZeroBugsReporter.log("Cached response used", level: .debug)
ZeroBugsReporter.log("Request failed", level: .error)
```

Available levels are `.debug`, `.info`, `.warning`, `.error`, and `.critical`.
The source filename and line are captured automatically. Logs are held in a
bounded in-memory history and added to the next report.

Clear captured logs when they are no longer relevant:

```swift
ZeroBugsReporter.clearAllLogs()
```

Treat log messages as report content. Do not log credentials or customer data
that should not be uploaded with a report.

## Attachments

The attachment provider executes asynchronously when the report form opens:

```swift
ZeroBugsReporter.set(gatherAttachmentsBlock: {
  let payload = Data("{\"queueDepth\":0}".utf8)
  return [
    Attachment(
      data: payload,
      filename: "diagnostics.json",
      mimeType: "application/json"
    )
  ]
})
```

For the hosted pilot, return no more than three text or JSON attachments and
keep the complete multipart request below 20 MB. Generate diagnostics in
memory, omit secrets, and avoid files the user did not reasonably expect to
share. The current client omits the attachment collection if its combined size
exceeds 15 MB.

## Network capture

Network capture is optional. It instruments only URLSession objects created
from a configuration passed to `configureNetworkLogging`:

```swift
let configuration = URLSessionConfiguration.default
var logging = NetworkLoggingConfig()
logging.excludedDomains = [
  "auth.example.com",
  "payments.example.com"
]
logging.excludedPaths = [
  "/v1/account/export"
]

ZeroBugsReporter.configureNetworkLogging(
  urlSessionConfig: configuration,
  loggingConfig: logging
)

let session = URLSession(configuration: configuration)
```

Configure logging before constructing the URLSession. To stop intercepting new
requests from that configuration:

```swift
ZeroBugsReporter.disableNetworkLogging(for: configuration)
```

The SDK redacts common authentication headers, sensitive URL query items, and
common credential-shaped body fields before storing captured entries. Other
fields can still be sensitive. This is best-effort protection, not a data-loss-
prevention boundary. Exclude sensitive hosts and paths, audit the captured
payloads for your API, and do not enable network capture where policy or
regulation prohibits it.

### Manual network entries

Custom network stacks can add a completed request and response pair:

```swift
let request = NetworkRequest(
  timestamp: Date(),
  method: "GET",
  url: "https://api.example.com/v1/pets",
  headers: ["Accept": "application/json"],
  body: nil,
  size: 0
)

let responseBody = Data("{\"items\":[]}".utf8)
let response = NetworkResponse(
  body: responseBody,
  taskDuration: 0.24,
  statusCode: 200,
  headers: ["Content-Type": "application/json"],
  size: Int64(responseBody.count)
)

ZeroBugsReporter.logNetworkRequest(
  request: request,
  response: response
)
```

Manual request headers and request/response bodies use the same best-effort
redaction. Treat manually supplied response headers as potentially sensitive.

## Data included in a report

Depending on configuration and user input, a report can contain:

- Description and report type
- Optional reporter email, user ID, and custom attributes
- App version and build number
- iOS version and device model identifier
- The screenshot captured when the form opened and user-added images
- Application and network logs
- App-generated attachments
- The source IP observed by the server

Screenshots, request bodies, logs, and attachments can contain personal data.
Document this collection in the host app's privacy disclosures, minimize it,
and provide an appropriate user-facing explanation before submission.

## Errors and tenant state

The report form remains open when submission fails and displays the server or
transport error. Common server responses include:

- `403`: missing, invalid, or revoked SDK token; suspended tenant; or rejected submission
- `413`: request or file exceeds configured limits
- `415`: unsupported attachment or screenshot type
- `429`: project or IP rate limit exceeded

The SDK token selects exactly one server-side project. Never add caller-
selected organization or project IDs to the report payload.
