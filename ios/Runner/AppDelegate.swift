import Flutter
import ImageIO
import OSLog
import UIKit
import MSAL
import Photos
import UniformTypeIdentifiers
import UserNotifications
import QuickLook

@objc(AnimalRecordViewController)
final class AnimalRecordViewController: FlutterViewController {
  override var prefersStatusBarHidden: Bool { false }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  // Scene windows replace UIApplicationDelegate.window under UIScene.
  private var presentationRootViewController: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive }
      ?? scenes.first { $0.activationState == .foregroundInactive }
    return scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
      ?? scene?.windows.first?.rootViewController
  }
  private let sharedFilesChannelName = "com.animalrecord/shared_files"
  private let shareLog = Logger(subsystem: "com.animalRecord.animalRecord", category: "SharedFiles")
  private let fileDownloadChannelName = "com.animalrecord/file_download"
  private let sharedAppGroup = "group.com.animalRecord.animalRecord.shared"
  private let sharedQueueFile = "shared_files.json"
  private var sharedFilesChannel: FlutterMethodChannel?
  private var fileDownloadChannel: FlutterMethodChannel?
  private var flutterIsReadyForSharedFiles = false
  private var pendingDocumentFiles: [[String: String]] = []
  private var pendingDocumentExportResult: FlutterResult?
  private var pendingDocumentExportURL: URL?
  private var keepDocumentPreview = false
  private let downloadAlerts = DownloadNotificationDelegate()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let didFinishLaunching = super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
    downloadAlerts.install()
    downloadAlerts.onOpenFile = { [weak self] fileName in
      self?.openDownloadPreview(named: fileName)
    }

    return didFinishLaunching
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    configureChannels(messenger: engineBridge.applicationRegistrar.messenger())
    // Plugins can install their notification delegate during registration.
    downloadAlerts.install()
  }

  private func configureChannels(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.animalrecord/push_alerts", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "openSettings" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let path: String
        if #available(iOS 16.0, *) {
          path = UIApplication.openNotificationSettingsURLString
        } else {
          path = UIApplication.openSettingsURLString
        }
        guard let url = URL(string: path) else {
          result(false)
          return
        }
        UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
      }

    sharedFilesChannel = FlutterMethodChannel(
      name: sharedFilesChannelName,
      binaryMessenger: messenger
    )
    sharedFilesChannel?.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getInitialSharedFiles" else {
        result(FlutterMethodNotImplemented)
        return
      }
      // Dart installs its incoming-method handler before requesting the
      // initial files. From this point live deliveries are safe; before it,
      // keep files persisted so a cold launch cannot lose the intent.
      self?.flutterIsReadyForSharedFiles = true
      let files = self?.consumeAllSharedFiles() ?? []
      if !files.isEmpty { self?.shareLog.info("Initial files delivered to Flutter") }
      result(files)
    }

    fileDownloadChannel = FlutterMethodChannel(
      name: fileDownloadChannelName,
      binaryMessenger: messenger
    )
    fileDownloadChannel?.setMethodCallHandler { [weak self] call, result in
      if call.method == "notifyDownloadComplete" {
        if let arguments = call.arguments as? [String: Any],
           let title = arguments["title"] as? String, !title.isEmpty,
           let fileName = arguments["fileName"] as? String {
          self?.downloadAlerts.show(
            title: title, fileName: fileName,
            previewName: arguments["savedFile"] as? String
          )
        }
        result(nil)
        return
      }
      guard call.method == "saveFile" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
            let fileName = arguments["fileName"] as? String,
            !fileName.isEmpty,
            let mimeType = arguments["mimeType"] as? String,
            !mimeType.isEmpty,
            let typedData = arguments["bytes"] as? FlutterStandardTypedData,
            !typedData.data.isEmpty
      else {
        result(FlutterError(
          code: "INVALID_DOWNLOAD",
          message: "No hay un archivo válido para descargar.",
          details: nil
        ))
        return
      }

      if mimeType.hasPrefix("image/") {
        self?.savePhotoToLibrary(
          named: fileName,
          data: typedData.data,
          result: result
        )
        return
      }

      self?.presentDocumentExporter(
        named: fileName,
        data: typedData.data,
        keepPreview: arguments["keepPreview"] as? Bool == true,
        result: result
      )
    }
  }

  private func savePhotoToLibrary(
    named fileName: String,
    data: Data,
    result: @escaping FlutterResult
  ) {
    requestPhotoLibraryAddAccess { granted in
      guard granted else {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "PHOTO_LIBRARY_PERMISSION_DENIED",
            message: "Se necesita permiso para guardar la imagen en Fotos.",
            details: nil
          ))
        }
        return
      }

      var localIdentifier: String?
      PHPhotoLibrary.shared().performChanges {
        let request = PHAssetCreationRequest.forAsset()
        let options = PHAssetResourceCreationOptions()
        options.originalFilename = fileName
        request.addResource(with: .photo, data: data, options: options)
        localIdentifier = request.placeholderForCreatedAsset?.localIdentifier
      } completionHandler: { saved, error in
        DispatchQueue.main.async {
          if saved {
            result(localIdentifier ?? "photos://saved")
          } else {
            result(FlutterError(
              code: "PHOTO_SAVE_FAILED",
              message: "No fue posible guardar la imagen en Fotos.",
              details: error?.localizedDescription
            ))
          }
        }
      }
    }
  }

  private func requestPhotoLibraryAddAccess(
    completion: @escaping (Bool) -> Void
  ) {
    if #available(iOS 14, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        completion(status == .authorized || status == .limited)
      }
    } else {
      PHPhotoLibrary.requestAuthorization { status in
        completion(status == .authorized)
      }
    }
  }

  private func presentDocumentExporter(
    named fileName: String,
    data: Data,
    keepPreview: Bool,
    result: @escaping FlutterResult
  ) {
    guard pendingDocumentExportResult == nil else {
      result(FlutterError(
        code: "DOWNLOAD_IN_PROGRESS",
        message: "Ya hay una descarga en curso.",
        details: nil
      ))
      return
    }

    do {
      let exportDirectory = keepPreview
        ? downloadPreviewDirectory
        : FileManager.default.temporaryDirectory
          .appendingPathComponent("animal_record_downloads", isDirectory: true)
      try FileManager.default.createDirectory(
        at: exportDirectory,
        withIntermediateDirectories: true
      )
      let sourceURL = uniqueDestination(
        in: exportDirectory,
        fileName: fileName
      )
      try data.write(to: sourceURL, options: .atomic)

      guard let presenter = topViewController(from: presentationRootViewController) else {
        try? FileManager.default.removeItem(at: sourceURL)
        result(FlutterError(
          code: "DOWNLOAD_UNAVAILABLE",
          message: "No fue posible abrir Guardar en Archivos.",
          details: nil
        ))
        return
      }

      pendingDocumentExportResult = result
      pendingDocumentExportURL = sourceURL
      keepDocumentPreview = keepPreview
      let documentPicker = UIDocumentPickerViewController(
        forExporting: [sourceURL],
        asCopy: true
      )
      documentPicker.delegate = self
      presenter.present(documentPicker, animated: true)
    } catch {
      result(FlutterError(
        code: "DOWNLOAD_FAILED",
        message: "No fue posible preparar el archivo para descargar.",
        details: error.localizedDescription
      ))
    }
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    finishDocumentExport(saved: !urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishDocumentExport(saved: false)
  }

  private func finishDocumentExport(saved: Bool) {
    let result = pendingDocumentExportResult
    let sourceURL = pendingDocumentExportURL
    let previewName = saved && keepDocumentPreview ? sourceURL?.lastPathComponent : nil
    pendingDocumentExportResult = nil
    pendingDocumentExportURL = nil
    keepDocumentPreview = false
    if let sourceURL, previewName == nil {
      try? FileManager.default.removeItem(at: sourceURL)
    }
    result?(saved ? (previewName ?? "files://saved") : nil)
  }

  private var downloadPreviewDirectory: URL {
    (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory)
      .appendingPathComponent("animal_record_download_previews", isDirectory: true)
  }

  private func openDownloadPreview(named fileName: String) {
    guard (fileName as NSString).lastPathComponent == fileName,
          fileName.lowercased().hasSuffix(".xlsx"),
          let presenter = topViewController(from: presentationRootViewController) else { return }
    let file = downloadPreviewDirectory.appendingPathComponent(fileName)
    guard FileManager.default.fileExists(atPath: file.path) else {
      let alert = UIAlertController(title: "Archivo guardado en Archivos",
        message: "Abre el historial desde la ubicación donde lo guardaste.", preferredStyle: .alert)
      alert.addAction(UIAlertAction(title: "Aceptar", style: .default))
      presenter.present(alert, animated: true)
      return
    }
    presenter.present(DownloadPreviewController(file: file), animated: true)
  }

  private func topViewController(from root: UIViewController?) -> UIViewController? {
    if let presented = root?.presentedViewController {
      return topViewController(from: presented)
    }
    if let navigationController = root as? UINavigationController {
      return topViewController(from: navigationController.visibleViewController)
    }
    if let tabController = root as? UITabBarController {
      return topViewController(from: tabController.selectedViewController)
    }
    return root
  }

  private func uniqueDestination(in directory: URL, fileName: String) -> URL {
    let initial = directory.appendingPathComponent(fileName)
    guard FileManager.default.fileExists(atPath: initial.path) else {
      return initial
    }

    let fileExtension = initial.pathExtension
    let baseName = initial.deletingPathExtension().lastPathComponent
    var copyNumber = 1
    while true {
      let suffix = fileExtension.isEmpty ? "" : ".\(fileExtension)"
      let candidate = directory.appendingPathComponent(
        "\(baseName) (\(copyNumber))\(suffix)"
      )
      if !FileManager.default.fileExists(atPath: candidate.path) {
        return candidate
      }
      copyNumber += 1
    }
  }

  override func application(
      _ app: UIApplication,
      open url: URL,
      options: [UIApplication.OpenURLOptionsKey : Any] = [:]
  ) -> Bool {
      if handleIncomingURL(url, sourceApplication: options[.sourceApplication] as? String) {
          return true
      }
      return super.application(app, open: url, options: options)
  }

  // Shared by legacy app callbacks and scene callbacks, including cold launch.
  func handleIncomingURL(_ url: URL, sourceApplication: String?) -> Bool {
      if url.scheme == "animalrecord-share" {
          deliverSharedFiles()
          return true
      }
      if url.isFileURL {
          return receiveDocument(at: url)
      }
      return MSALPublicClientApplication.handleMSALResponse(url, sourceApplication: sourceApplication)
  }

  func deliverSharedFiles() {
      guard flutterIsReadyForSharedFiles,
            let sharedFilesChannel
      else { return }
      let files = consumeAllSharedFiles()
      guard !files.isEmpty else { return }
      shareLog.info("Live files delivered to Flutter")
      sharedFilesChannel.invokeMethod("sharedFilesReceived", arguments: files)
  }

  private func consumeAllSharedFiles() -> [[String: String]] {
      let files = consumeSharedFiles() + pendingDocumentFiles
      pendingDocumentFiles.removeAll()
      return files
  }

  static func sharedDocumentMetadata(at sourceURL: URL) -> (name: String, type: UTType)? {
      if let knownType = UTType(filenameExtension: sourceURL.pathExtension),
         knownType.conforms(to: .image) || knownType.conforms(to: .pdf) {
          return (sourceURL.lastPathComponent, knownType)
      }
      // Some providers use temporary names without a usable extension.
      guard let image = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
            let identifier = CGImageSourceGetType(image),
            let detected = UTType(identifier as String),
            detected.conforms(to: .image),
            let suffix = detected.preferredFilenameExtension
      else { return nil }
      return (sourceURL.deletingPathExtension().lastPathComponent + "." + suffix, detected)
  }

  private func receiveDocument(at sourceURL: URL) -> Bool {
      shareLog.info("Runner received a file URL")
      let didAccess = sourceURL.startAccessingSecurityScopedResource()
      defer {
          if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
      }
      guard let (originalName, type) = Self.sharedDocumentMetadata(at: sourceURL)
      else {
          shareLog.error("Could not identify incoming document")
          return false
      }

      do {
          let cacheDirectory = FileManager.default.urls(
              for: .cachesDirectory,
              in: .userDomainMask
          )[0].appendingPathComponent("shared_files", isDirectory: true)
          try FileManager.default.createDirectory(
              at: cacheDirectory,
              withIntermediateDirectories: true
          )

          let destination = cacheDirectory.appendingPathComponent(
              "\(UUID().uuidString)-\(originalName)"
          )
          try FileManager.default.copyItem(at: sourceURL, to: destination)

          let file: [String: String] = [
              "path": destination.path,
              "name": originalName,
              "mimeType": type.preferredMIMEType ??
                  (type.conforms(to: .pdf) ? "application/pdf" : "image/jpeg"),
          ]
          if !persistSharedFiles([file]) {
              // Keep an in-memory fallback if the App Group is temporarily
              // unavailable, so an already-running Flutter engine still gets it.
              pendingDocumentFiles.append(file)
          }
          deliverSharedFiles()
          return true
      } catch {
          shareLog.error("Failed to copy document, code: \((error as NSError).code)")
          return false
      }
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
      super.applicationDidBecomeActive(application)
      deliverSharedFiles()
  }

  private func consumeSharedFiles() -> [[String: String]] {
      guard let container = FileManager.default.containerURL(
          forSecurityApplicationGroupIdentifier: sharedAppGroup
      ) else { return [] }

      let queueURL = container.appendingPathComponent(sharedQueueFile)
      guard let data = try? Data(contentsOf: queueURL),
            let files = try? JSONSerialization.jsonObject(with: data) as? [[String: String]]
      else { return [] }

      try? FileManager.default.removeItem(at: queueURL)
      return files
  }

  @discardableResult
  private func persistSharedFiles(_ newFiles: [[String: String]]) -> Bool {
      guard !newFiles.isEmpty,
            let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: sharedAppGroup
            )
      else { return false }

      let queueURL = container.appendingPathComponent(sharedQueueFile)
      var files: [[String: String]] = []
      if let data = try? Data(contentsOf: queueURL),
         let queuedFiles = try? JSONSerialization.jsonObject(with: data)
            as? [[String: String]] {
          files = queuedFiles
      }
      // A newly opened document takes priority over a pending photo.
      files.insert(contentsOf: newFiles, at: 0)

      guard let data = try? JSONSerialization.data(withJSONObject: files)
      else { return false }

      do {
          try data.write(to: queueURL, options: .atomic)
          return true
      } catch {
          return false
      }
  }

  override func application(
      _ application: UIApplication,
      continue userActivity: NSUserActivity,
      restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
      // Explicitly claim Universal Links for our domain to prevent Safari fallback
      if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
         let url = userActivity.webpageURL,
         let host = url.host,
         host.contains("animalrecord.app") {
          _ = super.application(application, continue: userActivity, restorationHandler: restorationHandler)
          return true
      }
      return super.application(application, continue: userActivity, restorationHandler: restorationHandler)
  }
}

