import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    showSplash()
  }

  /// Lays the animated koi pond over the window until Flutter's first frame.
  private func showSplash() {
    guard let window = window,
      let flutter = window.rootViewController as? FlutterViewController,
      !flutter.isDisplayingFlutterUI
    else { return }
    let splash = KoiSplashView(frame: window.bounds)
    splash.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    // Stay on top of the root view, which UIKit adds to the window later.
    splash.layer.zPosition = 1
    window.addSubview(splash)
    // Ours replaces Flutter's own copy of the launch storyboard.
    flutter.splashScreenView = nil
    flutter.setFlutterViewDidRenderCallback { [weak splash] in
      splash?.flutterReady()
    }
  }
}
