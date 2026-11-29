import SwiftUI

/// A settings card (the web's rounded-xl border bg-card section): an icon tile, a heading and a description, and the
/// card's own content below them.
struct SettingsCard<Content: View>: View {
  var icon: String?
  var title: String
  var description: String
  @ViewBuilder var content: Content

  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      if let icon { IconTile(systemName: icon) }
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
          Text(description).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
        }
        content
      }
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }
}
