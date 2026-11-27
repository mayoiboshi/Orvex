internal import Expo
import UIKit

// Expo forwards scene lifecycle and linking events while retaining Orvex's factory provider.
@objc(SceneDelegate)
class SceneDelegate: ExpoAppSceneDelegate {
  private var launchSplashOverlay: OrvexLaunchSplashOverlay?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    let args = ProcessInfo.processInfo.arguments
    if args.contains("--home-p3-scroll") || args.contains("--home-p2") || args.contains("--expo-ui-p0") {
      return
    }
    guard let window else { return }
    let overlay = OrvexLaunchSplashOverlay(frame: window.bounds)
    overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(overlay)
    self.launchSplashOverlay = overlay
    overlay.start { [weak self] in
      self?.launchSplashOverlay = nil
    }
  }
}

private final class OrvexLaunchSplashOverlay: UIView, CAAnimationDelegate {
  private let markView = UIImageView()
  private var onFinish: (() -> Void)?
  private var didDismiss = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = UIColor(named: "LaunchBackground") ?? .systemBackground
    isUserInteractionEnabled = true
    accessibilityElementsHidden = true

    markView.image = UIImage(named: "LaunchMark")
    markView.contentMode = .scaleAspectFit
    markView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(markView)
    NSLayoutConstraint.activate([
      markView.centerXAnchor.constraint(equalTo: centerXAnchor),
      markView.centerYAnchor.constraint(equalTo: centerYAnchor),
      markView.widthAnchor.constraint(equalToConstant: 104),
      markView.heightAnchor.constraint(equalToConstant: 104),
    ])
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func start(completion: @escaping () -> Void) {
    self.onFinish = completion
    if UIAccessibility.isReduceMotionEnabled {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
        self?.dismiss()
      }
      return
    }

    let timing = CAMediaTimingFunction(controlPoints: 0.42, 0.0, 0.20, 1.0)
    let rotate = CABasicAnimation(keyPath: "transform.rotation.z")
    rotate.fromValue = 0.0
    rotate.toValue = Double.pi * 2.0
    rotate.duration = 0.78
    rotate.timingFunction = timing
    rotate.fillMode = .forwards
    rotate.isRemovedOnCompletion = true
    rotate.delegate = self

    let pulse = CAKeyframeAnimation(keyPath: "transform.scale")
    pulse.values = [1.0, 1.06, 1.0]
    pulse.keyTimes = [0.0, 0.48, 1.0]
    pulse.duration = 0.78
    pulse.timingFunction = timing
    pulse.isRemovedOnCompletion = true

    markView.layer.add(rotate, forKey: "orvexOrbitSpin")
    markView.layer.add(pulse, forKey: "orvexOrbitPulse")

    // Safety ceiling so the overlay never lingers if Core Animation is cancelled.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) { [weak self] in
      self?.dismiss()
    }
  }

  func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {
    dismiss()
  }

  private func dismiss() {
    guard !didDismiss else { return }
    didDismiss = true
    isUserInteractionEnabled = false
    UIView.animate(
      withDuration: 0.26,
      delay: 0,
      options: [.curveEaseOut, .beginFromCurrentState]
    ) {
      self.alpha = 0
      if !UIAccessibility.isReduceMotionEnabled {
        self.markView.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
      }
    } completion: { _ in
      self.removeFromSuperview()
      let callback = self.onFinish
      self.onFinish = nil
      callback?()
    }
  }
}
