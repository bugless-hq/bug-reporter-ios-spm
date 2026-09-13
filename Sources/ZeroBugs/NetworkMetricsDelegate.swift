import Foundation

/// Optional delegate for app-owned, un-intercepted URLSessions. Apps with an existing
/// delegate should call ZeroBugsReporter.logNetworkMetrics from didFinishCollecting.
/// No authentication, redirect, caching, streaming, or cancellation callbacks are replaced.
public final class ZeroBugsNetworkMetricsDelegate: NSObject, URLSessionTaskDelegate, Sendable {
  /// Configuration used when storing metadata-only entries.
  public let configuration: NetworkLoggingConfig

  /// Creates a metadata delegate with bodies and headers omitted by default.
  public init(configuration: NetworkLoggingConfig = NetworkLoggingConfig(logHeaders: false)) {
    self.configuration = configuration
    super.init()
  }

  /// Stores metadata after URLSession finishes collecting task metrics.
  public func urlSession(
    _ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics
  ) {
    ZeroBugsReporter.logNetworkMetrics(task: task, metrics: metrics, loggingConfig: configuration)
  }
}

extension ZeroBugsReporter {
  /// Call once per task from the app's didFinishCollecting delegate callback.
  /// Always metadata-only, regardless of capture flags. Never reads headers or bodies.
  /// Counts are transferred body bytes (including encoding/framing), summed across hops.
  public static func logNetworkMetrics(
    task: URLSessionTask, metrics: URLSessionTaskMetrics,
    loggingConfig: NetworkLoggingConfig = NetworkLoggingConfig(logHeaders: false)
  ) {
    guard let request = task.originalRequest, loggingConfig.includes(request.url) else { return }
    let transactions = metrics.transactionMetrics
    let entry = NetworkLogEntry(
      timestamp: metrics.taskInterval.start, method: request.httpMethod ?? "GET",
      url: request.url.map {
        Sanitizer.limit(
          url: $0.absoluteString, toLength: loggingConfig.maxUrlLength,
          redacting: loggingConfig.redactSensitiveData)
      },
      responseStatus: (task.response as? HTTPURLResponse)?.statusCode,
      duration: metrics.taskInterval.duration,
      error: Sanitizer.error(
        task.error, limit: loggingConfig.maxErrorMessageLength,
        redacting: loggingConfig.redactSensitiveData),
      requestSize: transactions.reduce(0) { $0 + max(0, $1.countOfRequestBodyBytesSent) },
      responseSize: transactions.reduce(0) { $0 + max(0, $1.countOfResponseBodyBytesReceived) }
    )
    Task { await LogStorageActor.shared.addLogEntry(.init(networkLog: entry)) }
  }
}
