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
  /// Asked with `practiceRequest`: practise only some words of the list, like `/play?list=<id>&review=weak`.
  var practiceReviewRequest: ReviewKind? = nil
  /// The list the practice history opens filtered by, like `/records?list=<id>`.
  var recordsList: String? = nil
  /// The packs opened on the pack list. They stay open while a list or pack is edited, so the row is there to return to.
  var openPacks: Set<String> = []
  /// What was just saved, shown for a moment at the bottom of the window (the web app's SaveNotification).
  private(set) var toast: Toast? = nil

  private(set) var store: LocalWorkspaceStore
  /// The workspace as saved: packs and lists in the saved shape, devices and interests.
  private(set) var document: WorkspaceDocument? = nil {
    didSet { lists = document.map { viewLists($0.library) } ?? [] }
  }
  /// The lists as the screens see them (viewLists): each with its pack's category and tags, and a group when its pack
  /// holds others.
  private(set) var lists: [WordList] = []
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
  /// 特殊文字の簡易入力 and 大文字・小文字を区別しない (src/lib/inputSettings.ts): how practice matches typed characters,
  /// remembered on this device. Both are off by default.
  private(set) var simpleSpecialInput: Bool
  private(set) var ignoreCase: Bool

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
    simpleSpecialInput = defaults.bool(forKey: Self.simpleSpecialInputKey)
    ignoreCase = defaults.bool(forKey: Self.ignoreCaseKey)
    #if DEBUG
    if let fresh = DemoData.freshStore(defaults: defaults) {
      store = fresh
      return
    }
    if let demo = DemoData.store(defaults: defaults) {
      store = demo
      selectedDeviceId = nil
      if let name = defaults.string(forKey: "TypleRoute") {
        switch name {
        case "editList": self.route = .editList(DemoData.ownListId)
        case "editWritingList": self.route = .editList("demo-writing")
        // A followed list opens the notice in place of the editor.
        case "editFollowedList": self.route = .editList(DemoData.followedListId)
        case "editPack": self.route = .editPack(DemoData.ownPackId)
        case "editFollowedPack": self.route = .editPack(DemoData.followedPackId)
        // The pack list with the first followed pack opened.
        case "packsOpen": self.route = .packs(pack: DemoData.followedPackId, list: nil)
        default: if let route = Route(name: name) { self.route = route }
        }
      }
      rankingsList = defaults.string(forKey: "TypleRankingsList")
      // `-TypleReview weak`: the practice screen on the weak words of the first list with records.
      if defaults.string(forKey: "TypleReview") == "weak", let list = DemoData.document().lists.first(where: { $0.writing == nil && !$0.records.isEmpty }) {
        practice(listId: list.id, review: .weak)
      }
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

  private static let simpleSpecialInputKey = "typle-r:simple-special-input"
  private static let ignoreCaseKey = "typle-r:ignore-case"

  /// The typing options the input settings turn on (useTypingOptions); a change applies to the next key typed.
  var typingOptions: TypingOptions { TypingOptions(ignoreAccents: simpleSpecialInput, ignoreCase: ignoreCase) }

  func setSimpleSpecialInput(_ enabled: Bool) {
    simpleSpecialInput = enabled
    defaults.set(enabled, forKey: Self.simpleSpecialInputKey)
  }

  func setIgnoreCase(_ enabled: Bool) {
    ignoreCase = enabled
    defaults.set(enabled, forKey: Self.ignoreCaseKey)
  }

  func navigate(_ route: Route) {
    self.route = route
  }

  /// Says that something was saved, like the web app's notify().
  func notify(_ text: String) {
    toast = Toast(text: text)
  }

  func dismissToast(_ toast: Toast) {
    if self.toast == toast { self.toast = nil }
  }

  func setLiveStatsVisible(_ visible: Bool) {
    liveStatsVisible = visible
    defaults.set(!visible, forKey: "typle-r:live-stats-hidden")
  }

  var library: Library { document?.library ?? .empty }
  var packs: [WordPack] { document?.packs ?? [] }
  /// The lists maxLists counts: those not in a followed pack.
  var ownListCount: Int { TypleCore.ownListCount(library) }
  /// The packs a list can be put in: those not followed.
  var ownPacks: [WordPack] { TypleCore.ownPacks(packs) }
  var followedPackCount: Int { TypleCore.followedPackCount(packs) }
  /// The interests chosen; every one until some are saved.
  var interests: [String] { document?.interests ?? defaultInterests }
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

  /// Applies a change to the whole document and saves it (the store's `update`).
  @discardableResult
  func updateDocument(_ transform: (WorkspaceDocument) throws -> WorkspaceDocument) async throws -> WorkspaceDocument {
    let current = store
    let next = try await current.update(transform)
    if current === store {
      document = next
      revision = current.revision
    }
    return next
  }

  /// Applies a change to the packs and lists and saves it, like updateLibrary in the web app.
  @discardableResult
  func updateLibrary(_ transform: (Library) throws -> Library) async throws -> Library {
    try await updateDocument { document in
      var document = document
      document.library = try transform(document.library)
      return document
    }.library
  }

  func setInterests(_ interests: [String]) async throws {
    let normalized = normalizeInterests(interests)
    try await updateDocument { document in
      var document = document
      document.interests = normalized
      return document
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

  /// Follows the chosen official packs. Before the first save the starter packs are only shown, so `replacing` them follows
  /// the chosen packs alone, and keeps the interests chosen in the tour.
  func addOfficialPacks(_ entries: [OfficialPack], replacing: Bool, interests: [String]? = nil) async throws {
    try await updateDocument { document in
      var document = document
      document.library = try followOfficialPacks(replacing ? .empty : document.library, entries)
      if let interests { document.interests = normalizeInterests(interests) }
      return document
    }
  }

  /// Saves a list from the list editor, in the shape the screens see it; a list of a followed pack is refused (packFollowed).
  func saveList(_ list: WordList, editing: Bool) async throws {
    try await updateLibrary { try saveViewList($0, list, editing: editing) }
  }

  @discardableResult
  func duplicateList(id: String) async throws -> WordList {
    let copyId = randomId()
    let suffix = { [unowned self] (n: Int) in copySuffix(n) }
    var copy: WordList?
    try await updateLibrary { library in
      let result = try duplicateListInLibrary(library, id: id, copyId: copyId, suffix: suffix)
      copy = result.copy
      return result.library
    }
    return copy!
  }

  func deleteList(id: String) async throws {
    try await updateLibrary { try deleteListInLibrary($0, id: id) }
  }

  /// The mark of the nth copy of a list or pack: （コピー）, （コピー2）…
  func copySuffix(_ n: Int) -> String {
    n == 1 ? L("lists.copySuffix") : L("lists.copySuffixNumbered", n)
  }

  /// Saves a change that adds a pack with the given new ids, and returns the pack as saved (its name may have gained
  /// （2）, （3）…).
  @discardableResult
  func addPack(ids: NewPackIds, _ change: @escaping (Library, NewPackIds) throws -> Library) async throws -> WordPack {
    let saved = try await updateLibrary { try change($0, ids) }
    guard let pack = saved.packs.first(where: { $0.id == ids.pack }) else { throw TypleError("packDeleted") }
    return pack
  }

  /// Copies a pack and its lists, without records, into a pack of one's own (copyPack).
  @discardableResult
  func copyPack(id: String) async throws -> WordPack {
    let count = library.lists.filter { $0.packId == id }.count
    let suffix = { [unowned self] (n: Int) in copySuffix(n) }
    return try await addPack(ids: .random(count)) { try TypleCore.copyPack($0, packId: id, ids: $1, suffix: suffix) }
  }

  /// Adds a pack file as a new pack (importPackFile).
  @discardableResult
  func importPack(_ file: PackFile) async throws -> WordPack {
    try await addPack(ids: .random(file.lists.count)) { try importPackFile($0, file, ids: $1) }
  }

  /// Follows an official pack (followPack): it is added at the end.
  @discardableResult
  func follow(_ entry: OfficialPack) async throws -> WordPack {
    try await addPack(ids: followIds(entry)) { try followPack($0, catalogId: entry.catalogId, ids: $1) }
  }

  /// Deletes a pack with its lists and records; a followed pack is unfollowed this way.
  func deletePack(id: String) async throws {
    try await updateLibrary { try TypleCore.deletePack($0, packId: id) }
  }

  func addRecord(_ record: StoredRecord, listId: String) async throws {
    try await updateLibrary { try TypleCore.addRecord($0, listId: listId, record: record) }
  }

  /// Keeps a finished practice of a list's weak words on the list, so the words typed right in it are weak no longer.
  func saveWeakReview(_ review: WeakReview, listId: String) async throws {
    try await updateLibrary { library in
      var library = library
      library.lists = setWeakReview(library.lists, listId: listId, review: review)
      return library
    }
  }

  func deleteRecord(_ record: StoredRecord, listId: String) async throws {
    try await updateLibrary { library in
      var library = library
      library.lists = removeRecord(library.lists, listId: listId, record: record)
      return library
    }
  }

  func saveDevice(_ device: PracticeDevice, editing: Bool) async throws {
    let name = defaultDeviceName
    try await updateDocument { document in
      var document = document
      document.devices = try TypleCore.saveDevice(document.devices, device, editing: editing, defaultName: name)
      return document
    }
  }

  func deleteDevice(id: String) async throws {
    try await updateDocument { document in
      var document = document
      document.devices.removeAll { $0.id == id }
      return document
    }
  }

  /// Opens the practice screen on a list; `review: .weak` practises only its weak words, unrecorded (the home screen).
  func practice(listId: String, review: ReviewKind? = nil) {
    practiceReviewRequest = review
    practiceRequest = listId
    route = .practice
  }

  func showRecords(listId: String?) {
    recordsList = listId
    route = .records
  }

  func showRankings(listId: String?, mode: PracticeMode = .normal) {
    rankingsList = listId
    rankingsMode = mode
    route = .rankings
  }
}

/// A save's confirmation (AppModel.notify). Each is new, so the same text said twice is shown twice.
struct Toast: Equatable {
  let id = UUID()
  var text: String
}
