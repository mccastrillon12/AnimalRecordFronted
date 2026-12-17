import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var appDelegate: AppDelegate? {
    UIApplication.shared.delegate as? AppDelegate
  }

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    // Connect the engine before processing cold-start URLs. app_links 6.4.1
    // only implements the legacy open/continue callbacks, not launch options.
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if !connectionOptions.urlContexts.isEmpty {
      self.scene(scene, openURLContexts: connectionOptions.urlContexts)
    }
    for activity in connectionOptions.userActivities {
      super.scene(scene, continue: activity)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    // Preserve the old AppDelegate's short-circuit behavior for custom URLs.
    let remaining = URLContexts.filter { context in
      appDelegate?.handleIncomingURL(
        context.url, sourceApplication: context.options.sourceApplication
      ) != true
    }
    if !remaining.isEmpty {
      super.scene(scene, openURLContexts: Set(remaining))
    }
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    appDelegate?.deliverSharedFiles()
  }
}
