import Foundation
import CryptoKit

@objcMembers
public final class OrvexAISubtitleService: NSObject {
  public static let shared = OrvexAISubtitleService()
  public static let jobStateChangedNotification = Notification.Name("OrvexAISubtitleJobStateChanged")

  private let queue: OperationQueue = {
    let q = OperationQueue()
    q.maxConcurrentOperationCount = 1
    q.qualityOfService = .userInitiated
    q.name = "dev.orvex.aiSubtitles"
    return q
  }()

  private let lock = NSLock()
  private let statsQueue = DispatchQueue(label: "dev.orvex.aiSubtitles.stats", qos: .utility)
  private var activeJobId: String?
  private var cancelledJobIds: Set<String> = []
  private var stage: String = "idle"
  private var stageProgress: Double = 0
  private var statusMessage: String = ""
  private var lastError: String = ""
  private var lastProgressNotifyAt: CFTimeInterval = 0
  private var cachedStatsCount: Int = 0
  private var cachedStatsBytes: Int64 = 0
  private var fingerprintCache: [String: (size: Int64, mtime: TimeInterval, fp: String)] = [:]

  private override init() {
    super.init()
    sweepOrphanedAudioFilesAsync()
    refreshCachedStatsAsync()
  }

  private func sweepOrphanedAudioFilesAsync() {
    statsQueue.async {
      let fm = FileManager.default
      let audioDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        .appendingPathComponent("OrvexAIAudio", isDirectory: true)
      if let entries = try? fm.contentsOfDirectory(at: audioDir, includingPropertiesForKeys: nil, options: []) {
        for entry in entries {
          try? fm.removeItem(at: entry)
        }
      }
      if let rootEntries = try? fm.contentsOfDirectory(
        at: URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true),
        includingPropertiesForKeys: nil,
        options: []
      ) {
        for entry in rootEntries {
          let name = entry.lastPathComponent
          if name.hasPrefix("orvex-ai-audio-") && name.hasSuffix(".wav") {
            try? fm.removeItem(at: entry)
          }
        }
      }
    }
  }

  public func isGenerating() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    return activeJobId != nil
  }

  @objc(jobStateDictionary)
  public func jobStateDictionary() -> [String: Any] {
    lock.lock()
    defer { lock.unlock() }
    return [
      "isGenerating": activeJobId != nil,
      "activeJobId": activeJobId ?? "",
      "stage": stage,
      "progress": stageProgress,
      "statusMessage": statusMessage,
      "lastError": lastError,
    ]
  }

  @objc(cancelCurrentGeneration)
  public func cancelCurrentGeneration() {
    lock.lock()
    if let jobId = activeJobId {
      cancelledJobIds.insert(jobId)
      statusMessage = "正在取消…"
    }
    lock.unlock()
    notifyJobStateChanged(force: true)
  }

  private func isJobCancelled(_ jobId: String) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    return cancelledJobIds.contains(jobId) || activeJobId != jobId
  }

  private func updateJobState(
    jobId: String,
    stage: String,
    progress: Double,
    message: String,
    forceNotify: Bool = false
  ) {
    lock.lock()
    guard activeJobId == jobId else {
      lock.unlock()
      return
    }
    self.stage = stage
    self.stageProgress = min(1.0, max(0.0, progress))
    self.statusMessage = message
    let now = CACurrentMediaTime()
    let shouldNotify = forceNotify || (now - lastProgressNotifyAt >= 0.2)
    if shouldNotify {
      lastProgressNotifyAt = now
    }
    lock.unlock()
    if shouldNotify {
      notifyJobStateChanged(force: true)
    }
  }

  private func finishJob(jobId: String, errorMessage: String?) {
    lock.lock()
    if activeJobId == jobId {
      activeJobId = nil
      stage = "idle"
      stageProgress = 0
      statusMessage = ""
      lastError = errorMessage ?? ""
      cancelledJobIds.remove(jobId)
    }
    lock.unlock()
    notifyJobStateChanged(force: true)
  }

  private func notifyJobStateChanged(force: Bool = false) {
    _ = force
    DispatchQueue.main.async {
      NotificationCenter.default.post(name: Self.jobStateChangedNotification, object: self)
    }
  }

  private func outputSubtitleDirectoryURL() -> URL? {
    guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    let dir = support.appendingPathComponent("Orvex/AISubtitles", isDirectory: true)
    if !FileManager.default.fileExists(atPath: dir.path) {
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    var resourceDir = dir
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? resourceDir.setResourceValues(values)
    return dir
  }

  private func displayLabel(for outputMode: String) -> String {
    switch outputMode {
    case "chinese":
      return "AI 字幕 · 中文"
    case "original":
      return "AI 字幕 · 原文"
    default:
      return "AI 字幕 · 双语"
    }
  }

  private func mediaFingerprint(for mediaURL: URL) -> String? {
    guard mediaURL.isFileURL else { return nil }
    let scoped = mediaURL.startAccessingSecurityScopedResource()
    defer {
      if scoped {
        mediaURL.stopAccessingSecurityScopedResource()
      }
    }
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: mediaURL.path),
          let sizeNum = attrs[.size] as? NSNumber,
          sizeNum.int64Value > 0 else {
      return nil
    }
    let fileSize = sizeNum.int64Value
    let modEpoch = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    let cacheKey = mediaURL.standardizedFileURL.path
    lock.lock()
    if let cached = fingerprintCache[cacheKey],
       cached.size == fileSize && abs(cached.mtime - modEpoch) < 0.001 {
      lock.unlock()
      return cached.fp
    }
    lock.unlock()

    var hasher = SHA256()
    var leSize = fileSize.littleEndian
    withUnsafeBytes(of: &leSize) { hasher.update(bufferPointer: $0) }
    if let handle = try? FileHandle(forReadingFrom: mediaURL) {
      defer { try? handle.close() }
      let chunkSize = 64 * 1024
      let headData = (try? handle.read(upToCount: chunkSize)) ?? Data()
      if !headData.isEmpty {
        hasher.update(data: headData)
      }
      if fileSize > Int64(chunkSize) {
        let tailOffset = UInt64(max(Int64(0), fileSize - Int64(chunkSize)))
        if (try? handle.seek(toOffset: tailOffset)) != nil,
           let tailData = try? handle.read(upToCount: chunkSize),
           !tailData.isEmpty {
          hasher.update(data: tailData)
        }
      }
    } else if let nameData = mediaURL.lastPathComponent.data(using: .utf8) {
      hasher.update(data: nameData)
    }
    let fp = hasher.finalize().map { String(format: "%02x", $0) }.joined()
    lock.lock()
    if fingerprintCache.count >= 128 {
      fingerprintCache.removeAll(keepingCapacity: true)
    }
    fingerprintCache[cacheKey] = (size: fileSize, mtime: modEpoch, fp: fp)
    lock.unlock()
    return fp
  }

  @objc(cachedSubtitleForMediaURL:)
  public func cachedSubtitle(forMediaURL mediaURL: URL) -> NSDictionary? {
    guard let fp = mediaFingerprint(for: mediaURL),
          let dir = outputSubtitleDirectoryURL() else {
      return nil
    }
    let metaURL = dir.appendingPathComponent("\(fp).json", isDirectory: false)
    guard let data = try? Data(contentsOf: metaURL),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let fileName = obj["fileName"] as? String else {
      return nil
    }
    guard !fileName.isEmpty,
          fileName == (fileName as NSString).lastPathComponent,
          !fileName.contains("/"),
          !fileName.contains("\\"),
          fileName.lowercased().hasSuffix(".srt") else {
      return nil
    }
    let fileURL = dir.appendingPathComponent(fileName, isDirectory: false)
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
          (attrs[.type] as? FileAttributeType) == .typeRegular,
          let size = (attrs[.size] as? NSNumber)?.int64Value,
          size > 0 else {
      return nil
    }
    let outputMode = (obj["outputMode"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "bilingual"
    let displayName = (obj["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? displayLabel(for: outputMode)
    let modelId = (obj["modelId"] as? String) ?? ""
    let translationModelId = (obj["translationModelId"] as? String) ?? ""
    let sourceLang = (obj["sourceLanguage"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "auto"
    return [
      "url": fileURL,
      "displayName": displayName,
      "outputMode": outputMode,
      "modelId": modelId,
      "translationModelId": translationModelId,
      "sourceLanguage": sourceLang,
      "fingerprint": fp,
    ]
  }

  @objc(deleteCachedSubtitleForMediaURL:)
  public func deleteCachedSubtitle(forMediaURL mediaURL: URL) -> Bool {
    guard let fp = mediaFingerprint(for: mediaURL),
          let dir = outputSubtitleDirectoryURL() else {
      return false
    }
    let fm = FileManager.default
    var removed = false
    let metaURL = dir.appendingPathComponent("\(fp).json", isDirectory: false)
    if let data = try? Data(contentsOf: metaURL),
       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       let fileName = obj["fileName"] as? String,
       !fileName.isEmpty,
       fileName == (fileName as NSString).lastPathComponent,
       !fileName.contains("/"),
       !fileName.contains("\\"),
       fileName.lowercased().hasSuffix(".srt") {
      let srtURL = dir.appendingPathComponent(fileName, isDirectory: false)
      if fm.fileExists(atPath: srtURL.path), (try? fm.removeItem(at: srtURL)) != nil {
        removed = true
      }
    }
    if fm.fileExists(atPath: metaURL.path), (try? fm.removeItem(at: metaURL)) != nil {
      removed = true
    }
    let prefix = "\(fp)-"
    if let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
      for entry in entries {
        let name = entry.lastPathComponent
        if name.hasPrefix(prefix) && name.lowercased().hasSuffix(".srt") {
          if (try? fm.removeItem(at: entry)) != nil {
            removed = true
          }
        }
      }
    }
    if removed {
      refreshCachedStatsAsync(notify: true)
    }
    return removed
  }

  private func computeCachedSubtitleStats() -> (count: Int, bytes: Int64) {
    var count = 0
    var totalBytes: Int64 = 0
    if let dir = outputSubtitleDirectoryURL() {
      let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
      if let entries = try? FileManager.default.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: Array(keys),
        options: [.skipsHiddenFiles]
      ) {
        for entry in entries {
          let ext = entry.pathExtension.lowercased()
          guard ext == "srt" || ext == "json" else { continue }
          guard let vals = try? entry.resourceValues(forKeys: keys),
                vals.isRegularFile == true else { continue }
          if ext == "srt" {
            count += 1
          }
          if let fileSize = vals.fileSize {
            totalBytes += Int64(fileSize)
          }
        }
      }
    }
    let memStats = OrvexAISubtitleMemoryBridge.aiSubtitleMemoryStats()
    let memCount = memStats["count"]?.intValue ?? 0
    let memBytes = memStats["bytes"]?.int64Value ?? 0
    if count == 0 && memCount > 0 {
      count = memCount
    }
    totalBytes += memBytes
    return (count: count, bytes: totalBytes)
  }

  private func refreshCachedStatsAsync(notify: Bool = false) {
    statsQueue.async { [weak self] in
      guard let self else { return }
      let stats = self.computeCachedSubtitleStats()
      self.lock.lock()
      self.cachedStatsCount = stats.count
      self.cachedStatsBytes = stats.bytes
      self.lock.unlock()
      if notify {
        self.notifyJobStateChanged(force: true)
      }
    }
  }

  @objc(cachedSubtitleStatsDictionary)
  public func cachedSubtitleStatsDictionary() -> [String: Any] {
    lock.lock()
    let count = cachedStatsCount
    let totalBytes = cachedStatsBytes
    lock.unlock()
    return ["count": count, "bytes": totalBytes]
  }

  @objc(clearAllCachedSubtitles)
  public func clearAllCachedSubtitles() {
    if let dir = outputSubtitleDirectoryURL(),
       let entries = try? FileManager.default.contentsOfDirectory(
         at: dir,
         includingPropertiesForKeys: nil,
         options: [.skipsHiddenFiles]
       ) {
      for entry in entries {
        let ext = entry.pathExtension.lowercased()
        if ext == "srt" || ext == "json" {
          try? FileManager.default.removeItem(at: entry)
        }
      }
    }
    _ = OrvexAISubtitleMemoryBridge.clearAISubtitleMemoryRecords()
    let stats = computeCachedSubtitleStats()
    lock.lock()
    cachedStatsCount = stats.count
    cachedStatsBytes = stats.bytes
    lock.unlock()
    notifyJobStateChanged(force: true)
  }

  @objc(startGenerationForMediaURL:audioTrackId:sourceLanguage:outputMode:completion:)
  public func startGeneration(
    forMediaURL mediaURL: URL,
    audioTrackId: String?,
    sourceLanguage: String?,
    outputMode: String?,
    completion: @escaping (_ srtURL: URL?, _ displayName: String?, _ warning: String?, _ errorMessage: String?) -> Void
  ) -> String? {
    let modelManager = OrvexAIModelManager.shared
    let chosenModelId = modelManager.selectedModelId
    let chosenTranslationModelId = modelManager.selectedTranslationModelId
    let chosenLanguage = (sourceLanguage?.isEmpty == false ? sourceLanguage! : modelManager.sourceLanguage)
    let chosenOutputMode = (outputMode?.isEmpty == false ? outputMode! : modelManager.outputMode)

    let jobId = UUID().uuidString.lowercased()
    lock.lock()
    if activeJobId != nil {
      lock.unlock()
      DispatchQueue.main.async {
        completion(nil, nil, nil, "已有 AI 字幕生成任务正在运行")
      }
      return nil
    }
    activeJobId = jobId
    stage = "preparing"
    stageProgress = 0
    statusMessage = "正在准备离线模型…"
    lastError = ""
    lock.unlock()
    notifyJobStateChanged(force: true)

    queue.addOperation { [weak self] in
      guard let self else { return }
      var wavURL: URL?
      defer {
        if let wavURL {
          try? FileManager.default.removeItem(at: wavURL)
        }
      }

      let checkCancelled: () -> Bool = { [weak self] in
        return self?.isJobCancelled(jobId) ?? true
      }

      let finishOnMain: (URL?, String?, String?, String?) -> Void = { url, name, warn, err in
        self.finishJob(jobId: jobId, errorMessage: err)
        DispatchQueue.main.async {
          completion(url, name, warn, err)
        }
      }

      let cachedFingerprint = self.mediaFingerprint(for: mediaURL)

      // 1. Prepare selected model & Silero VAD.
      let modelResult = modelManager.ensureModelAndVAD(chosenModelId, isCancelled: checkCancelled) { frac, msg in
        self.updateJobState(jobId: jobId, stage: "preparing", progress: frac, message: msg)
      }
      guard case let .success((modelURL, vadURL)) = modelResult else {
        let errMsg = (try? modelResult.get()) == nil ? self.extractError(from: modelResult) : "模型准备失败"
        finishOnMain(nil, nil, nil, errMsg)
        return
      }

      if checkCancelled() {
        finishOnMain(nil, nil, nil, "已取消生成")
        return
      }

      // 2. Extract 16kHz mono WAV.
      self.updateJobState(jobId: jobId, stage: "extracting", progress: 0.0, message: "正在提取音频轨…", forceNotify: true)
      do {
        wavURL = try OrvexAudioExtractor.extract16kMonoWAV(
          fromVideoURL: mediaURL,
          audioTrackId: audioTrackId,
          isCancelled: checkCancelled,
          progress: { frac in
            let pct = Int((frac * 100.0).rounded())
            self.updateJobState(jobId: jobId, stage: "extracting", progress: frac, message: "正在提取音频 (\(pct)%)…")
          }
        )
      } catch {
        finishOnMain(nil, nil, nil, error.localizedDescription)
        return
      }
      guard let validWavURL = wavURL else {
        finishOnMain(nil, nil, nil, "音频提取失败")
        return
      }

      if checkCancelled() {
        finishOnMain(nil, nil, nil, "已取消生成")
        return
      }

      // 3. Transcribe using whisper.cpp Metal + Silero VAD.
      self.updateJobState(jobId: jobId, stage: "transcribing", progress: 0.0, message: "正在离线语音识别…", forceNotify: true)
      var detectedLang: NSString?
      let segments: [OrvexAISubtitleSegment]
      do {
        segments = try OrvexWhisperEngine.transcribeWAV(
          at: validWavURL,
          modelPath: modelURL.path,
          vadModelPath: vadURL?.path,
          language: chosenLanguage,
          detectedLanguage: &detectedLang,
          isCancelled: checkCancelled,
          progress: { frac in
            let pct = Int((frac * 100.0).rounded())
            self.updateJobState(jobId: jobId, stage: "transcribing", progress: frac, message: "正在离线识别 (\(pct)%)…")
          }
        )
      } catch {
        finishOnMain(nil, nil, nil, error.localizedDescription)
        return
      }

      // Reclaim extracted WAV immediately once transcription completes.
      try? FileManager.default.removeItem(at: validWavURL)
      wavURL = nil

      if segments.isEmpty {
        finishOnMain(nil, nil, nil, "未检测到可识别的对话语音")
        return
      }

      if checkCancelled() {
        finishOnMain(nil, nil, nil, "已取消生成")
        return
      }

      // 4. Prepare offline translation model only if non-Chinese translation is actually needed.
      var effectiveOutputMode = chosenOutputMode
      var warningMessage: String?
      let effectiveSourceLang = chosenLanguage == "auto" ? (detectedLang as String?) : chosenLanguage
      let normalizedSource = OrvexAITranslator.normalizeLanguageIdentifier(effectiveSourceLang)

      var localTranslationModelURL: URL?
      if effectiveOutputMode != "original" && !normalizedSource.hasPrefix("zh") &&
         chosenTranslationModelId != OrvexAIModelManager.appleTranslationModelId {
        let transModelResult = modelManager.ensureTranslationModel(chosenTranslationModelId, isCancelled: checkCancelled) { frac, msg in
          self.updateJobState(jobId: jobId, stage: "preparing", progress: frac, message: msg)
        }
        switch transModelResult {
        case .success(let url):
          localTranslationModelURL = url
        case .failure(let err):
          if checkCancelled() {
            finishOnMain(nil, nil, nil, "已取消生成")
            return
          }
          warningMessage = "离线翻译模型准备未完成（\(err.localizedDescription)），已回退系统翻译"
        }
      }

      if checkCancelled() {
        finishOnMain(nil, nil, nil, "已取消生成")
        return
      }

      if effectiveOutputMode != "original" && !normalizedSource.hasPrefix("zh") {
        var llmTranslated = false
        if let localLLMURL = localTranslationModelURL {
          self.updateJobState(jobId: jobId, stage: "translating", progress: 0.0, message: "正在本地 AI 上下文翻译…", forceNotify: true)
          do {
            try OrvexLocalLLMTranslator.translate(
              segments,
              modelPath: localLLMURL.path,
              modelId: chosenTranslationModelId,
              sourceLanguage: normalizedSource,
              isCancelled: checkCancelled,
              progress: { frac in
                let pct = Int((frac * 100.0).rounded())
                self.updateJobState(jobId: jobId, stage: "translating", progress: frac, message: "正在本地 AI 翻译 (\(pct)%)…")
              }
            )
            llmTranslated = true
          } catch {
            if checkCancelled() {
              finishOnMain(nil, nil, nil, "已取消生成")
              return
            }
            warningMessage = "本地 LLM 翻译异常（\(error.localizedDescription)），已回退系统翻译"
          }
        }

        if !llmTranslated {
          self.updateJobState(jobId: jobId, stage: "translating", progress: 0.0, message: "正在使用系统离线翻译…", forceNotify: true)
          let transResult = OrvexAITranslator.shared.translateSegments(
            segments,
            sourceLanguage: normalizedSource,
            isCancelled: checkCancelled,
            progress: { frac in
              let pct = Int((frac * 100.0).rounded())
              self.updateJobState(jobId: jobId, stage: "translating", progress: frac, message: "正在离线翻译 (\(pct)%)…")
            }
          )
          switch transResult {
          case .success:
            break
          case .failure(let err):
            if checkCancelled() {
              finishOnMain(nil, nil, nil, "已取消生成")
              return
            }
            effectiveOutputMode = "original"
            warningMessage = "离线翻译未完成（\(err.localizedDescription)），已先保留原文字幕"
          }
        }
      }

      // 5. Write SRT file for persistent AI cache + SubtitleMemory + VLC attachment.
      if checkCancelled() {
        finishOnMain(nil, nil, nil, "已取消生成")
        return
      }
      self.updateJobState(jobId: jobId, stage: "saving", progress: 1.0, message: "正在保存并挂载字幕…", forceNotify: true)
      let srtText = OrvexAISubtitleFormatting.formatSRT(from: segments, outputMode: effectiveOutputMode)
      guard !srtText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let dir = self.outputSubtitleDirectoryURL() else {
        finishOnMain(nil, nil, nil, "无法写入生成字幕文件")
        return
      }

      let label = self.displayLabel(for: effectiveOutputMode)
      let fileName = cachedFingerprint != nil
        ? "\(cachedFingerprint!)-\(UUID().uuidString.prefix(8).lowercased()).srt"
        : "\(UUID().uuidString.lowercased()).srt"
      let fileURL = dir.appendingPathComponent(fileName, isDirectory: false)
      do {
        if checkCancelled() {
          finishOnMain(nil, nil, nil, "已取消生成")
          return
        }
        try srtText.write(to: fileURL, atomically: true, encoding: .utf8)
        var resURL = fileURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? resURL.setResourceValues(values)

        if let fp = cachedFingerprint {
          let metaURL = dir.appendingPathComponent("\(fp).json", isDirectory: false)
          var priorFileName: String?
          if let existingData = try? Data(contentsOf: metaURL),
             let existingObj = try? JSONSerialization.jsonObject(with: existingData) as? [String: Any],
             let existingFile = existingObj["fileName"] as? String {
            priorFileName = existingFile
          }
          let metaPayload: [String: Any] = [
            "fingerprint": fp,
            "fileName": fileName,
            "displayName": label,
            "outputMode": effectiveOutputMode,
            "modelId": chosenModelId,
            "translationModelId": chosenTranslationModelId,
            "sourceLanguage": normalizedSource,
            "updatedAt": Date().timeIntervalSince1970,
          ]
          let metaData = try JSONSerialization.data(withJSONObject: metaPayload, options: [.sortedKeys])
          try metaData.write(to: metaURL, options: [.atomic])
          var metaResURL = metaURL
          try? metaResURL.setResourceValues(values)
          if let oldFile = priorFileName,
             !oldFile.isEmpty,
             oldFile != fileName,
             oldFile == (oldFile as NSString).lastPathComponent,
             !oldFile.contains("/"),
             !oldFile.contains("\\") {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(oldFile, isDirectory: false))
          }
        }
        self.refreshCachedStatsAsync(notify: false)
        finishOnMain(fileURL, label, warningMessage, nil)
      } catch {
        try? FileManager.default.removeItem(at: fileURL)
        finishOnMain(nil, nil, nil, "写入字幕失败：\(error.localizedDescription)")
      }
    }

    return jobId
  }

  private func extractError<T>(from result: Result<T, Error>) -> String {
    if case let .failure(err) = result {
      return err.localizedDescription
    }
    return "未知错误"
  }
}
