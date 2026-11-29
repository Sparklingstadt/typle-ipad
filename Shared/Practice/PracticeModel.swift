import Foundation
import Observation
import TypleCore

enum SaveState {
  case idle, saving, saved, failed
}

/// What a review practises (ReviewKind in src/hooks/usePractice.ts): the words missed in the run just finished, or the
/// list's weak words (from the home screen). A review is not recorded.
enum ReviewKind {
  case missed, weak
}

/// One practice run (src/hooks/usePractice.ts): the session, the device it started on and saving its record.
@MainActor
@Observable
final class PracticeModel {
  private(set) var listId: String? = nil
  private(set) var session = TypingSession()
  /// The device chosen when the run started; changing the choice mid-run does not change the record.
  private(set) var practiceDevice: PracticeDevice? = nil
  /// Whether an input method is composing text in the field.
  private(set) var composing = false
  private(set) var record: StoredRecord? = nil
  private(set) var saveState = SaveState.idle
  var focusRequest = 0
  /// How this run is practised; it stays for the run even if the list's mark is taken off meanwhile.
  private(set) var mode = PracticeMode.normal
  /// The language a Handwriting run is read in, taken from the list when the run starts.
  private(set) var language = WritingLanguage.en
  /// What the last check of a Handwriting word read, shown until the word is judged again or another starts.
  private(set) var writingFeedback: WritingFeedback? = nil
  /// Counts restarts, so that a recognition started in one run never judges the next.
  private(set) var run = 0
  /// A review practises only `reviewWords` of the list and is not recorded. A finished review of the weak words is kept
  /// on the list instead (`weakReview`), so that the words typed right in it are weak no longer.
  private(set) var review: ReviewKind? = nil
  private(set) var reviewWords: [Word]? = nil
  /// The weak review of a finished review of the weak words, kept here to try saving it again.
  private var weakReview: WeakReview? = nil

  enum WritingFeedback: Equatable {
    case read(String)
    case unreadable
  }

  var finished: Bool { session.finishedAt != nil }
  var started: Bool { session.startedAt != nil }
  var running: Bool { started && !finished }

  /// The list being practised: during a review, with only the words reviewed.
  func list(in lists: [WordList]) -> WordList? {
    guard var list = lists.first(where: { $0.id == listId }) ?? lists.first else { return nil }
    if let reviewWords, list.id == listId { list.words = reviewWords }
    return list
  }

  /// Starts again, on another list and in another mode when given. `review` practises only those words of the list;
  /// without it (or with no words) the whole list is practised.
  func restart(listId: String? = nil, mode: PracticeMode? = nil, language: WritingLanguage? = nil, review: (kind: ReviewKind, words: [Word])? = nil) {
    if let listId { self.listId = listId }
    if let mode { self.mode = mode }
    if let language { self.language = language }
    if let review, !review.words.isEmpty {
      self.review = review.kind
      reviewWords = review.words
    } else {
      self.review = nil
      reviewWords = nil
    }
    weakReview = nil
    session = TypingSession()
    writingFeedback = nil
    run += 1
    practiceDevice = nil
    composing = false
    record = nil
    saveState = .idle
    focusRequest += 1
  }

  /// Shows the list without starting a run, keeping a run already in progress on it.
  func select(_ id: String?) {
    if id != listId {
      listId = id
      review = nil
      reviewWords = nil
    }
  }

  func setComposing(_ value: Bool) { composing = value }

  func enter(_ value: String, list: WordList, device: PracticeDevice?, app: AppModel) {
    guard record == nil else { return }
    let now = (Date().timeIntervalSince1970 * 1000).rounded()
    let next = typeInput(session, words: list.words, value: value, now: now, options: app.typingOptions)
    if session.startedAt == nil && next.startedAt != nil { practiceDevice = device }
    finish(next, list: list, app: app)
  }

  /// Recall: shows the rest of the current word, counting it as mistakes once. Revealing also starts the clock.
  func reveal(list: WordList, device: PracticeDevice?, app: AppModel) {
    guard record == nil, !finished else { return }
    let next = revealAnswer(session, words: list.words, now: now)
    if session.startedAt == nil && next.startedAt != nil { practiceDevice = device }
    session = next
    focusRequest += 1
  }

  // MARK: Handwriting

  var now: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

  /// Runs the clock from the first stroke, on the device chosen then.
  func beginWriting(device: PracticeDevice?) {
    guard mode == .writing, record == nil, !finished else { return }
    if session.startedAt == nil { practiceDevice = device }
    session = startWriting(session, now: now)
  }

  /// Judges what was written. A silent check (after a pause in writing, or as the field changes) only moves on. `at` is
  /// when the writing was done, such as the end of the last stroke, so that the wait for a silent reading is not timed.
  func judge(_ candidates: [String], list: WordList, explicit: Bool, device: PracticeDevice?, app: AppModel, at time: Double? = nil) {
    guard mode == .writing, record == nil, !finished else { return }
    if session.startedAt == nil { practiceDevice = device }
    let index = session.index
    let next = judgeWriting(session, words: list.words, candidates: candidates, now: time ?? now, language: language,
                            options: app.typingOptions, explicit: explicit)
    if next.index != index || next.finishedAt != nil {
      writingFeedback = nil
    } else if explicit {
      let read = candidates.first { !normalizeWriting($0, language: language).isEmpty }
      writingFeedback = read.map { .read($0) } ?? .unreadable
    }
    finish(next, list: list, app: app)
  }

  func skip(list: WordList, device: PracticeDevice?, app: AppModel) {
    guard mode == .writing, record == nil, !finished else { return }
    if session.startedAt == nil { practiceDevice = device }
    writingFeedback = nil
    finish(skipWord(session, words: list.words, now: now), list: list, app: app)
  }

  /// Stops the clock while the app is in the background or the field has lost focus.
  func pause() {
    session = pauseSession(session, now: now)
  }

  private func finish(_ next: TypingSession, list: WordList, app: AppModel) {
    let wasFinished = finished
    listId = list.id
    session = next
    guard next.finishedAt != nil, !wasFinished else { return }
    if let review {
      // Only a typed review of the weak words is kept: Handwriting runs never count towards them.
      if review == .weak, mode != .writing, let weakReview = try? weakReviewOf(next, words: list.words) {
        self.weakReview = weakReview
        saveWeakReview(weakReview, listId: list.id, app: app)
      }
      return
    }
    guard let record = try? makeRecord(next, words: list.words, id: randomId(), device: practiceDevice, mode: mode) else { return }
    self.record = record
    save(record, listId: list.id, app: app)
  }

  func retrySave(app: AppModel) {
    guard let listId else { return }
    if let weakReview { saveWeakReview(weakReview, listId: listId, app: app) }
    else if let record { save(record, listId: listId, app: app) }
  }

  private func saveWeakReview(_ review: WeakReview, listId: String, app: AppModel) {
    saveState = .saving
    let run = run
    Task {
      do {
        try await app.saveWeakReview(review, listId: listId)
        if self.run == run { saveState = .saved }
      } catch {
        if self.run == run { saveState = .failed }
      }
    }
  }

  private func save(_ record: StoredRecord, listId: String, app: AppModel) {
    saveState = .saving
    Task {
      do {
        try await app.addRecord(record, listId: listId)
        if self.record == record { saveState = .saved }
      } catch {
        if self.record == record { saveState = .failed }
      }
    }
  }
}
