import SwiftUI
import TypleCore

/// 関心 (src/app/(workspace)/interests/page.tsx): the interests to pick (InterestSettings), and the official packs that fit
/// them, to follow or unfollow (InterestPacks). Picking saves at once; the packs wait for 追加 or the buttons of the bar.
struct InterestsView: View {
  @Environment(AppModel.self) private var app
  /// One save at a time, as the web page's `saving`: every button waits for it.
  @State private var saving = false
  @State private var error: String?
  /// The switches moved, by catalog id; the others show whether the pack is followed.
  @State private var moved: [String: Bool] = [:]
  /// The catalog ids of the checked packs. A pack that leaves the list stays here but is not counted.
  @State private var checked: Set<String> = []
  /// The change waiting for the confirmation because it unfollows packs, with the label of the button that asked.
  @State private var confirming: Confirming?

  private struct Confirming: Identifiable {
    var choices: [CatalogChoice]
    var label: String
    let id = UUID()
  }

  var body: some View {
    let interests = app.interests
    PageScroll(maxWidth: 896) {
      PageHeader(title: L("interests.title"), description: L("interests.description"))
      if let error { FieldErrorText(text: error) }
      VStack(alignment: .leading, spacing: 32) {
        settings(interests)
        packs(interests)
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if !interests.isEmpty { bar(entries(interests)) }
    }
    .sheet(item: $confirming) { request in
      DeleteConfirmSheet(title: L("interests.packs.confirmTitle"), description: L("interests.packs.confirmDescription", names(request.choices)),
                         confirmLabel: request.label, busyLabel: L("interests.packs.saving")) {
        await apply(request.choices)
      }
    }
  }

  // MARK: InterestSettings

  private func settings(_ interests: [String]) -> some View {
    VStack(alignment: .leading, spacing: 20) {
      WrapLayout(spacing: 8, lineSpacing: 8) {
        ForEach(interestOptions, id: \.id) { option in chip(option.id, interestParentName(option.id), interests) }
      }
      ForEach(interestOptions.filter { interests.contains($0.id) }, id: \.id) { option in
        let parent = interestParentName(option.id)
        VStack(alignment: .leading, spacing: 8) {
          Text(parent).font(.system(size: 14, weight: .bold)).accessibilityAddTraits(.isHeader)
          WrapLayout(spacing: 8, lineSpacing: 8) {
            ForEach(option.children.map(\.id), id: \.self) { child in chip(child, interestName(child), interests) }
          }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("interests.childrenLabel", parent))
      }
    }
  }

  private func chip(_ id: String, _ label: String, _ interests: [String]) -> some View {
    let on = interests.contains(id)
    return Button { toggle(id) } label: {
      Text(label)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(on ? Palette.primaryForeground : Palette.foreground)
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .background(on ? Palette.primary : Palette.card, in: Capsule())
        .overlay(Capsule().strokeBorder(on ? Palette.primary : Palette.border))
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .disabled(saving)
    .opacity(saving ? 0.6 : 1)
    .accessibilityAddTraits(on ? .isSelected : [])
  }

  /// Saves at once. A failed save leaves the last saved choice, with the error above.
  private func toggle(_ id: String) {
    Task {
      saving = true
      defer { saving = false }
      do {
        try await app.setInterests(toggleInterest(app.interests, id))
        error = nil
      } catch {
        self.error = errorText(error)
      }
    }
  }

  // MARK: InterestPacks

  private func entries(_ interests: [String]) -> [CatalogEntry] {
    catalogEntries(app.library).filter { matchesInterests(category: $0.entry.pack.category, tags: $0.entry.pack.tags, interests) }
  }

  private func isOn(_ item: CatalogEntry) -> Bool { moved[item.entry.catalogId] ?? item.followed }

  @ViewBuilder
  private func packs(_ interests: [String]) -> some View {
    if interests.isEmpty {
      note(L("interests.packs.pick"))
    } else {
      let entries = entries(interests)
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(L("interests.packs.title")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
          Text(L("interests.packs.description")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
            .fixedSize(horizontal: false, vertical: true)
        }
        if entries.isEmpty {
          note(L("interests.packs.none"))
        } else {
          VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.entry.catalogId) { index, item in
              if index > 0 { Hairline() }
              row(item)
            }
          }
          .card()
        }
      }
    }
  }

