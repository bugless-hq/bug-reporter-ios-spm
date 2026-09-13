# Network capture and privacy (0.2.1 candidate)

These APIs/fixes are in PR #2, not in the published 0.2.0 tag. Until the patch is
released, keep the SnapMyTCG-style app-owned metrics/manual logging workaround.
Token-only SDK initialization does not intercept networking.

## Recommended: native metadata-only logging

If the app has no custom delegate:

```swift
let session = URLSession(
  configuration: .ephemeral,
  delegate: ZeroBugsNetworkMetricsDelegate(),
  delegateQueue: nil
)
// Retain and reuse session in your app's networking service.
```

If the app already owns a delegate, add this callback to that delegate:

```swift
func urlSession(
  _ session: URLSession,
  task: URLSessionTask,
  didFinishCollecting metrics: URLSessionTaskMetrics
) {
  ZeroBugsReporter.logNetworkMetrics(task: task, metrics: metrics)
  // Keep the app's existing metrics handling here as well.
}
```

Do **not** call configureNetworkLogging for these sessions. The helper only
reads method, original URL, final status, timing and
transaction byte counters. It never reads headers, request bodies, streams,
response bodies or error userInfo, even if capture flags are true. With default
redaction, all URL userinfo, queries and fragments are removed before retention. Paths can still
contain customer identifiers: exclude sensitive hosts/paths or keep manually
logging an app-sanitized route template instead.

Metrics body counts sum all transactions (redirects/retries included), and
include wire transfer/content encoding and protocol framing. Cached responses
can have zero transferred bytes. Timing is Apple's task interval. The helper
records once when you invoke it: call once per task, not again at completion.
With redaction disabled, the original URL and localized task error can be stored;
metadata-only still never reads headers or bodies. It reports task.error only if
already populated at the metrics callback; for
reliable final error reporting use your app's completion callback and the
manual API below. Metrics are not promised for every failed/background task.

