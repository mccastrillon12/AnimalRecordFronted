import Flutter
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {

  func testRunnerHandlesImagesAndPDFsDirectly() throws {
    let urlTypes = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleURLTypes"] as? [[String: Any]])
    let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    XCTAssertTrue(schemes.contains("animalrecord-share"))
    let documents = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleDocumentTypes"] as? [[String: Any]])
    let types = documents.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
    XCTAssertTrue(types.contains(UTType.image.identifier))
    XCTAssertTrue(types.contains(UTType.pdf.identifier))

    let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
    let bundle = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("ShareExtension.appex")))
    let info = try XCTUnwrap(bundle.infoDictionary?["NSExtension"] as? [String: Any])
    let attributes = try XCTUnwrap(info["NSExtensionAttributes"] as? [String: Any])
    let rule = try XCTUnwrap(attributes["NSExtensionActivationRule"] as? String)
    let predicate = NSPredicate(format: rule)
    func accepts(_ types: [[String]]) -> Bool {
      let attachments = types.map { ["registeredTypeIdentifiers": $0] }
      return predicate.evaluate(with: ["extensionItems": [["attachments": attachments]]])
    }
    XCTAssertTrue(accepts([["public.jpeg"], ["public.plain-text"]]))
    XCTAssertTrue(accepts([["public.heic", "public.image"]]))
    XCTAssertTrue(accepts([["public.jpeg", "public.file-url"]]))
    XCTAssertFalse(accepts([["public.file-url"]]))
    XCTAssertFalse(accepts([["com.adobe.pdf"]]))
    XCTAssertFalse(accepts([["com.adobe.pdf", "public.image"]]))
    XCTAssertFalse(accepts([["public.jpeg"], ["public.png"]]))
  }

  func testDirectImportPreservesPDFAndRecognizesExtensionlessImage() throws {
    let directory = FileManager.default.temporaryDirectory
    let pdf = try XCTUnwrap(AppDelegate.sharedDocumentMetadata(at: directory.appendingPathComponent("report.pdf")))
    XCTAssertEqual(pdf.name, "report.pdf")
    XCTAssertEqual(pdf.type, .pdf)

    let url = directory.appendingPathComponent(UUID().uuidString)
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2))
    try renderer.pngData { _ in }.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let image = try XCTUnwrap(AppDelegate.sharedDocumentMetadata(at: url))
    XCTAssertEqual(image.type, .png)
    XCTAssertEqual(image.name, url.lastPathComponent + ".png")
  }

  func testHostLaunchesWithFlutterScene() {
    // This hosted test also requires iOS to launch Runner successfully.
    let connected = expectation(description: "Flutter scene connected")
    DispatchQueue.main.async {
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      XCTAssertTrue(scenes.contains { $0.delegate is SceneDelegate })
      XCTAssertTrue(scenes.flatMap { $0.windows }.contains {
        $0.rootViewController is FlutterViewController
      })
      XCTAssertTrue(UIApplication.shared.delegate is AppDelegate)
      connected.fulfill()
    }
    wait(for: [connected], timeout: 10)
  }

}
