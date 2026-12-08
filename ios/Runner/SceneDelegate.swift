import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {

}

/// Empfängt Rezept-Dateien (.rlrezept) über „Öffnen mit Rührlink“ (Dateien, Mail, Messenger) und reicht
/// Name + Inhalt an Flutter weiter (lib/features/rezepte/rezept_teilen.dart) – Gegenstück zu MainActivity.kt.
///
/// Bewusst ein kleiner eigener Kanal statt eines Pakets: gelesen wird nur die eine Datei, die der Nutzer
/// übergibt, nichts geht nach außen. Flutter holt die Datei mit „pending“ ab; kommt eine neue, während die
/// App läuft, meldet „available“ das.
///
/// Steht hier statt in einer eigenen Datei: jede neue Swift-Datei müsste von Hand in project.pbxproj
/// eingetragen werden. Die URLs kommen über Flutters Scene-Lifecycle für Plugins (addSceneDelegate) –
/// SceneDelegate selbst darf die Methoden nicht überschreiben, sonst fällt Flutters eigene Behandlung weg.
final class RezeptDateiEmpfang: NSObject, FlutterSceneLifeCycleDelegate {
  static let shared = RezeptDateiEmpfang()

  private static let kanal = "de.ruehrlink.app/rezept_datei"
  /// Wie RezeptGrenzen.dateiBytes in der App.
  private static let maxBytes = 16 * 1024 * 1024

  private var channel: FlutterMethodChannel?
  private var pending: URL?

  func verbinde(_ registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: Self.kanal, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "pending" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let url = self?.pending else {
        result(nil)
        return
      }
      self?.pending = nil
      // Lesen nicht im UI-Thread (Datei kann einige MB groß sein).
      DispatchQueue.global(qos: .userInitiated).async {
        let data = Self.lesen(url)
        DispatchQueue.main.async { result(data) }
      }
    }
    self.channel = channel
    registrar.addSceneDelegate(self)
  }

  // Selektoren ausdrücklich: so ruft Flutter die Methoden sicher auf, egal wie Swift die Namen importiert.
  @objc(scene:willConnectToSession:options:)
  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let contexts = connectionOptions?.urlContexts else { return false }
    return empfange(contexts)
  }

  @objc(scene:openURLContexts:)
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    return empfange(URLContexts)
  }

  private func empfange(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard let url = contexts.map(\.url).first(where: { $0.pathExtension.lowercased() == "rlrezept" })
    else { return false }
    pending = url
    // Beim Kaltstart steht der Kanal evtl. noch nicht – dann holt Dart beim Start mit „pending“ ab.
    channel?.invokeMethod("available", arguments: nil)
    return true
  }

  private static func lesen(_ url: URL) -> [String: Any] {
    let zugriff = url.startAccessingSecurityScopedResource()
    defer {
      if zugriff { url.stopAccessingSecurityScopedResource() }
      aufraeumen(url)
    }
    if let groesse = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, groesse > maxBytes {
      return ["error": "size"]
    }
    guard let data = try? Data(contentsOf: url) else { return ["error": "read"] }
    if data.count > maxBytes { return ["error": "size"] }
    return ["name": url.lastPathComponent, "bytes": FlutterStandardTypedData(bytes: data)]
  }

  /// iOS legt eine Kopie in Documents/Inbox der App ab – nach dem Lesen nicht mehr gebraucht.
  private static func aufraeumen(_ url: URL) {
    guard
      let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
      url.standardizedFileURL.path.hasPrefix(docs.appendingPathComponent("Inbox").standardizedFileURL.path)
    else { return }
    try? FileManager.default.removeItem(at: url)
  }
}
