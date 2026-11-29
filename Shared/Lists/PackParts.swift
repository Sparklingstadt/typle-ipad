import SwiftUI
import TypleCore
import UniformTypeIdentifiers

/// Lays its children out in rows from the leading edge, wrapping when a row is full (flex-wrap). Unlike FlowLayout it is
/// only as wide as its widest row, and a child wider than the row (a long name) wraps its own text.
struct WrapLayout: Layout {
  var spacing: CGFloat = 8
  var lineSpacing: CGFloat = 4

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(subviews, width: proposal.width ?? .infinity)
    return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for row in arrange(subviews, width: bounds.width) {
      var x = bounds.minX
      for (index, size) in row.items {
        subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
        x += size.width + spacing
      }
    }
  }

  private struct Row { var items: [(Int, CGSize)] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
    var rows: [Row] = []
    var row = Row()
    for index in subviews.indices {
      let ideal = subviews[index].sizeThatFits(.unspecified)
      let size = ideal.width > width ? subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
      if !row.items.isEmpty && row.width + spacing + size.width > width {
        rows.append(row)
        row = Row(y: row.y + row.height + lineSpacing)
      }
      row.width += (row.items.isEmpty ? 0 : spacing) + size.width
      row.height = max(row.height, size.height)
      row.items.append((index, size))
    }
    if !row.items.isEmpty { rows.append(row) }
    return rows
  }
}

/// A pack's category and tags after its name (src/components/WordLists/ListLabels.tsx): [📁 プログラミング] #Kotlin #JVM.
/// Nothing is shown without them.
struct LabelChips: View {
  var category: String?
  var tags: [String]?

  var body: some View {
    if let category, !category.isEmpty {
      HStack(spacing: 4) {
        Image(systemName: "folder").font(.system(size: 9))
        Text(category).lineLimit(1)
      }
      .font(.system(size: 11, weight: .medium))
      .padding(.horizontal, 6)
      .frame(height: 20)
      .background(Palette.muted, in: RoundedRectangle(cornerRadius: Radius.sm))
      .accessibilityLabel("\(L("wordLists.labels.category")): \(category)")
    }
    ForEach(tags ?? [], id: \.self) { tag in
      Text("#\(tag)").lineLimit(1)
        .font(.system(size: 11))
        .foregroundStyle(Palette.mutedForeground)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .overlay(Capsule().strokeBorder(Palette.border))
        .accessibilityLabel("\(L("wordLists.labels.tag")): \(tag)")
    }
  }
}

/// shadcn's secondary Badge with text, such as 公式 after a followed pack's name.
struct TextBadge: View {
  var text: String
  var body: some View {
    Text(text)
      .font(.system(size: 12, weight: .medium))
      .padding(.horizontal, 8)
      .frame(height: 22)
      .background(Palette.muted, in: Capsule())
  }
}

/// A notice in place of a screen that cannot be used, with an optional way back (src/components/WordLists/Notice.tsx).
struct ScreenNotice: View {
  var text: String
  var link: (title: String, action: () -> Void)?

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: "exclamationmark.circle").font(.system(size: 14))
      WrapLayout(spacing: 12) {
        Text(text).fixedSize(horizontal: false, vertical: true)
        if let link {
          Button(action: link.action) { Text(link.title).underline() }.buttonStyle(.plain)
        }
      }
    }
    .font(.system(size: 14))
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card(radius: Radius.lg)
  }
}

/// An error under a field or a section, with its icon (FieldError).
struct FieldErrorText: View {
  var text: String
  var body: some View {
    Label(text, systemImage: "exclamationmark.circle")
      .labelStyle(TightLabelStyle())
      .font(.system(size: 13))
      .foregroundStyle(Palette.destructive)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A confirmation before something is deleted (src/components/DeleteConfirmation.tsx): what goes, with details below, and
/// キャンセル beside the red button. It stays open while the change is saved, and shows why it failed.
struct DeleteConfirmSheet<Details: View>: View {
  @Environment(\.dismiss) private var dismiss
  var title: String
  var description: String
  var confirmLabel = L("common.delete.confirm")
  var busyLabel = L("common.delete.deleting")
  /// Returns why the change could not be saved, or nil; on a failure the sheet stays open with it.
  var onConfirm: () async -> String?
  @ViewBuilder var details: Details
  @State private var busy = false
  @State private var failure: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 8) {
        Text(title).font(.system(size: 18, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
        Text(fill(L("common.delete.description"), ["description": description]))
          .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
      }
      details
      if let failure { FieldErrorText(text: failure) }
      HStack(spacing: 8) {
        Spacer()
        Button(L("common.form.cancel")) { dismiss() }.buttonStyle(.typle(.outline, size: .lg)).disabled(busy)
        Button(busy ? busyLabel : confirmLabel) {
          busy = true
          Task {
            failure = await onConfirm()
            busy = false
            if failure == nil { dismiss() }
          }
        }
        .buttonStyle(.typle(.destructive, size: .lg))
        .disabled(busy)
      }
    }
    .padding(24)
    .background(Palette.card)
    .sheetSize(width: 480)
    .presentationDetents([.medium])
    .interactiveDismissDisabled(busy)
  }
}

extension DeleteConfirmSheet where Details == EmptyView {
  init(title: String, description: String, confirmLabel: String = L("common.delete.confirm"), busyLabel: String = L("common.delete.deleting"),
       onConfirm: @escaping () async -> String?) {
    self.init(title: title, description: description, confirmLabel: confirmLabel, busyLabel: busyLabel, onConfirm: onConfirm) { EmptyView() }
  }
}

/// A pack as a `<pack name>.typle-pack.json` file, written only when shared (downloadPackFile).
struct PackExport: Transferable {
  var name: String
  var text: String

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .json) { export in SentTransferredFile(try export.write()) }
  }

  var fileName: String { wordFilename(name, extension: "typle-pack.json") }
  var data: Data { Data(text.utf8) }

  func write() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(fileName)
    try data.write(to: url, options: .atomic)
    return url
  }
}

/// Reads a pack file chosen with the file importer: larger than 1 MiB is refused before it is read (importTooLarge).
func readPackFile(_ url: URL) throws -> PackFile {
  let access = url.startAccessingSecurityScopedResource()
  defer { if access { url.stopAccessingSecurityScopedResource() } }
  let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
  if size > maxImportBytes { throw TypleError("importTooLarge") }
  let data = try Data(contentsOf: url)
  if data.count > maxImportBytes { throw TypleError("importTooLarge") }
  guard let text = String(data: data, encoding: .utf8) else { throw TypleError("packFileUnreadable") }
  return try decodePackFile(text)
}

/// The row a save points at, green for a moment and then fading (useRowHighlight): cleared after 2.4 s.
extension View {
  func rowHighlight(_ on: Bool) -> some View {
    background(on ? Palette.successSoft : .clear)
      .animation(on ? nil : .easeOut(duration: 0.7), value: on)
  }
}

extension String {
  /// Without the whitespace at either end, as TypleCore trims names.
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
