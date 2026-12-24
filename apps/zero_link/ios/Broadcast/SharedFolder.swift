import Foundation

/// The folder that the app and its extension share, with the socket between them. The tools that
/// install the app without the App Store give the group a name of their own, which only the profile
/// that they put into the app tells.
enum SharedFolder {
  static var socket: String? {
    let folders = groups.lazy.compactMap {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
    }
    // Short, because the path of a socket has at most 104 bytes.
    return folders.first?.appendingPathComponent("b").path
  }

  private static var groups: [String] {
    let usual = "group.io.github.theexd.zerolink"
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let signed = try? Data(contentsOf: url),
      let start = signed.range(of: Data("<plist".utf8)),
      let end = signed.range(of: Data("</plist>".utf8), in: start.lowerBound..<signed.endIndex)
    else { return [usual] }
    let profile = signed.subdata(in: start.lowerBound..<end.upperBound)
    let plist = try? PropertyListSerialization.propertyList(from: profile, format: nil)
    let entitlements = (plist as? [String: Any])?["Entitlements"] as? [String: Any]
    let named = entitlements?["com.apple.security.application-groups"] as? [String] ?? []
    // Both sides have to choose the same one.
    return named.sorted() + [usual]
  }
}