  private func note(_ text: String) -> some View {
    Text(text).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 20)
      .padding(.vertical, 24)
      .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.xl))
      .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
  }

  private func row(_ item: CatalogEntry) -> some View {
    let entry = item.entry
    let id = entry.catalogId
    let words = entry.lists.reduce(0) { $0 + $1.words.count }
    return HStack(spacing: 16) {
      CheckBox(state: checked.contains(id) ? .on : .off) { setChecked(id, !checked.contains(id)) }
        .disabled(saving)
        .accessibilityLabel(L("interests.packs.select", entry.pack.name))
      VStack(alignment: .leading, spacing: 4) {
        Text(entry.pack.name).font(.system(size: 16, weight: .bold)).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Text(entry.lists.map(\.name).joined(separator: L("interests.packs.separator")))
          .font(.system(size: 13)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
          .accessibilityLabel("\(L("interests.packs.lists")): \(entry.lists.map(\.name).joined(separator: L("interests.packs.separator")))")
        Text(L("wordLists.pack.wordCount", words)).font(.system(size: 13)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Toggle(L("interests.packs.switch", entry.pack.name), isOn: Binding(get: { isOn(item) }, set: { moved[id] = $0 }))
        .labelsHidden()
        .toggleStyle(.switch)
        .tint(Palette.primary)
        .disabled(saving)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 16)
  }

  private func setChecked(_ id: String, _ value: Bool) {
    if value { checked.insert(id) } else { checked.remove(id) }
  }

  /// The bar at the bottom: select all, and the buttons that follow or unfollow the checked packs or apply the switches.
  private func bar(_ entries: [CatalogEntry]) -> some View {
    let selected = entries.filter { checked.contains($0.entry.catalogId) }
    let toFollow = selected.filter { !$0.followed }.map { CatalogChoice(catalogId: $0.entry.catalogId, follow: true) }
    let toUnfollow = selected.filter(\.followed).map { CatalogChoice(catalogId: $0.entry.catalogId, follow: false) }
    let choices = entries.filter { isOn($0) != $0.followed }.map { CatalogChoice(catalogId: $0.entry.catalogId, follow: !$0.followed) }
    let all: CheckBox.Value = selected.isEmpty ? .off : selected.count == entries.count ? .on : .mixed
    let selectAll = Group {
      if !entries.isEmpty {
        Button {
          checked = all == .on ? [] : Set(entries.map(\.entry.catalogId))
        } label: {
          HStack(spacing: 10) {
            CheckBox.Mark(state: all)
            Text(L("interests.packs.selectAll")).foregroundStyle(Palette.foreground)
            Text(L("interests.packs.selected", selected.count)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
          }
          .font(.system(size: 14))
          .frame(minHeight: 36)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saving)
        .accessibilityLabel(L("interests.packs.selectAll"))
        .accessibilityValue(L("interests.packs.selected", selected.count))
    }
    }
    let buttons = Group {
      HStack(spacing: 8) {
        Button { request(toFollow, L("interests.packs.followSelected")) } label: {
          Label(L("interests.packs.followSelected"), systemImage: "text.badge.plus")
        }
        .buttonStyle(.typle(.outline))
        .disabled(saving || toFollow.isEmpty)
        Button { request(toUnfollow, L("interests.packs.unfollowSelected")) } label: {
          Label(L("interests.packs.unfollowSelected"), systemImage: "text.badge.minus")
        }
        .buttonStyle(.typle(.outline))
        .disabled(saving || toUnfollow.isEmpty)
        Button { request(choices, L("interests.packs.add")) } label: { Label(L("interests.packs.add"), systemImage: "plus") }
          .buttonStyle(.typle(.primary))
          .disabled(saving || choices.isEmpty)
    }
      .fixedSize()
    }
    // 「すべて選択」 at the leading edge and the buttons at the trailing one, or the buttons below when they do not fit.
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: 16) { selectAll; Spacer(minLength: 0); buttons }
      VStack(alignment: .trailing, spacing: 8) { selectAll.frame(maxWidth: .infinity, alignment: .leading); buttons }
    }
    .frame(maxWidth: 896 - 64)
    .padding(.horizontal, 32)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity)
    .background(.bar)
    .hairline(.top)
  }

  /// Applies a change at once, or asks first when it unfollows a pack.
  private func request(_ change: [CatalogChoice], _ label: String) {
    if change.contains(where: { !$0.follow }) {
      confirming = Confirming(choices: change, label: label)
    } else {
      Task { if let failure = await apply(change) { error = failure } }
    }
  }

  private func names(_ choices: [CatalogChoice]) -> String {
    entries(app.interests).filter { item in choices.contains { !$0.follow && $0.catalogId == item.entry.catalogId } }
      .map { "「\($0.entry.pack.name)」" }.joined(separator: L("interests.packs.separator"))
  }

  /// Saves the change; returns why it failed, or nil. On success it says what changed, and the applied packs show
  /// whether they are followed again and leave the selection.
  private func apply(_ change: [CatalogChoice]) async -> String? {
    saving = true
    defer { saving = false }
    do {
      try await app.updateLibrary { try applyCatalogChoices($0, change) }
      error = nil
      let followed = change.filter(\.follow).count
      let unfollowed = change.count - followed
      let text = [followed > 0 ? L("interests.packs.doneFollowed", followed) : nil,
                  unfollowed > 0 ? L("interests.packs.doneUnfollowed", unfollowed) : nil].compactMap { $0 }.joined()
      app.notify(text.trimmed)
      let applied = Set(change.map(\.catalogId))
      moved = moved.filter { !applied.contains($0.key) }
      checked.subtract(applied)
      return nil
    } catch {
      return errorText(error)
    }
  }
}

