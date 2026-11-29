import Foundation

// src/lib/sampleLists.ts (typle-r v2.67.0): two lists with a week of practice, for the preview of the home screen before
// the first record. Every value is fixed but the dates, which are placed in the week that starts at weekStart and the
// one before. The sample is in Japanese in every language, as the web app's is.

public let sampleDevice = PracticeDevice(id: "demo-device", name: "MacBook", layout: "US")

/// The sample lists at now, in the week that starts at weekStart (no later than now): eight runs spread evenly between
/// its start and now, so the week's summary is filled on any day, and three in the week before, so the comparison with
/// last week has something to compare.
public func sampleLists(now: Date, weekStart: Date) -> [WordList] {
  let start = weekStart.timeIntervalSince1970
  let span = now.timeIntervalSince1970 - start
  let day = 24.0 * 3600
  func thisWeek(_ slot: Double) -> Date { Date(timeIntervalSince1970: start + span * slot / 9) }
  func lastWeek(_ daysBefore: Double) -> Date { Date(timeIntervalSince1970: start - daysBefore * day + 21 * 3600) }
  func word(_ input: String, _ annotation: String) -> Word { Word(display: input, input: input, annotation: annotation) }
  /// A run that went wrong once on each of `missed` (none for a perfect run).
  func run(_ id: String, _ at: Date, _ time: Double, _ accuracy: Double, _ wordCount: Int, _ missed: [String] = []) -> StoredRecord {
    StoredRecord(id: id, time: time, date: isoString(at), mistakes: missed.count, accuracy: accuracy, device: sampleDevice,
                 wordCount: wordCount, missed: missed.isEmpty ? nil : missed.map { MissedWord(word: $0, count: 1) })
  }
  let created = isoString(Date(timeIntervalSince1970: start - 7 * day))
  return [
    WordList(id: "demo-git", name: "よく使う Git コマンド", words: [
      word("git status", "作業ツリーの状態を見る"), word("git add -p", "変更を少しずつステージする"),
      word("git commit --amend", "直前のコミットを直す"), word("git switch -c", "新しいブランチを作って移る"),
      word("git log --oneline", "履歴を1行ずつ見る"), word("git rebase -i", "コミットを並べ替える・まとめる"),
      word("git stash", "変更を一時的に退避する"),
    ], records: [
      run("demo-git-1", lastWeek(3), 42.8, 91.4, 7, ["git rebase -i", "git commit --amend"]),
      run("demo-git-2", lastWeek(1), 38.1, 94.2, 7, ["git rebase -i"]),
      run("demo-git-3", thisWeek(1), 33.5, 97.1, 7, ["git add -p"]), run("demo-git-4", thisWeek(3), 31.9, 97.6, 7, ["git rebase -i"]),
      run("demo-git-5", thisWeek(5), 29.4, 100, 7), run("demo-git-6", thisWeek(7), 27.6, 100, 7),
    ], createdAt: created, category: "プログラミング", tags: ["Git"], group: "Git"),
    WordList(id: "demo-words", name: "ITの英単語", words: [
      word("deploy", "配置する・公開する"), word("deprecate", "非推奨にする"), word("idempotent", "何度実行しても同じ結果になる"),
      word("latency", "遅延"), word("throughput", "処理量"), word("fallback", "代わりの手段"),
    ], records: [
      run("demo-words-1", lastWeek(2), 35.2, 88.9, 6, ["idempotent", "throughput"]),
      run("demo-words-2", thisWeek(2), 30.7, 93.8, 6, ["idempotent"]),
      run("demo-words-3", thisWeek(4), 28.3, 95.5, 6, ["deprecate"]), run("demo-words-4", thisWeek(6), 26.1, 97.0, 6, ["idempotent"]),
      run("demo-words-5", thisWeek(8), 24.8, 100, 6),
    ], createdAt: created, category: "語学", tags: ["英語"], group: "英単語"),
  ]
}