This integration leaves the original transport untouched: native streaming,
cancellation, redirects, custom trust/pinning, auth, cookies, cache delegates,
downloads, task priorities and connection pooling remain the app's concern.
It works alongside an app's existing delegate without forwarding/swizzling it.
Apple documents [session delegates](https://developer.apple.com/documentation/foundation/urlsession)
and [transferred response bytes](https://developer.apple.com/documentation/foundation/urlsessiontasktransactionmetrics/countofresponsebodybytesreceived).

## Optional foreground interceptor

```swift
let configuration = URLSessionConfiguration.ephemeral
configuration.timeoutIntervalForRequest = 30
var capture = NetworkLoggingConfig(
  logHeaders: false,
  logRequestBody: false,
  logResponseBody: false,
  redactSensitiveData: true, // Default; keep enabled for normal use.
  maxBodySize: 4096
)
capture.excludedDomains = ["auth.example.com", "payments.example.com"]
capture.excludedPaths = ["/v1/account/export"]
ZeroBugsReporter.configureNetworkLogging(
  urlSessionConfig: configuration, loggingConfig: capture
)
let session = URLSession(configuration: configuration)
```

Configure the caller's timeout, cookie/cache stores and other policies **before**
calling configureNetworkLogging. An immutable copy is used by the forwarding
session, with ZeroBugs protocols removed. No global URLProtocol registration,
on-wire tagging header or global logging configuration is used. Changing another
configuration cannot change an existing session's capture policy.

The interceptor forwards response headers and every data chunk as they arrive.
Cancellation cancels its forwarding task and invalidates its session; a lifecycle
barrier prevents later client callbacks and duplicate terminal notifications.
Redirects are handed back to the outer URLSession and recorded per hop.
HTTP failure statuses remain HTTP responses, not transport errors.

The inner session owns normal HTTP cache decisions using the supplied URLCache;
the outer protocol layer does not duplicate cache storage. Caller cookie and
credential stores, ephemeral configuration and timeout/policy settings are
copied rather than replaced with default shared stores.

### Capture controls and bounds

- Headers default on for compatibility; set logHeaders to false for metadata-only
  interceptor entries. Request and response bodies both default **off**.
- Disabled fields are omitted, not empty strings or placeholders. Diagnostic
  body data is not read/retained/parsed/formatted when its flag is off.
- Response retention is at most maxBodySize bytes (hard ceiling 10,000); delivered
  bytes are counted independently. Zero/negative limits disable body retention.
  Complete small bodies are sanitized. Oversized/incomplete bodies store only
  a bounded omission marker; malformed JSON and non-text bodies are omitted.
  The full response is never accumulated by the interceptor.
- Request Data bodies are inspected only with explicit opt-in and within the
  same bound (using the originating task's Data body when URLSession exposes
  only a stream on the protocol request). Request InputStreams are never consumed
  for diagnostics; if no Data body is available, the request-body field is omitted.
- With default redaction, JSON credential fields are redacted recursively,
  including password-prefixed keys and non-string values.
  Common auth/cookie/key headers are redacted independently of body flags.
  Queries, fragments and URL credentials are removed. Error logs retain
  only a numeric code, never localizedDescription or userInfo.
- Header count/value length, URL length and error length respect configured
  limits with hard ceilings of 50/500/2,000/1,000. Negative limits become zero.
- Interceptor responseSize counts decoded bytes delivered, requestSize uses
  the forwarding task's sent count. Unlike metrics wire counts these do not
  claim to measure framing/compression overhead or captured sample length.
- Logs use the existing bounded 750-entry report history and unchanged wire fields.

Redaction is controlled independently from field capture. Advanced integrators
can set `redactSensitiveData: false` to retain captured URLs, header values,
bodies and localized transport errors without SDK credential redaction:

```swift
var capture = NetworkLoggingConfig(
  logHeaders: true,
  logRequestBody: true,
  logResponseBody: true,
  redactSensitiveData: false
)
```

This deliberately exposes URL credentials, query strings, fragments,
Authorization/Cookie values, password/token fields and potentially personal data.
Bounds and capture flags still apply, but the SDK provides no secret protection.
Use only for controlled diagnostics with appropriate disclosure, access controls
and retention; never enable it merely to troubleshoot production customer traffic.

When enabled, redaction is best effort, not a personal-data detector. Arbitrary text, custom
header values and paths can contain private content. Audit sample reports and
privacy disclosures before enabling any payload capture. Do not use captures
for regulated/sensitive endpoints solely on the strength of this sanitizer.

### Interceptor limitations

URLProtocol cannot transparently proxy the app's session/task delegates. Use the
metadata-only integration for custom TLS trust/certificate pinning, client
certificates, authentication challenge handlers, streamed/replayable uploads,
background sessions, WebSockets, download resume data, cache delegate vetoes,
or task metrics/progress whose original transport identity matters. Default
URLSession authentication handling still applies; custom app challenge handlers
are not forwarded. Background configurations are left uninstrumented.

Each intercepted request uses an internal data task/session. Connection pooling,
task priority/suspend behavior, transport metrics and delegate callback identity
are not equivalent to a native app-owned session. Basic redirects are supported,
but custom redirect policies should use native metrics. Do not combine with
another intercepting SDK without testing protocol ordering.

Session-local protocol identity requires one dynamically allocated Objective-C
class and immutable configuration snapshot per enable call. These live until
process exit (including references to configured stores). Configure a small
number of long-lived sessions once, **never per request**. Disabling removes the
protocol only from the supplied configuration for future sessions; invalidate
already-created sessions yourself. Reconfiguring creates a new identity and
does not mutate sessions already in use.

## Manual metadata and custom stacks

```swift
ZeroBugsReporter.logNetworkRequest(
  request: NetworkRequest(
    timestamp: startedAt, method: "POST", url: "/v1/route-template",
    headers: nil, body: nil, size: actualSentBodyBytes
  ),
  response: NetworkResponse(
    body: Data(), taskDuration: elapsedSeconds, statusCode: statusCode,
    headers: [:], size: actualReceivedBodyBytes, error: transportError
  ),
  loggingConfig: NetworkLoggingConfig(logHeaders: false)
)
```

Use values from the app's completed task/transport, not guessed body sizes.
The supplied sizes and duration are preserved even with no payloads. Manual
body logging also requires explicit flags in 0.2.1. Disabled fields are stripped
and enabled fields are processed/bounded synchronously before asynchronous storage;
the storage queue never retains the caller's original request/response `Data`
buffers. When redaction is disabled, the processed string values may still contain
all captured content.
The SDK cannot undo sensitive
data the caller read before invoking it; omit that data at the source.
