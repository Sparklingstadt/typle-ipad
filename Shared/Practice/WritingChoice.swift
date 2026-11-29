import Foundation
import Observation
import TypleCore

/// How Handwriting is written: on the canvas, which Vision reads, or into a field by the system's handwriting input
/// (Scribble, the trackpad's handwriting).
enum WritingMethod: String {
  case canvas, system
}

/// Whether lists marked for Handwriting are practised by typing or by hand, and how (src/lib/writingMode.ts), and
/// whether typing asks for the answer from memory (recall, src/lib/practiceMode.ts). One choice for the device,
/// remembered in UserDefaults; only `writing` and `recall` are written, as the web app does.
@MainActor
@Observable
final class WritingChoice {
  private static let modeKey = "writingMode"
  private static let methodKey = "writingMethod"
  private static let practiceModeKey = "typle-r:practice-mode"

  var writing: Bool {
    didSet {
      if writing { UserDefaults.standard.set("writing", forKey: Self.modeKey) }
      else { UserDefaults.standard.removeObject(forKey: Self.modeKey) }
    }
  }

  var method: WritingMethod {
    didSet { UserDefaults.standard.set(method.rawValue, forKey: Self.methodKey) }
  }

  /// 思い出して打つ: the answer is hidden and the annotation shown without it.
  var recall: Bool {
    didSet {
      if recall { UserDefaults.standard.set("recall", forKey: Self.practiceModeKey) }
      else { UserDefaults.standard.removeObject(forKey: Self.practiceModeKey) }
    }
  }

  init() {
    recall = UserDefaults.standard.string(forKey: Self.practiceModeKey) == "recall"
    writing = UserDefaults.standard.string(forKey: Self.modeKey) == "writing"
    method = UserDefaults.standard.string(forKey: Self.methodKey).flatMap(WritingMethod.init) ?? .canvas
  }

  /// The mode a run on `list` starts in: Handwriting takes over the card, otherwise recall or normal as chosen.
  func mode(for list: WordList?) -> PracticeMode {
    currentMode(writing: practiceMode(list, writing: writing) == .writing, started: false, runMode: nil, chosen: recall ? .recall : .normal)
  }
}