/// A checkbox, with the mixed state of 「すべて選択」 (the web's native checkbox with accent-primary).
private struct CheckBox: View {
  enum Value { case off, on, mixed }
  var state: Value
  var action: () -> Void

  var body: some View {
    Button(action: action) { Mark(state: state).frame(minWidth: 28, minHeight: 28).contentShape(Rectangle()) }
      .buttonStyle(.plain)
      .accessibilityAddTraits(state == .on ? .isSelected : [])
  }

  struct Mark: View {
    var state: Value
    var body: some View {
      Image(systemName: state == .on ? "checkmark.square.fill" : state == .mixed ? "minus.square.fill" : "square")
        .font(.system(size: 17))
        .foregroundStyle(state == .off ? Palette.mutedForeground : Palette.primary)
        .accessibilityHidden(true)
    }
  }
}

/// The name of an interest parent (`interests.parent.<id>`, the web's `interests.parents`).
func interestParentName(_ id: String) -> String {
  guard let parent = InterestParent(rawValue: id) else { return id }
  return L("interests.parent.\(parent.rawValue)")
}

/// The name of a child interest, by the last part of its id (`interests.name.<id>`, the web's `interests.children`).
func interestName(_ id: String) -> String {
  guard let name = InterestName(rawValue: String(id.split(separator: "/").last ?? "")) else { return id }
  return L("interests.name.\(name.rawValue)")
}

/// The keys of the interests' names: the last part of the ids in interestOptions.
enum InterestParent: String {
  case language, programming
}

enum InterestName: String {
  case zh, ru, ko, en, es, fr, de, cs, ja, go, kotlin, java, typescript, php, ruby, sql, linux, vim, test, node, shell, cloud
}
