import Foundation
import SwiftUI
import Translation
import UIKit

private struct OrvexTranslationPrepareHostView: View {
  let configuration: TranslationSession.Configuration
  let onComplete: (Error?) -> Void

  @State private var handled = false

  var body: some View {
    Color.clear
      .frame(width: 1, height: 1)
      .allowsHitTesting(false)
      .translationTask(configuration) { session in
        guard !handled else { return }
        handled = true
        do {
          try await session.prepareTranslation()
          await MainActor.run {
            onComplete(nil)
          }
        } catch {
          await MainActor.run {
            onComplete(error)
          }
        }
      }
  }
}

@objcMembers
public final class OrvexAITranslator: NSObject {
  public static let shared = OrvexAITranslator()

  private override init() {
    super.init()
  }

  public static func normalizeLanguageIdentifier(_ detected: String?) -> String {
    let raw = (detected ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if raw.isEmpty || raw == "auto" { return "ja" }
    if raw.hasPrefix("ja") || raw == "jpn" { return "ja" }
    if raw.hasPrefix("en") || raw == "eng" { return "en" }
    if raw.hasPrefix("zh") || raw == "zho" || raw == "cmn" || raw == "yue" { return "zh-Hans" }
    if raw.hasPrefix("ko") || raw == "kor" { return "ko" }
    return raw
  }

  public func translateSegments(
    _ segments: [OrvexAISubtitleSegment],
    sourceLanguage: String?,
    isCancelled: @escaping () -> Bool,
    progress: @escaping (Double) -> Void
  ) -> Result<[OrvexAISubtitleSegment], Error> {
    let normalizedSource = Self.normalizeLanguageIdentifier(sourceLanguage)
    if normalizedSource.hasPrefix("zh") {
      for seg in segments {
        seg.translatedText = seg.text
      }
      progress(1.0)
      return .success(segments)
    }

    let sourceLang = Locale.Language(identifier: normalizedSource)
    let targetLang = Locale.Language(identifier: "zh-Hans")

    let sem = DispatchSemaphore(value: 0)
    var finalResult: Result<[OrvexAISubtitleSegment], Error> = .failure(
      NSError(domain: "OrvexAITranslator", code: 1, userInfo: [NSLocalizedDescriptionKey: "离线翻译未完成"])
    )

    Task.detached(priority: .userInitiated) {
      defer { sem.signal() }
      do {
        let availability = LanguageAvailability()
        var status = await availability.status(from: sourceLang, to: targetLang)
        if status == .unsupported {
          finalResult = .failure(NSError(
            domain: "OrvexAITranslator",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "当前系统暂不支持 \(normalizedSource) → 简体中文 离线翻译"]
          ))
          return
        }

        if status == .supported {
          try await self.promptLanguagePackDownload(source: sourceLang, target: targetLang)
          status = await availability.status(from: sourceLang, to: targetLang)
          if status != .installed {
            finalResult = .failure(NSError(
              domain: "OrvexAITranslator",
              code: 3,
              userInfo: [NSLocalizedDescriptionKey: "离线翻译语言包未下载"]
            ))
            return
          }
        }

        if isCancelled() {
          finalResult = .failure(NSError(
            domain: NSCocoaErrorDomain,
            code: NSUserCancelledError,
            userInfo: [NSLocalizedDescriptionKey: "已取消生成"]
          ))
          return
        }

        let session = TranslationSession(installedSource: sourceLang, target: targetLang)
        let chunkSize = 40
        let total = max(1, segments.count)
        var offset = 0

        while offset < segments.count {
          if isCancelled() {
            session.cancel()
            finalResult = .failure(NSError(
              domain: NSCocoaErrorDomain,
              code: NSUserCancelledError,
              userInfo: [NSLocalizedDescriptionKey: "已取消生成"]
            ))
            return
          }

          let end = min(segments.count, offset + chunkSize)
          var requests: [TranslationSession.Request] = []
          requests.reserveCapacity(end - offset)
          for idx in offset..<end {
            requests.append(TranslationSession.Request(
              sourceText: segments[idx].text,
              clientIdentifier: String(idx)
            ))
          }

          let responses = try await session.translations(from: requests)
          for response in responses {
            if let idStr = response.clientIdentifier,
               let idx = Int(idStr),
               idx >= 0,
               idx < segments.count {
              segments[idx].translatedText = response.targetText
            }
          }

          offset = end
          progress(min(1.0, Double(offset) / Double(total)))
        }

        finalResult = .success(segments)
      } catch {
        finalResult = .failure(error)
      }
    }

    sem.wait()
    return finalResult
  }

  @MainActor
  private func topPresentingViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
    let window = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow }) ?? scenes.flatMap { $0.windows }.first
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func promptLanguagePackDownload(source: Locale.Language, target: Locale.Language) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      DispatchQueue.main.async {
        guard let hostVC = self.topPresentingViewController() else {
          continuation.resume(throwing: NSError(
            domain: "OrvexAITranslator",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: "需要回到前台以确认下载离线翻译语言包"]
          ))
          return
        }

        var controller: UIHostingController<OrvexTranslationPrepareHostView>?
        var completed = false
        let config = TranslationSession.Configuration(source: source, target: target)
        let view = OrvexTranslationPrepareHostView(configuration: config) { error in
          guard !completed else { return }
          completed = true
          controller?.view.removeFromSuperview()
          controller?.removeFromParent()
          controller = nil
          if let error {
            continuation.resume(throwing: error)
          } else {
            continuation.resume(returning: ())
          }
        }
        let hosting = UIHostingController(rootView: view)
        hosting.view.backgroundColor = .clear
        hosting.view.isUserInteractionEnabled = false
        hosting.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        hostVC.addChild(hosting)
        hostVC.view.addSubview(hosting.view)
        hosting.didMove(toParent: hostVC)
        controller = hosting
      }
    }
  }
}
