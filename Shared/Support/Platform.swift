import Foundation

/// What differs between the iPad app and the Mac app, which build the same sources (Shared/).
enum Platform {
  #if os(macOS)
  /// Names the data in this Mac's file, like `typle-r:device:<accountId>` in the web app.
  static let localAccountId = "mac:local"
  static let resumeIcon = "cursorarrow.click"
  static let demoDeviceName = "MacBook Air（JIS）"
  #else
  static let localAccountId = "ipad:local"
  static let resumeIcon = "hand.tap"
  static let demoDeviceName = "iPad＋Magic Keyboard"
  #endif
}

/// The web app in production, whose guide, about and shared result pages the apps link to.
let webAppURL = URL(string: "https://typle.sparklingstadt.com")!
