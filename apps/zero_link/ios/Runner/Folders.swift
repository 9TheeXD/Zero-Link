import Flutter
import UIKit
import UniformTypeIdentifiers

/// Folders outside this app that its owner opened for it, as `lib/ssh/folders.dart` asks. A bookmark
/// keeps the right to each one, which is used while the app runs: Dart and Rust read them by their paths.
final class Folders: NSObject, UIDocumentPickerDelegate {
  /// Without a URL while it cannot be opened, as on a drive that is not plugged in.
  private struct Folder {
    var bookmark: Data
    let url: URL?
  }

  private static let saved = "folders"
  private lazy var folders: [Folder] = {
    let saved = UserDefaults.standard.array(forKey: Folders.saved) as? [Data] ?? []
    return saved.map(Folders.open)
  }()
  private var asked: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "zero_link/folders", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        let path = call.arguments as? String ?? ""
        switch call.method {
        case "list": result(self?.list())
        case "add": self?.ask(result)
        case "remove":
          self?.remove(path)
          result(nil)
        case "fetch": self?.fetch(path, result)
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  private static func open(_ bookmark: Data) -> Folder {
    var isStale = false
    guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale),
      url.startAccessingSecurityScopedResource()
    else { return Folder(bookmark: bookmark, url: nil) }
    let fresh = isStale ? try? url.bookmarkData() : nil
    return Folder(bookmark: fresh ?? bookmark, url: url)
  }

  private func save() {
    UserDefaults.standard.set(folders.map(\.bookmark), forKey: Self.saved)
  }

  /// The path and the name of each.
  private func list() -> [[String]] {
    let found = folders.compactMap(\.url)
    save()
    return found.map { url in
      let name = try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName
      return [url.path, name ?? url.lastPathComponent]
    }
  }

  private func ask(_ result: @escaping FlutterResult) {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let page = scenes.compactMap(\.keyWindow).first?.rootViewController else {
      return result(nil)
    }
    // Of a picker that went without a word.
    answer(nil)
    asked = result
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
    picker.delegate = self
    page.present(picker, animated: true)
  }

  /// With the path of the new one, or nil for none.
  private func answer(_ said: Any?) {
    asked?(said)
    asked = nil
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { answer(nil) }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    guard let url = urls.first else { return answer(nil) }
    if folders.contains(where: { $0.url?.path == url.path }) { return answer(url.path) }
    guard url.startAccessingSecurityScopedResource() else {
      return answer(FlutterError(code: "folder", message: "iOS did not open it", details: nil))
    }
    do {
      folders.append(Folder(bookmark: try url.bookmarkData(), url: url))
      save()
      answer(url.path)
    } catch {
      url.stopAccessingSecurityScopedResource()
      answer(FlutterError(code: "folder", message: error.localizedDescription, details: nil))
    }
  }

  private func remove(_ path: String) {
    guard let at = folders.firstIndex(where: { $0.url?.path == path }) else { return }
    folders.remove(at: at).url?.stopAccessingSecurityScopedResource()
    save()
  }

  /// Brings what is only in a cloud to this device, all of a folder too, before somebody reads it.
  private func fetch(_ path: String, _ result: @escaping FlutterResult) {
    guard folders.contains(where: { $0.url.map { path.hasPrefix($0.path + "/") } ?? false }) else {
      return result(nil)
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let top = URL(fileURLWithPath: path)
      var wanted = [top]
      let inside = FileManager.default.enumerator(at: top, includingPropertiesForKeys: nil)
      while let item = inside?.nextObject() as? URL {
        // `.name.icloud` stands for a file that is not here.
        let name = item.lastPathComponent
        if name.hasPrefix("."), name.hasSuffix(".icloud") {
          let real = String(name.dropFirst().dropLast(".icloud".count))
          wanted.append(item.deletingLastPathComponent().appendingPathComponent(real))
        }
      }
      var failure: NSError?
      for url in wanted where failure == nil {
        NSFileCoordinator().coordinate(
          readingItemAt: url, options: .withoutChanges, error: &failure
        ) { _ in }
      }
      let error = failure.map {
        FlutterError(code: "cloud", message: $0.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(error) }
    }
  }
}
