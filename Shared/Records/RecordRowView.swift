import SwiftUI
import TypleCore

/// One record as a row of the table (src/components/Records/RecordRow.tsx).
struct RecordRowView: View {
  var row: RecordRow
  /// With one list chosen every row is of it, so the device is the row's title in place of the repeated list name.
  var showList = true
  /// With a pack chosen its name is left out of the row's, as every row is in it.
  var inPack = false
  var onDelete: () -> Void

  var body: some View {
    let record = row.record
    let low = record.accuracy.map { $0 < lowAccuracy } ?? false
    HStack(spacing: 16) {
      Text(Format.time(record.date)).font(.system(size: 14)).monospacedDigit().foregroundStyle(Palette.mutedForeground).frame(width: 52, alignment: .leading)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 8) {
          Group {
            if !showList {
              Text(Format.recordDevice(record.device)).foregroundStyle(record.device == nil ? Palette.mutedForeground : Palette.foreground)
            } else if inPack {
              Text(levelName(row.list))
            } else {
              PracticeNameText(list: row.list)
            }
          }
          .font(.system(size: 16)).lineLimit(1)
          if row.mode != .normal {
            Text(L(row.mode == .writing ? "records.writingBadge" : "records.recallBadge"))
              .font(.system(size: 12, weight: .bold))
              .fixedSize()
              .foregroundStyle(Palette.mutedForeground)
              .padding(.horizontal, 8)
              .frame(height: 22)
              .background(Palette.muted, in: Capsule())
          }
          if row.best {
            Label(L("records.row.best"), systemImage: "trophy")
              .font(.system(size: 12, weight: .bold))
              .labelStyle(TightLabelStyle())
              .foregroundStyle(Palette.amber)
              .padding(.horizontal, 8)
              .frame(height: 22)
              .background(Palette.amberSoft, in: Capsule())
          }
        }
        Text([record.wordCount.map { L("records.row.words", $0) }, showList ? Format.recordDevice(record.device) : nil].compactMap { $0 }.joined(separator: L("wordLists.row.separator")))
          .font(.system(size: 13)).foregroundStyle(Palette.mutedForeground).lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      SecondsText(seconds: record.time, size: 15, weight: .bold)
        .frame(width: 90, alignment: .trailing)
      Text(formatAccuracy(record.accuracy)).font(.system(size: 14, weight: low ? .medium : .regular)).monospacedDigit()
        .foregroundStyle(low ? Palette.amber : Palette.foreground)
        .frame(width: 70, alignment: .trailing)
      HStack(alignment: .firstTextBaseline, spacing: 1) {
        if let perWord = secondsPerWord(record) {
          Text(Format.seconds(perWord)).font(.system(size: 14)).monospacedDigit()
          Text(L("records.row.perWordUnit")).font(.system(size: 11)).foregroundStyle(Palette.mutedForeground)
        } else {
          Text("—").font(.system(size: 14))
        }
      }
      .frame(width: 84, alignment: .trailing)
      Text(record.mistakes.map(String.init) ?? "—").font(.system(size: 14)).monospacedDigit().frame(width: 44, alignment: .trailing)
      Button(action: onDelete) { Image(systemName: "trash").font(.system(size: 14)) }
        .buttonStyle(.typle(.ghost, size: .icon))
        .foregroundStyle(Palette.mutedForeground)
        .accessibilityLabel(L("records.row.deleteLabel", practiceNameString(row.list), Format.date(record.date)))
        .frame(width: 32)
    }
    .padding(.horizontal, 20)
    .frame(minHeight: 68)
    .accessibilityElement(children: .combine)
  }
}
