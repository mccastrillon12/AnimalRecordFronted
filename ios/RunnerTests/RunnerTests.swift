import Flutter
import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {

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
