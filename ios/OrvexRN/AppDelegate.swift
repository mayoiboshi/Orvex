import UIKit
internal import Expo
import React
import React_RCTAppDelegate
import ReactAppDependencyProvider

@main
class AppDelegate: ExpoAppDelegate, ExpoReactNativeFactoryProvider {
  var window: UIWindow?
  var reactNativeDelegate: OrvexReactNativeDelegate?
  var reactNativeFactory: RCTReactNativeFactory?
  var reactNativeFactoryModuleName: String {
    #if targetEnvironment(simulator)
    if ProcessInfo.processInfo.arguments.contains("--home-p3-scroll") { return "OrvexHomeP3Visibility" }
    if ProcessInfo.processInfo.arguments.contains("--home-p2") { return "OrvexHomeP2" }
    if ProcessInfo.processInfo.arguments.contains("--expo-ui-p0") { return "OrvexExpoP0" }
    #endif
    return "OrvexRN"
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    let delegate = OrvexReactNativeDelegate()
    delegate.dependencyProvider = OrvexRNDependencyProvider()
    let factory = ExpoReactNativeFactory(delegate: delegate)
    #if DEBUG
    factory.devMenuConfiguration = RCTDevMenuConfiguration(
      devMenuEnabled: true, shakeGestureEnabled: true, keyboardShortcutsEnabled: true
    )
    #endif
    reactNativeDelegate = delegate
    reactNativeFactory = factory
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

class OrvexReactNativeDelegate: ExpoReactNativeFactoryDelegate {
  override func bundleURL() -> URL? {
    #if DEBUG
    RCTBundleURLProvider.sharedSettings().jsBundleURL(forBundleRoot: "index")
    #else
    Bundle.main.url(forResource: "main", withExtension: "jsbundle")
    #endif
  }
}
