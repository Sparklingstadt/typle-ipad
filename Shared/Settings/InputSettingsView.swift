import SwiftUI
import TypleCore

/// 入力 (src/app/input/page.tsx): how practice matches typed characters, saved on this device, and the tables of what
/// simple input and romaji input accept. A switch applies at once: practice reads the same settings (AppModel).
struct InputSettingsView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    PageScroll(maxWidth: 832) {
      PageHeader(title: L("input.title"), description: L("input.description")) { EmptyView() }
      setting(icon: "textformat", heading: L("input.simpleSpecial.heading"), description: L("input.simpleSpecial.description"),
              label: L("input.simpleSpecial.label"), hint: L("input.simpleSpecial.hint"),
              isOn: Binding(get: { app.simpleSpecialInput }, set: { app.setSimpleSpecialInput($0) }))
      setting(icon: "textformat.abc", heading: L("input.ignoreCase.heading"), description: L("input.ignoreCase.description"),
              label: L("input.ignoreCase.label"), hint: L("input.ignoreCase.hint"),
              isOn: Binding(get: { app.ignoreCase }, set: { app.setIgnoreCase($0) }))
      simpleTable
      romajiTable
    }
  }

  // MARK: The switches (InputSettings)

  private func setting(icon: String, heading: String, description: String, label: String, hint: String, isOn: Binding<Bool>) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 16) {
        // The symbols draw Latin letters (Aa, abc) as the web's icons do, not the display language's own script.
        IconTile(systemName: icon).environment(\.locale, Locale(identifier: "en"))
        VStack(alignment: .leading, spacing: 4) {
          Text(heading).font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
          Text(description).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      VStack(alignment: .leading, spacing: 12) {
        Toggle(isOn: isOn) {
          VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.foreground)
            Text(hint).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .tint(Palette.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .outlined(radius: Radius.lg)
        Text(L("input.note")).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      }
      .padding(.leading, 56)
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }

  // MARK: SimpleInputTable

  /// Marked letters of the languages the packs cover. Letters without a plain base (ł, ø, đ) and ı, whose base is
  /// itself, are left out, so the table only shows what practice accepts.
  private static let markedLetters = "àáâãäåāăąǎçćĉċčďèéêëēĕėęěĝğġģĥìíîïĩīĭįıĵķĺļľńņňñòóôõöōŏőǒŕŗřśŝşšșţťțùúûüũūŭůűųǔŵýÿŷźżž"
  /// cyrillicLatin in the web's order (Object.entries), which a Swift dictionary does not keep.
  private static let cyrillicOrder = "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"

  private var markedGroups: [(base: String, letters: [String])] {
    var groups: [(base: String, letters: [String])] = []
    for scalar in Self.markedLetters.unicodeScalars {
      let char = String(scalar)
      guard let base = latinBase(char), base != char else { continue }
      if let index = groups.firstIndex(where: { $0.base == base }) { groups[index].letters.append(char) } else { groups.append((base, [char])) }
    }
    return groups.sorted { $0.base.localizedStandardCompare($1.base) == .orderedAscending }
  }

  private var simpleTable: some View {
    SettingsCard(icon: nil, title: L("input.simpleTable.heading"), description: L("input.simpleTable.description")) {
      let latin = table(caption: L("input.simpleTable.latin"), head: (L("input.simpleTable.letter"), L("input.simpleTable.key")),
                        rows: markedGroups.map { TableRow(letter: $0.letters.joined(separator: " "), keys: [$0.base]) }, letterWidth: 200)
      let other = table(caption: L("input.simpleTable.other"), head: (L("input.simpleTable.letter"), L("input.simpleTable.key")),
                        rows: [TableRow(letter: "ß", keys: ["ss"]), TableRow(letter: "¿", keys: ["?"])], letterWidth: 200)
      let cyrillic = table(caption: L("input.simpleTable.cyrillic"), head: (L("input.simpleTable.letter"), L("input.simpleTable.key")),
                           rows: Self.cyrillicOrder.map { TableRow(letter: String($0), keys: [cyrillicLatin[String($0)] ?? ""]) })
      // Two columns where the card is wide enough, as the web's lg:grid-cols-2.
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .top, spacing: 16) {
          VStack(spacing: 16) { latin; other }.frame(minWidth: 300)
          cyrillic.frame(minWidth: 300)
        }
        VStack(spacing: 16) { latin; other; cyrillic }
      }
      Text(L("input.simpleTable.capitals")).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: RomajiInputTable

  private var romajiTable: some View {
    SettingsCard(icon: nil, title: L("input.romaji.heading"), description: L("input.romaji.description")) {
      table(caption: nil, head: (L("input.romaji.kana"), L("input.romaji.keys")),
            rows: romajiExamples.map { TableRow(letter: $0, keys: romajiSpellings($0)) } + [
              TableRow(letter: romajiSyllabicN.kana, keys: romajiSyllabicN.romaji, note: L("input.romaji.syllabicN")),
              TableRow(letter: romajiSmallTsu.kana, keys: romajiSmallTsu.romaji, note: L("input.romaji.smallTsu")),
            ])
    }
  }

  // MARK: Tables

  private struct TableRow {
    var letter: String
    var keys: [String]
    var note: String? = nil
  }

  private func table(caption: String?, head: (String, String), rows: [TableRow], letterWidth: CGFloat = 120) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      if let caption {
        Text(caption).font(.system(size: 14, weight: .medium)).padding(.horizontal, 16).padding(.vertical, 8)
          .accessibilityAddTraits(.isHeader)
        Hairline()
      }
      HStack(spacing: 16) {
        Text(head.0).frame(width: letterWidth, alignment: .leading)
        Text(head.1)
        Spacer(minLength: 0)
      }
      .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.mutedForeground)
      .padding(.horizontal, 16).padding(.vertical, 8)
      .background(Palette.muted.opacity(0.5))
      .accessibilityHidden(true)
      ForEach(rows.indices, id: \.self) { index in
        Hairline()
        HStack(alignment: .firstTextBaseline, spacing: 16) {
          Text(rows[index].letter).font(.system(size: 16)).tracking(0.5).frame(width: letterWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
          VStack(alignment: .leading, spacing: 4) {
            FlowLayout(spacing: 6, lineSpacing: 6, alignment: .leading) { ForEach(rows[index].keys, id: \.self) { KeyCap(text: $0) } }
            if let note = rows[index].note {
              Text(note).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
            }
          }
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rows[index].letter + ", " + rows[index].keys.joined(separator: ", ") + (rows[index].note.map { ". " + $0 } ?? ""))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .outlined(radius: Radius.lg)
  }
}
