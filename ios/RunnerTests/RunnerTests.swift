import Flutter
import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {

  func testShareExtensionAcceptsImageOrPDF() throws {
    let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
    let bundle = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("ShareExtension.appex")))
    let info = try XCTUnwrap(bundle.infoDictionary?["NSExtension"] as? [String: Any])
    let attributes = try XCTUnwrap(info["NSExtensionAttributes"] as? [String: Any])
    let rule = try XCTUnwrap(attributes["NSExtensionActivationRule"] as? String)
    let predicate = NSPredicate(format: rule)

    func accepts(_ types: [String]) -> Bool {
      let attachments = types.map { ["registeredTypeIdentifiers": [$0]] }
      return predicate.evaluate(with: ["extensionItems": [["attachments": attachments]]])
    }

    XCTAssertTrue(accepts(["public.jpeg", "public.plain-text"]))
    XCTAssertTrue(accepts(["public.heic"]))
    XCTAssertTrue(accepts(["com.adobe.pdf"]))
    XCTAssertFalse(accepts(["public.plain-text"]))
    XCTAssertFalse(accepts(["public.jpeg", "public.png"]))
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
