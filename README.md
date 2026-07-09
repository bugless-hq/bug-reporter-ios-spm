# ZeroBugs

A comprehensive bug reporting SDK for iOS applications with network logging capabilities.

## Features

- 📝 **Unified Logging**: Combines regular logs and network requests in a single timeline
- 🔒 **Client-Side Security**: Sanitizes sensitive data before transmission
- ⚙️ **Per-Configuration Control**: Enable network logging on specific URLSession configurations
- 📱 **iOS 15+ Support**: Modern Swift concurrency and SwiftUI integration
- 🎯 **Non-Invasive**: Minimal impact on app performance and networking

## Installation

Add ZeroBugs to your project using Swift Package Manager:

```swift
.package(url: "https://github.com/your-org/zerobugs", from: "1.0.0")
```

## Quick Start

### Basic Logging

```swift
import ZeroBugs

// Log messages
ZeroBugsReporter.log("User logged in", level: .info)
ZeroBugsReporter.log("Network error occurred", level: .error)
```

### Network Logging

Enable network logging for specific URLSession configurations:

```swift
// Method 1: Enable logging on existing configuration
let config = URLSessionConfiguration.default
ZeroBugsReporter.enableNetworkLogging(for: config)
let session = URLSession(configuration: config)

// Method 2: Use convenience method to create logged session
let loggedSession = NetworkLogger.createLoggedSession()

// Method 3: Create logged session with custom configuration
let customConfig = URLSessionConfiguration.ephemeral
let customSession = NetworkLogger.createLoggedSession(configuration: customConfig)

// All requests made with these sessions will be logged
loggedSession.dataTask(with: url) { data, response, error in
    // Your network handling code
}.resume()
```

### Manual Network Logging

For custom networking implementations:

```swift
// Log a request
let requestId = ZeroBugsReporter.logNetworkRequest(
    method: "POST",
    url: "https://api.example.com/data",
    headers: ["Content-Type": "application/json"],
    body: jsonData
)

// Log the response
ZeroBugsReporter.logNetworkResponse(
    requestId: requestId,
    statusCode: 200,
    headers: responseHeaders,
    body: responseData,
    duration: 0.5
)
```

### Bug Report Submission

```swift
// Present the bug report form
ZeroBugsReporter.presentBugReportForm()

// Or submit programmatically
try await ZeroBugsReporter.submitBugReport(
    title: "App crashed on login",
    description: "The app crashes when I try to log in with my credentials",
    screenshots: [screenshot],
    userId: "user123"
)
```

## Configuration

### Network Logging Configuration

```swift
var config = NetworkLoggingConfig()
config.logHeaders = true
config.logRequestBody = true
config.logResponseBody = true
config.maxBodySize = 2048
config.excludedDomains = ["analytics.example.com"]
config.sensitiveHeaders = ["Authorization", "X-API-Key"]

ZeroBugsReporter.configureNetworkLogging(config)
```

### Shake Gesture

The SDK automatically presents the bug report form when the device is shaken. This can be customized by overriding the shake gesture handling.

## API Reference

### ZeroBugsReporter

#### Network Logging
- `enableNetworkLogging(for:)` - Enable logging for a URLSessionConfiguration
- `disableNetworkLogging(for:)` - Disable logging for a URLSessionConfiguration
- `configureNetworkLogging(_:)` - Configure global logging settings

#### Manual Logging
- `log(_:level:file:line:)` - Log a message
- `logNetworkRequest(method:url:headers:body:)` - Manually log a network request
- `logNetworkResponse(requestId:statusCode:headers:body:error:duration:)` - Manually log a network response

#### Bug Reporting
- `presentBugReportForm(prefillTitle:prefillDescription:application:)` - Present the bug report UI
- `submitBugReport(title:description:screenshots:userId:userHandle:)` - Submit a bug report programmatically

#### Log Management
- `clearLogs()` - Clear regular logs
- `clearNetworkLogs()` - Clear network logs
- `clearAllLogs()` - Clear all logs
- `getNetworkLogs()` - Retrieve network logs

### NetworkLogger

Direct access to network logging functionality:

- `NetworkLogger.enableLogging(for:)` - Enable logging for a configuration
- `NetworkLogger.disableLogging(for:)` - Disable logging for a configuration
- `NetworkLogger.createLoggedSession(configuration:)` - Create URLSession with logging enabled
- `NetworkLogger.createLoggedSession(configuration:delegate:delegateQueue:)` - Create URLSession with logging and custom delegate

## Data Model

### UnifiedLogEntry

The SDK uses a unified log entry system that combines regular logs and network logs:

```swift
public struct UnifiedLogEntry {
    let timestamp: String
    let type: LogEntryType // .regular or .network
    
    // Regular log fields
    let level: String?
    let message: String?
    let file: String?
    let line: UInt?
    
    // Network log fields
    let id: String?
    let method: String?
    let url: String?
    let headers: [String: String]?
    let requestBody: String?
    let responseStatus: Int?
    let responseHeaders: [String: String]?
    let responseBody: String?
    let duration: TimeInterval?
    let error: String?
    let requestSize: Int64?
    let responseSize: Int64?
}
```

## Security & Privacy

- **Client-Side Sanitization**: Sensitive headers and body content are redacted before transmission
- **Configurable Filtering**: Exclude specific domains, paths, or headers from logging
- **Size Limits**: Large request/response bodies are truncated with size indicators
- **No Global Interception**: Network logging only affects configured URLSession instances

## Performance

- **Non-Blocking Operations**: All logging operations use background tasks
- **Circular Buffers**: Automatic cleanup prevents memory growth (500 network logs, 1500 regular logs)
- **Minimal Overhead**: Logging only occurs for explicitly configured sessions

## Requirements

- iOS 15.0+
- Swift 5.9+
- Xcode 15.0+

## License

[Your License Here] 