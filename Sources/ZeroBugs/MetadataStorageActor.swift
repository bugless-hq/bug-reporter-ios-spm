//
//  MetadataStorageActor.swift
//  ZeroBugs
//
//  Created by Artem Misesin on 30/7/25.
//

import Foundation

@globalActor
actor MetadataStorageActor {
  static let shared = MetadataStorageActor()

  private(set) var userId: Int? = nil
  private(set) var userName: String? = nil
  private(set) var userEmail: String?
  private(set) var userCountry: String?
  private(set) var userAttributes: [String: String] = [:]
  private(set) var submissionCallback: @Sendable () -> Void = {}
  private(set) var gatherAttachmentsBlock: @Sendable () async -> [Attachment] = { return [] }

  func set(userId: Int) {
    self.userId = userId
  }

  func set(username: String) {
    self.userName = username
  }

  func set(userEmail: String?) {
    self.userEmail = userEmail
  }

  func set(userCountry: String?) {
    self.userCountry = userCountry
  }

  func setAttribute(key: String, value: String?) {
    self.userAttributes[key] = value
  }

  func set(submissionCallback: @Sendable @escaping () -> Void) {
    self.submissionCallback = submissionCallback
  }

  func set(gatherAttachmentsBlock: @Sendable @escaping () async -> [Attachment]) {
    self.gatherAttachmentsBlock = gatherAttachmentsBlock
  }

  /// Clears stored reporter identity, attributes, and callbacks.
  public func reset() {
    self.userId = nil
    self.userName = nil
    self.userEmail = nil
    self.userAttributes = [:]
    self.submissionCallback = {}
  }
}
