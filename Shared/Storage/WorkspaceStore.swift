import Foundation
import TypleCore

/// Where a workspace is kept. Only this device's file is left (the account went with typle-r v2.55.0). A store keeps the
/// document it last read or wrote, and applies every change to that, so changes made while another is in flight are not
/// lost. Every change goes through `update`; the rest are thin uses of it.
@MainActor
protocol WorkspaceStore: AnyObject {
  /// Names the data the stored device choice belongs to, like `typle-r:device:<accountId>` in the web app.
  var accountId: String { get }

  func load() async throws -> WorkspaceDocument
  /// Applies a change to the whole document and saves it; the change throws to save nothing.
  func update(_ transform: (WorkspaceDocument) throws -> WorkspaceDocument) async throws -> WorkspaceDocument
}

extension WorkspaceStore {
  /// Applies a change to the packs and lists (updateLibrary in the web app).
  func updateLibrary(_ transform: (Library) throws -> Library) async throws -> WorkspaceDocument {
    try await update { document in
      var document = document
      document.library = try transform(document.library)
      return document
    }
  }
}

/// The workspace in Application Support, in the shape of the web app's browser storage. A file that cannot be read
/// is left untouched: every change fails until it is moved away or fixed.
@MainActor
final class LocalWorkspaceStore: WorkspaceStore {
  let accountId = Platform.localAccountId

  private let url: URL
  private var file: WorkspaceFile?

  init(directory: URL? = nil) {
    let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    url = base.appendingPathComponent("workspace.json")
  }

  /// How many times the file was saved; 0 before the first save, while the starting lists are shown. Nil until read.
  var revision: Int? { file?.revision }

  func load() async throws -> WorkspaceDocument {
    file = nil
    guard FileManager.default.fileExists(atPath: url.path) else {
      // The starter packs are followed until the first save, which keeps them.
      let initial = WorkspaceFile(accountId: accountId, revision: 0, document: WorkspaceDocument(library: startingLibrary()))
      file = initial
      return initial.document
    }
    do {
      let loaded = try decodeWorkspaceFile(try Data(contentsOf: url), accountId: accountId)
      file = loaded
      return loaded.document
    } catch {
      throw TypleError("localReadFailed")
    }
  }

  func update(_ transform: (WorkspaceDocument) throws -> WorkspaceDocument) async throws -> WorkspaceDocument {
    guard let current = file else { throw TypleError("localReadFailed") }
    let next = WorkspaceFile(accountId: accountId, revision: current.revision + 1, document: try transform(current.document))
    let data = try encodeWorkspaceFile(next)
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      #if os(iOS)
      try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      #else
      try data.write(to: url, options: .atomic)
      #endif
    } catch {
      throw TypleError("localWriteFailed")
    }
    file = next
    return next.document
  }
}
