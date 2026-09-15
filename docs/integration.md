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

The SDK uses the app-selected language by default. If your app offers an
in-app language picker, set a locale before opening the reporter:

```swift
ZeroBugsReporter.locale = Locale(identifier: "es")
```

Set `ZeroBugsReporter.locale = nil` to follow the app language again. The
override applies to SDK-owned report-sheet strings and locale-aware system
controls in subsequently opened sheets. The SDK provides English (`en`), Arabic
(`ar`), Catalan (`ca`), Dutch (`nl`), French (`fr`), German (`de`), Hebrew (`he`),
Italian (`it`), Japanese (`ja`), Korean (`ko`), Polish (`pl`), Portuguese (`pt`),
Brazilian Portuguese (`pt-BR`), Romanian (`ro`), Russian (`ru`), Spanish (`es`),
Thai (`th`), Turkish (`tr`), Ukrainian (`uk`), and Vietnamese (`vi`). Regional
locales such as `es_MX` use their base translation; `pt_BR` selects Brazilian
Portuguese. Unsupported languages fall back to English. Your app can continue
passing already-localized success title and
subtitle strings; those take precedence over the SDK defaults. The locale and
default success copy are captured when a sheet opens, so an existing sheet does
not change language mid-report.

Opening the reporter plays one soft haptic on supported devices. After a report
is successfully sent, the keyboard closes and the form becomes a compact,
scrollable confirmation with a large accent-colored checkmark and a Close button.
The sheet uses a content-height detent on iOS 16+ and a medium detent on iOS 15.
It stays visible until dismissed. Success callbacks still run immediately after
submission; they do not wait for Close. A failed submission keeps the form and
its fields available for retry.

Defaults are “Report submitted” (a heading without a period) and “Thanks for
helping us improve. We’ll get back to you if we need more information.” Both are
localized in all 20 SDK languages. To customize them, pass
already-localized strings from your host app on the main actor before opening
the reporter:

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

## Automatic Apple and console logs

Both automatic sources are disabled by default. Token-only initialization is
unchanged. Configure capture once during startup, before the events to collect:

```swift
var capture = LogCaptureConfiguration()
capture.collectAppleLogs = true
capture.subsystems = ["com.example.myapp"]
capture.categories = ["network", "sync"] // Empty means all categories.
capture.lookback = 300
capture.maxEntries = 200
capture.maxBytes = 256 * 1024
capture.levels = [.info, .warning, .error, .critical]
capture.redactSensitiveData = true // Default; keep enabled for normal use.
capture.filter = { message in
  message.contains("customer-profile") ? nil : message
}
// Independent opt-in for Swift print / writes to stdout and stderr:
capture.captureStandardOutput = true
capture.captureStandardError = true
ZeroBugsReporter.configureLogCapture(capture)
```

Apple Logger/os_log entries are read from the current process's OSLogStore on
a utility queue when preparing a report. This uses iOS 15+ APIs. Only entries
since capture was configured or cleared, within the lookback, are eligible.
System retention, log levels and privacy redaction affect availability; this
is not complete console history or previous-launch recovery. Private values
remain as exposed/redacted by Apple. Collection failures do not block reports.
Subsystem/category filters apply only to Apple logs. Apple default/notice map
to info and fault maps to critical; stdout maps to info and stderr to error.

Console capture redirects the process streams through pipes and forwards their
bytes to the original descriptors. It covers output after enabling capture,
subject to the producer's stdio buffering. It does not capture every logging
framework. Avoid combining it with another SDK that redirects those streams.
Output forwarding may block if the original console consumer stops reading.
Console lines are capped at 8 KB, retained messages at 4,000 characters, and
the automatic history at 750 entries/1 MB even if larger limits are requested.
Lookback is capped at one hour. Each source retains its original timestamps
where available; console timestamps reflect when bytes are consumed.

The filter executes on the capture queue before retention; return nil to omit
a message. It must be quick and must not log, call capture configuration, or
call clearAllLogs. Common credential-shaped text receives best-effort redaction
after filtering, but arbitrary sensitive prose cannot be detected automatically.
Review messages and privacy disclosures before enabling either source.

Set `redactSensitiveData = false` only when an app intentionally needs the
unmodified content exposed to the SDK and accepts that credentials and personal
data may be retained and uploaded with a report. This affects both Apple and
stdout/stderr messages; Apple's own privacy substitutions cannot be reversed.
Capture remains bounded and filtered, but the SDK provides no credential protection
in this mode. Prefer a filter that removes application-specific sensitive values.

Reconfiguration restores old stream descriptors, discards the previous automatic
history, and installs only the newly requested readers. Disable both sources by
passing `LogCaptureConfiguration()`. `clearAllLogs()` also clears automatic
history and advances the Apple collection cutoff. Existing manually added and
network logs remain in their original bounded pipeline. Automatic logs use the
same report `logs` field. Apple snapshots are not appended back to history, so
retries do not accumulate copies; a retained event can appear in separate reports.
The SDK cannot reliably identify the same message independently written to both
Apple Logger and stdout, so enabling both may capture those deliberate duplicates.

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

For the hosted service, return no more than three text or JSON attachments and
keep the complete multipart request below 20 MB. Generate diagnostics in
memory, omit secrets, and avoid files the user did not reasonably expect to
share. The current client omits the attachment collection if its combined size
exceeds 15 MB.

## Network capture

See [network capture and privacy](network-capture.md) for the recommended
metadata-only URLSession delegate, optional foreground interception, manual
entries, capture flags, byte-count semantics, redaction and explicit limitations.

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