/// Presents local download alerts and forwards existing push callbacks.
private final class DownloadNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
  private static let identifierPrefix = "animalrecord.download."
  private weak var previousDelegate: UNUserNotificationCenterDelegate?
  var onOpenFile: ((String) -> Void)?

  func install() {
    let center = UNUserNotificationCenter.current()
    if center.delegate !== self {
      previousDelegate = center.delegate
      center.delegate = self
    }
  }

  func show(title: String, fileName: String, previewName: String?) {
    let center = UNUserNotificationCenter.current()
    center.getNotificationSettings { settings in
      guard settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional else { return }

      let content = UNMutableNotificationContent()
      content.title = title
      content.body = fileName
      if let previewName { content.userInfo = ["previewName": previewName] }
      let request = UNNotificationRequest(
        identifier: Self.identifierPrefix + UUID().uuidString,
        content: content,
        trigger: nil
      )
      center.add(request, withCompletionHandler: nil)
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if notification.request.identifier.hasPrefix(Self.identifierPrefix) {
      if #available(iOS 14.0, *) {
        completionHandler([.banner, .list])
      } else {
        completionHandler([.alert])
      }
      return
    }

    if previousDelegate?.userNotificationCenter?(
      center, willPresent: notification, withCompletionHandler: completionHandler
    ) == nil {
      completionHandler([])
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.notification.request.identifier.hasPrefix(Self.identifierPrefix) {
      if let fileName = response.notification.request.content.userInfo["previewName"] as? String {
        DispatchQueue.main.async { [weak self] in self?.onOpenFile?(fileName) }
      }
      completionHandler()
      return
    }

    if previousDelegate?.userNotificationCenter?(
      center, didReceive: response, withCompletionHandler: completionHandler
    ) == nil {
      completionHandler()
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    openSettingsFor notification: UNNotification?
  ) {
    previousDelegate?.userNotificationCenter?(center, openSettingsFor: notification)
  }
}

private final class DownloadPreviewController: QLPreviewController, QLPreviewControllerDataSource {
  private let file: URL

  init(file: URL) {
    self.file = file
    super.init(nibName: nil, bundle: nil)
    dataSource = self
  }

  required init?(coder: NSCoder) { return nil }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
    file as NSURL
  }
}
