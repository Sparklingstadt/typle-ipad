import Foundation

/// The web app's pages, in the order of its sidebar.
enum Route: Hashable {
  case home, welcome, practice, records, rankings
  /// 単語パック (/edit). `pack` opens that pack and points at its row (`/edit?pack=<id>`), and `list` points at a list in
  /// it, as the pack and list screens ask after saving.
  case packs(pack: String?, list: String?)
  /// 単語一覧 (/words). `listId` is the list shown (`/words?list=<id>`); without it the first list is shown.
  case words(listId: String?)
  /// 単語リストを作成 (/create). `pack`, a pack's 「リストを追加」, adds the list to that pack (`/create?pack=<id>`).
  case newList(pack: String?)
  case editList(String)
  /// パックを作成 (/packs/create) and a pack's own page (/packs/edit?pack=<id>).
  case createPack, editPack(String)
  /// 公式パック (/packs/catalog).
  case catalog
  /// 関心 (/interests).
  case interests
  case general, input, devices

  /// The pack list, with nothing opened or pointed at.
  static var lists: Route { .packs(pack: nil, list: nil) }
  /// A new list with a pack of its own.
  static var createList: Route { .newList(pack: nil) }

  /// The sidebar item a page belongs to: the list and pack pages and the catalog belong to 単語パック, as /edit, /create,
  /// /packs/edit and /packs/catalog do; パックを作成 has its own item.
  var navigationItem: Route {
    switch self {
    case .packs, .newList, .editList, .editPack, .catalog: return .lists
    case .welcome: return .home
    case .words: return .words(listId: nil)
    default: return self
    }
  }

  /// For launch arguments (`-TypleRoute records`) when taking screenshots.
  init?(name: String) {
    let routes: [String: Route] = ["home": .home, "welcome": .welcome, "practice": .practice, "records": .records, "rankings": .rankings,
                                   "lists": .lists, "words": .words(listId: nil), "createList": .createList, "createPack": .createPack, "catalog": .catalog,
                                   "interests": .interests, "general": .general, "input": .input, "devices": .devices]
    guard let route = routes[name] else { return nil }
    self = route
  }
}
