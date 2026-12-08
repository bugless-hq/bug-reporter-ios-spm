import Foundation
import UIKit
import XCTest

@testable import ZeroBugs

final class ReportRegressionTests: XCTestCase {
  private func json(_ entry: UnifiedLogEntry) throws -> NSDictionary {
    try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(entry)) as? NSDictionary)
  }

  func testCompactWireKeysAndOmittedFields() throws {
    let entry = UnifiedLogEntry(timestamp: "t", type: .network, method: "POST", url: "/checkout",
      headers: ["Accept": "text/plain"], requestBody: "one", responseStatus: 503,
      responseHeaders: ["Retry-After": "5"], responseBody: "two", duration: 0.25,
      error: "offline", requestSize: 123, responseSize: 456)
    XCTAssertEqual(try json(entry), [
      "ts": "t", "ty": "network", "mtd": "POST", "url": "/checkout",
      "rqhd": ["Accept": "text/plain"], "rqbd": "one", "res": 503,
      "rshd": ["Retry-After": "5"], "rsbd": "two", "dur": 0.25,
      "err": "offline", "rqsz": 123, "rpsz": 456,
    ] as NSDictionary)
    let regular = UnifiedLogEntry(timestamp: "t", type: .regular, level: .error,
      message: "failed", file: "Checkout", line: 42)
    XCTAssertEqual(try json(regular), [
      "ts": "t", "ty": "regular", "lvl": "err", "msg": "failed", "fl": "Checkout", "ln": 42,
    ] as NSDictionary)
  }

  func testEncodedByteBoundaryAndUnicodeMessage() throws {
    let empty = UnifiedLogEntry(timestamp: "t", type: .regular, message: "", line: 7)
    let capacity = 35 * 1024 - (try JSONEncoder().encode(empty).count)
    let prefix = String(repeating: "é", count: 5000)
    let exact = prefix + String(repeating: "a", count: capacity - prefix.utf8.count)
    let atLimit = UnifiedLogEntry(timestamp: "t", type: .regular, message: exact, line: 7)
    XCTAssertTrue(atLimit.isWithinSizeLimit)
    XCTAssertEqual(try json(atLimit.sizeLimited()), try json(atLimit))
    let over = UnifiedLogEntry(timestamp: "t", type: .regular, message: exact + "b", line: 7)
    XCTAssertFalse(over.isWithinSizeLimit)
    let expected = try json(empty).mutableCopy() as! NSMutableDictionary
    expected["msg"] = prefix + " [TRUNCATED]"
    XCTAssertEqual(try json(over.sizeLimited()), expected)
  }

  func testBothBodiesTruncateWithoutLosingMetadata() throws {
    let entry = UnifiedLogEntry(timestamp: "t", type: .network, method: "PUT", url: "/cart",
      headers: ["Accept": "text/plain"], requestBody: String(repeating: "a", count: 19000),
      responseStatus: 201, responseHeaders: ["Vary": "Accept"],
      responseBody: String(repeating: "b", count: 19000), duration: 0.5,
      requestSize: 19000, responseSize: 19000)
    let expected = try json(entry).mutableCopy() as! NSMutableDictionary
    expected["rqbd"] = String(repeating: "a", count: 10000) + " [TRUNCATED]"
    expected["rsbd"] = String(repeating: "b", count: 10000) + " [TRUNCATED]"
    XCTAssertEqual(try json(entry.sizeLimited()), expected)
    XCTAssertTrue(entry.sizeLimited().isWithinSizeLimit)
  }

  // The workspace browser test replays these exact bytes against a disposable local API.
  @MainActor func testExportSyntheticReport() async throws {
    let date = Date(timeIntervalSince1970: 1700000000)
    ZeroBugsReporter.log("Checkout retry", level: .warning, file: "/app/Checkout.swift", line: 42)
    let body = Data(#"{"password":"must-never-appear","cart":7}"#.utf8)
    ZeroBugsReporter.logNetworkRequest(
      request: NetworkRequest(timestamp: date, method: "POST",
        url: "https://example.test/checkout?token=must-never-appear",
        headers: ["Authorization": "must-never-appear"], body: body, size: Int64(body.count)),
      response: NetworkResponse(body: Data("retry".utf8), taskDuration: 0.25,
        statusCode: 503, headers: [:], size: 5),
      loggingConfig: NetworkLoggingConfig(logHeaders: true, logRequestBody: true, logResponseBody: true))

    // The public logging calls enqueue asynchronously. Select only our own entries.
    let deadline = Date().addingTimeInterval(5)
    var regular: UnifiedLogEntry?
    var network: UnifiedLogEntry?
    repeat {
      let entries = await LogStorageActor.shared.getLogEntries()
      regular = entries.last { $0.message == "Checkout retry" }
      network = entries.last { $0.type == .network && $0.timestamp == "2023-11-14T22:13:20.000+0000" }
      if regular != nil && network != nil { break }
      try await Task.sleep(nanoseconds: 10_000_000)
    } while Date() < deadline
    let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).jpegData(
      withCompressionQuality: 0.9
    ) { context in
      UIColor.blue.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
    }
    let report = BugReport(description: "Checkout regression", logEntries: [try XCTUnwrap(regular), try XCTUnwrap(network)],
      screenshots: [image], attachments: [Attachment(data: Data("receipt fixture".utf8), filename: "receipt.txt")],
      userAttributes: ["plan": "fixture"])
    let bytes = report.multipartData
    XCTAssertNil(bytes.range(of: Data("must-never-appear".utf8)))
    XCTAssertNotNil(bytes.range(of: Data("Checkout retry".utf8)))
    let fixture = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.data")
    fixture.name = "synthetic-report"
    fixture.lifetime = .keepAlways
    add(fixture)
  }
}
