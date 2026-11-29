import Foundation
import Observation
import TypleCore

enum Appearance: String {
  case system, light, dark
}

/// The app's state: the workspace kept on this iPad and the choices remembered on it. Since typle-r v2.55.0 the web app
/// has no login for the apps, so the workspace is always this device's own.
@MainActor
@Observable
final class AppModel {
  private let defaults: UserDefaults

  var route: Route = .home
  /// The list the best records page shows, like `/rankings?list=<id>`.
  var rankingsList: String? = nil
  /// The mode the best records page shows, like `/rankings?mode=writing`.
  var rankingsMode = PracticeMode.normal
  /// A list another screen asked the practice screen to open, like `/play?list=<id>`.
  var practiceRequest: String? = nil

  private(set) var store: LocalWorkspaceStore
  private(set) var document: WorkspaceDocument? = nil
  /// The revision of the workspace shown: 0 until the first save. Nil until it is read.
  private(set) var revision: Int? = nil
  private(set) var loading = false
  private(set) var loadError: String? = nil

  /// Whether the practice screen shows the live elapsed time, speed, accuracy and mistakes.
  private(set) var liveStatsVisible: Bool
  /// The stored device choice for the current store: a device id, "" for 未選択, or nil before the first choice.
  private(set) var selectedDeviceId: String? = nil
  /// The display language, chosen in 一般 like the web app's.
  private(set) var language: AppLanguage
  private(set) var appearance: Appearance

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    // The account (and before it the self-hosted API) is gone; what the app kept for it is forgotten.
    Keychain.removeTokens()
    for key in ["typle-r:storage", "typle-r:server-url", "typle-r:account"] { defaults.removeObject(forKey: key) }
    liveStatsVisible = !defaults.bool(forKey: "typle-r:live-stats-hidden")
    let language = AppLanguage(rawValue: defaults.string(forKey: "typle-r:language") ?? "") ?? .preferred
    self.language = language
    Localization.use(language)
    appearance = Appearance(rawValue: defaults.string(forKey: "typle-r:theme") ?? "") ?? .system
    #if DEBUG
    if let fresh = DemoData.freshStore(defaults: defaults) {
      store = fresh
      return
    }
    if let demo = DemoData.store(defaults: defaults) {
      store = demo
      selectedDeviceId = nil
      if let name = defaults.string(forKey: "TypleRoute") {
        if name == "editList" { self.route = .editList("8f3cf116-1f9f-4579-a071-e600094b104d") } else if name == "editWritingList" { self.route = .editList("demo-writing") } else if let route = Route(name: name) { self.route = route }
      }
      rankingsList = defaults.string(forKey: "TypleRankingsList")
      return
    }
    #endif
    let store = LocalWorkspaceStore()
    self.store = store
    selectedDeviceId = defaults.string(forKey: "typle-r:device:\(store.accountId)")
  }

  func setLanguage(_ language: AppLanguage) {
    self.language = language
    Localization.use(language)
    defaults.set(language.rawValue, forKey: "typle-r:language")
  }

  /// The top bar's switch, which like the web app's sets light or dark from what is showing now.
  func setAppearance(_ appearance: Appearance) {
    self.appearance = appearance
    defaults.set(appearance.rawValue, forKey: "typle-r:theme")
  }

  func navigate(_ route: Route) {
    self.route = route
  }

  func setLiveStatsVisible(_ visible: Bool) {
    liveStatsVisible = visible
    defaults.set(!visible, forKey: "typle-r:live-stats-hidden")
  }

  var lists: [WordList] { document?.lists ?? [] }
  var devices: [PracticeDevice] { document?.devices ?? [] }
  var defaultDeviceName: String { L("format.defaultDevice") }

  /// The device this iPad practises on: the built-in デフォルト until another is chosen, or none for 未選択.
  var chosenPracticeDevice: PracticeDevice? {
    chosenDevice(devices, id: selectedDeviceId, defaultName: defaultDeviceName)
  }

  func chooseDevice(_ id: String) {
    selectedDeviceId = id
    defaults.set(id, forKey: "typle-r:device:\(store.accountId)")
  }

  func reload() async {
    loading = true
    loadError = nil
    let current = store
    do {
      let loaded = try await current.load()
      // A store switched while this one was loading has its own load.
      guard current === store else { return }
      document = loaded
      revision = current.revision
      // Someone who has saved nothing and has not closed the tour starts there, from the home and practice screens
      // (useWelcomeRedirect).
      if (route == .home || route == .practice) && shouldWelcome(revision: revision, dismissed: welcomeDismissed) { route = .welcome }
    } catch {
      guard current === store else { return }
      document = nil
      loadError = errorText(error)
    }
    loading = false
  }

  // MARK: Changes. Each throws the reason it failed, for the screen to show; the shown data stays as it was.

  private func apply(_ change: (LocalWorkspaceStore) async throws -> WorkspaceDocument) async throws {
    let current = store
    let next = try await change(current)
    if current === store {
      document = next
      revision = current.revision
    }
  }

  // MARK: The tour

  /// The stores whose tour was closed or finished (`typle-r:welcome-dismissed`, an array of account ids as on the web).
  private var welcomeDismissed: Bool {
    (defaults.stringArray(forKey: "typle-r:welcome-dismissed") ?? []).contains(store.accountId)
  }

  func dismissWelcome() {
    var marks = defaults.stringArray(forKey: "typle-r:welcome-dismissed") ?? []
    guard !marks.contains(store.accountId) else { return }
    marks.append(store.accountId)
    defaults.set(marks, forKey: "typle-r:welcome-dismissed")
  }

  /// Adds the lists of the chosen official packs; `replacing` the starting lists before the first save.
  func addOfficialPacks(_ entries: [OfficialPack], replacing: Bool) async throws {
    try await apply { try await $0.addOfficialPacks(entries, replacing: replacing) }
  }

  func saveList(_ list: WordList, editing: Bool) async throws {
    try await apply { try await $0.saveList(list, editing: editing) }
  }

  @discardableResult
  func duplicateList(id: String) async throws -> WordList {
    let current = store
    let (next, copy) = try await current.duplicateList(id: id) { n in n == 1 ? L("lists.copySuffix") : L("lists.copySuffixNumbered", n) }
    if current === store { document = next }
    return copy
  }

  func deleteList(id: String) async throws {
    try await apply { try await $0.deleteList(id: id) }
  }

  func addRecord(_ record: StoredRecord, listId: String) async throws {
    try await apply { try await $0.addRecord(record, listId: listId) }
  }

  func deleteRecord(_ record: StoredRecord, listId: String) async throws {
    try await apply { try await $0.deleteRecord(record, listId: listId) }
  }

  func saveDevice(_ device: PracticeDevice, editing: Bool) async throws {
    let name = defaultDeviceName
    try await apply { try await $0.saveDevice(device, editing: editing, defaultName: name) }
  }

  func deleteDevice(id: String) async throws {
    try await apply { try await $0.deleteDevice(id: id) }
  }

  func practice(listId: String) {
    practiceRequest = listId
    route = .practice
  }

  func showRankings(listId: String?, mode: PracticeMode = .normal) {
    rankingsList = listId
    rankingsMode = mode
    route = .rankings
  }
}
