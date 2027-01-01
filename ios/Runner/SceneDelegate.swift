import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private static let privacyOverlayTag = 987654
  private var screenCaptureObserver: NSObjectProtocol?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    screenCaptureObserver = NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self, weak scene] _ in
      guard let self = self, let scene = scene else { return }
      if UIScreen.main.isCaptured {
        self.showPrivacyOverlay(for: scene)
      } else if scene.activationState == .foregroundActive {
        self.hidePrivacyOverlay(for: scene)
      }
    }
    if UIScreen.main.isCaptured {
      showPrivacyOverlay(for: scene)
    }
  }

  deinit {
    if let observer = screenCaptureObserver {
      NotificationCenter.default.removeObserver(observer)
      screenCaptureObserver = nil
    }
  }

  override func sceneDidDisconnect(_ scene: UIScene) {
    if let observer = screenCaptureObserver {
      NotificationCenter.default.removeObserver(observer)
      screenCaptureObserver = nil
    }
    super.sceneDidDisconnect(scene)
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    showPrivacyOverlay(for: scene)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    if !UIScreen.main.isCaptured {
      hidePrivacyOverlay(for: scene)
    }
  }

  private func showPrivacyOverlay(for scene: UIScene) {
    guard let windowScene = scene as? UIWindowScene,
          let targetWindow = self.window ?? windowScene.windows.first
    else { return }

    if targetWindow.viewWithTag(Self.privacyOverlayTag) != nil {
      return
    }

    // Opaque calming brand-colored curtain so zero PHI leaks through translucent blur.
    let curtainView = UIView(frame: targetWindow.bounds)
    curtainView.backgroundColor = UIColor(red: 0.949, green: 0.980, blue: 0.961, alpha: 1.0) // #F2FAF5
    curtainView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    curtainView.tag = Self.privacyOverlayTag

    let titleLabel = UILabel()
    titleLabel.text = "Kubo Care"
    titleLabel.font = UIFont.systemFont(ofSize: 26, weight: .bold)
    titleLabel.textColor = UIColor(red: 0.12, green: 0.35, blue: 0.28, alpha: 1.0)
    titleLabel.translatesAutoresizingMaskIntoConstraints = false
    curtainView.addSubview(titleLabel)

    NSLayoutConstraint.activate([
      titleLabel.centerXAnchor.constraint(equalTo: curtainView.centerXAnchor),
      titleLabel.centerYAnchor.constraint(equalTo: curtainView.centerYAnchor),
    ])

    targetWindow.addSubview(curtainView)
  }

  private func hidePrivacyOverlay(for scene: UIScene) {
    guard let windowScene = scene as? UIWindowScene else { return }
    for win in windowScene.windows {
      win.viewWithTag(Self.privacyOverlayTag)?.removeFromSuperview()
    }
  }
}
