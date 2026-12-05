import Foundation

@objc public enum OrvexAIModelStatus: Int {
  case notDownloaded = 0
  case downloading = 1
  case downloaded = 2
}

public struct OrvexAIModelDescriptor {
  public let id: String
  public let title: String
  public let detail: String
  public let fileName: String
  public let repoPath: String
  public let approxSizeBytes: Int64
  public let minValidBytes: Int64
  public let isInternalVAD: Bool
}

@objcMembers
public final class OrvexAIModelManager: NSObject, URLSessionDataDelegate {
  public static let shared = OrvexAIModelManager()
  public static let stateChangedNotification = Notification.Name("OrvexAIModelStateChanged")

  private static let modelIdKey = "orvex.aiSubtitles.selectedModelId"
  private static let translationModelIdKey = "orvex.aiSubtitles.selectedTranslationModelId"
  private static let outputModeKey = "orvex.aiSubtitles.outputMode"
  private static let sourceLanguageKey = "orvex.aiSubtitles.sourceLanguage"
  private static let mirrorSourceKey = "orvex.aiSubtitles.mirrorSource"

  public static let catalog: [OrvexAIModelDescriptor] = [
    OrvexAIModelDescriptor(
      id: "small-q5_1",
      title: "轻量多语（推荐）",
      detail: "约 190 MB · 日/英/中均衡 · 速度快",
      fileName: "ggml-small-q5_1.bin",
      repoPath: "ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin",
      approxSizeBytes: 190_000_000,
      minValidBytes: 50_000_000,
      isInternalVAD: false
    ),
    OrvexAIModelDescriptor(
      id: "kotoba-v2-q5_0",
      title: "日语番剧专精",
      detail: "日漫强烈推荐 · 约 538 MB · Kotoba v2 · 日语准确率大幅提升",
      fileName: "ggml-kotoba-whisper-v2.0-q5_0.bin",
      repoPath: "kotoba-tech/kotoba-whisper-v2.0-ggml/resolve/main/ggml-kotoba-whisper-v2.0-q5_0.bin",
      approxSizeBytes: 538_000_000,
      minValidBytes: 100_000_000,
      isInternalVAD: false
    ),
    OrvexAIModelDescriptor(
      id: "large-v3-turbo-q5_0",
      title: "高精度多语",
      detail: "约 574 MB · Turbo · 多语种最高精度",
      fileName: "ggml-large-v3-turbo-q5_0.bin",
      repoPath: "ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin",
      approxSizeBytes: 574_000_000,
      minValidBytes: 150_000_000,
      isInternalVAD: false
    ),
  ]

  public static let appleTranslationModelId = "apple-system"

  public static let translationCatalog: [OrvexAIModelDescriptor] = [
    OrvexAIModelDescriptor(
      id: "hy-mt-1.8b-q4",
      title: "混元翻译 1.8B（推荐）",
      detail: "约 1.13 GB · 腾讯 HY-MT 1.5 · 上下文离线翻译",
      fileName: "HY-MT1.5-1.8B-Q4_K_M.gguf",
      repoPath: "tencent/HY-MT1.5-1.8B-GGUF/resolve/main/HY-MT1.5-1.8B-Q4_K_M.gguf",
      approxSizeBytes: 1_133_080_512,
      minValidBytes: 400_000_000,
      isInternalVAD: false
    ),
    OrvexAIModelDescriptor(
      id: "qwen2.5-3b-q4",
      title: "通义千问 3B（高流畅）",
      detail: "约 2.10 GB · Qwen2.5 3B · 动漫口语更自然",
      fileName: "qwen2.5-3b-instruct-q4_k_m.gguf",
      repoPath: "Qwen/Qwen2.5-3B-Instruct-GGUF/resolve/main/qwen2.5-3b-instruct-q4_k_m.gguf",
      approxSizeBytes: 2_104_932_768,
      minValidBytes: 800_000_000,
      isInternalVAD: false
    ),
    OrvexAIModelDescriptor(
      id: "apple-system",
      title: "Apple 系统离线翻译",
      detail: "0 MB · 极速轻量 · 无上下文",
      fileName: "",
      repoPath: "",
      approxSizeBytes: 0,
      minValidBytes: 0,
      isInternalVAD: false
    ),
  ]

  public static let vadDescriptor = OrvexAIModelDescriptor(
    id: "silero-vad-v5.1.2",
    title: "Silero VAD 语音检测",
    detail: "约 0.9 MB · 过滤纯音乐与静音幻觉",
    fileName: "ggml-silero-v5.1.2.bin",
    repoPath: "ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin",
    approxSizeBytes: 885_000,
    minValidBytes: 100_000,
    isInternalVAD: true
  )

  private let lock = NSLock()
  private var downloadTasks: [String: URLSessionDataTask] = [:]
  private var taskToModelId: [Int: String] = [:]
  private var activeHandles: [Int: FileHandle] = [:]
  private var taskWrittenBytes: [Int: Int64] = [:]
  private var taskExpectedBytes: [Int: Int64] = [:]
  private var taskExactTotalBytes: [Int: Int64] = [:]
  private var taskRequestedOffset: [Int: Int64] = [:]
  private var taskPartURL: [Int: URL] = [:]
  private var taskMirrorSource: [Int: String] = [:]
  private var taskRepoPath: [Int: String] = [:]
  private var downloadProgressMap: [String: Double] = [:]
  private var downloadErrorMap: [String: String] = [:]
  private var completionWaitersByTaskId: [Int: [(Bool, String?) -> Void]] = [:]
  private var lastProgressNotifyAt: CFTimeInterval = 0

  private lazy var session: URLSession = {
    let config = URLSessionConfiguration.default
    config.waitsForConnectivity = true
    config.timeoutIntervalForRequest = 30
    config.timeoutIntervalForResource = 1800
    return URLSession(configuration: config, delegate: self, delegateQueue: nil)
  }()

  private override init() {
    super.init()
    _ = ensureModelsDirectory()
  }

  public var selectedModelId: String {
    get {
      let stored = UserDefaults.standard.string(forKey: Self.modelIdKey) ?? ""
      if Self.catalog.contains(where: { $0.id == stored }) {
        return stored
      }
      return "small-q5_1"
    }
    set {
      guard Self.catalog.contains(where: { $0.id == newValue }) else { return }
      UserDefaults.standard.set(newValue, forKey: Self.modelIdKey)
      notifyStateChanged()
    }
  }

  public var selectedTranslationModelId: String {
    get {
      let stored = UserDefaults.standard.string(forKey: Self.translationModelIdKey) ?? ""
      if Self.translationCatalog.contains(where: { $0.id == stored }) {
        return stored
      }
      return "hy-mt-1.8b-q4"
    }
    set {
      guard Self.translationCatalog.contains(where: { $0.id == newValue }) else { return }
      UserDefaults.standard.set(newValue, forKey: Self.translationModelIdKey)
      notifyStateChanged()
    }
  }

  public var outputMode: String {
    get {
      let stored = UserDefaults.standard.string(forKey: Self.outputModeKey) ?? ""
      if ["bilingual", "chinese", "original"].contains(stored) {
        return stored
      }
      return "bilingual"
    }
    set {
      guard ["bilingual", "chinese", "original"].contains(newValue) else { return }
      UserDefaults.standard.set(newValue, forKey: Self.outputModeKey)
      notifyStateChanged()
    }
  }

  public var sourceLanguage: String {
    get {
      let stored = UserDefaults.standard.string(forKey: Self.sourceLanguageKey) ?? ""
      if ["auto", "ja", "en", "zh"].contains(stored) {
        return stored
      }
      return "auto"
    }
    set {
      guard ["auto", "ja", "en", "zh"].contains(newValue) else { return }
      UserDefaults.standard.set(newValue, forKey: Self.sourceLanguageKey)
      notifyStateChanged()
    }
  }

  public var mirrorSource: String {
    get {
      let stored = UserDefaults.standard.string(forKey: Self.mirrorSourceKey) ?? ""
      if ["hf-mirror", "huggingface"].contains(stored) {
        return stored
      }
      return "hf-mirror"
    }
    set {
      guard ["hf-mirror", "huggingface"].contains(newValue) else { return }
      UserDefaults.standard.set(newValue, forKey: Self.mirrorSourceKey)
      notifyStateChanged()
    }
  }

  @objc(updatePreferencesModelId:translationModelId:outputMode:sourceLanguage:mirrorSource:)
  public func updatePreferences(
    modelId: String?,
    translationModelId: String?,
    outputMode: String?,
    sourceLanguage: String?,
    mirrorSource: String?
  ) {
    if let modelId, Self.catalog.contains(where: { $0.id == modelId }) {
      UserDefaults.standard.set(modelId, forKey: Self.modelIdKey)
    }
    if let translationModelId, Self.translationCatalog.contains(where: { $0.id == translationModelId }) {
      UserDefaults.standard.set(translationModelId, forKey: Self.translationModelIdKey)
    }
    if let outputMode, ["bilingual", "chinese", "original"].contains(outputMode) {
      UserDefaults.standard.set(outputMode, forKey: Self.outputModeKey)
    }
    if let sourceLanguage, ["auto", "ja", "en", "zh"].contains(sourceLanguage) {
      UserDefaults.standard.set(sourceLanguage, forKey: Self.sourceLanguageKey)
    }
    if let mirrorSource, ["hf-mirror", "huggingface"].contains(mirrorSource) {
      UserDefaults.standard.set(mirrorSource, forKey: Self.mirrorSourceKey)
    }
    notifyStateChanged()
  }

  public func descriptor(for modelId: String) -> OrvexAIModelDescriptor? {
    if modelId == Self.vadDescriptor.id {
      return Self.vadDescriptor
    }
    return Self.catalog.first(where: { $0.id == modelId })
      ?? Self.translationCatalog.first(where: { $0.id == modelId })
  }

  public func modelsDirectoryURL() -> URL? {
    guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    return support.appendingPathComponent("Orvex/AIModels", isDirectory: true)
  }

  @discardableResult
  private func ensureModelsDirectory() -> URL? {
    guard let dir = modelsDirectoryURL() else { return nil }
    let fm = FileManager.default
    if !fm.fileExists(atPath: dir.path) {
      try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    var resourceDir = dir
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? resourceDir.setResourceValues(values)
    return dir
  }

  public func localFileURL(for modelId: String) -> URL? {
    guard let desc = descriptor(for: modelId),
          !desc.fileName.isEmpty,
          let dir = modelsDirectoryURL() else { return nil }
    return dir.appendingPathComponent(desc.fileName, isDirectory: false)
  }

  public func partialFileURL(for modelId: String) -> URL? {
    return localFileURL(for: modelId)?.appendingPathExtension("part")
  }

  private func partialMetaURL(for modelId: String) -> URL? {
    return localFileURL(for: modelId)?.appendingPathExtension("part.meta.json")
  }

  private func readPartialMeta(for modelId: String) -> [String: Any]? {
    guard let url = partialMetaURL(for: modelId),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    return obj
  }

  private func writePartialMeta(
    for modelId: String,
    mirrorSource: String,
    repoPath: String,
    etag: String?,
    lastModified: String?,
    exactTotal: Int64
  ) {
    guard let url = partialMetaURL(for: modelId) else { return }
    var payload: [String: Any] = [
      "mirrorSource": mirrorSource,
      "repoPath": repoPath,
      "exactTotal": exactTotal,
    ]
    if let etag, !etag.isEmpty { payload["etag"] = etag }
    if let lastModified, !lastModified.isEmpty { payload["lastModified"] = lastModified }
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) {
      try? data.write(to: url, options: [.atomic])
    }
  }

  private func clearPartialFiles(for modelId: String) {
    if let partURL = partialFileURL(for: modelId) {
      try? FileManager.default.removeItem(at: partURL)
    }
    if let metaURL = partialMetaURL(for: modelId) {
      try? FileManager.default.removeItem(at: metaURL)
    }
  }

  public func partialSizeBytes(for modelId: String) -> Int64 {
    guard let url = partialFileURL(for: modelId),
          let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
          let size = attrs[.size] as? NSNumber else {
      return 0
    }
    return max(0, size.int64Value)
  }

  public func isModelDownloaded(_ modelId: String) -> Bool {
    if modelId == Self.appleTranslationModelId { return true }
    guard let desc = descriptor(for: modelId), let url = localFileURL(for: modelId) else { return false }
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
          let size = attrs[.size] as? NSNumber else {
      return false
    }
    return size.int64Value >= desc.minValidBytes
  }

  public func downloadedSizeBytes(for modelId: String) -> Int64 {
    guard let url = localFileURL(for: modelId),
          let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
          let size = attrs[.size] as? NSNumber else {
      return 0
    }
    return size.int64Value
  }

  public func selectedModelTitle() -> String {
    return descriptor(for: selectedModelId)?.title ?? "轻量多语（推荐）"
  }

  public func selectedTranslationModelTitle() -> String {
    return descriptor(for: selectedTranslationModelId)?.title ?? "混元翻译 1.8B（推荐）"
  }

  public func downloadURL(for modelId: String) -> URL? {
    guard let desc = descriptor(for: modelId), !desc.repoPath.isEmpty else { return nil }
    let base = mirrorSource == "huggingface" ? "https://huggingface.co" : "https://hf-mirror.com"
    return URL(string: "\(base)/\(desc.repoPath)")
  }

  @objc(downloadModel:completion:)
  public func downloadModel(_ modelId: String, completion: ((Bool, String?) -> Void)? = nil) {
    guard let desc = descriptor(for: modelId) else {
      completion?(false, "未知模型标识")
      return
    }
    if isModelDownloaded(modelId) {
      completion?(true, nil)
      return
    }
    guard let remoteURL = downloadURL(for: modelId),
          let partURL = partialFileURL(for: modelId) else {
      completion?(false, "下载地址无效")
      return
    }

    _ = ensureModelsDirectory()

    let activeMirror = mirrorSource

    lock.lock()
    if let activeTask = downloadTasks[modelId] {
      if let completion {
        let tid = activeTask.taskIdentifier
        var list = completionWaitersByTaskId[tid] ?? []
        list.append(completion)
        completionWaitersByTaskId[tid] = list
      }
      lock.unlock()
      return
    }
    var existingBytes = partialSizeBytes(for: modelId)
    if existingBytes > 0 {
      let meta = readPartialMeta(for: modelId)
      let metaMirror = meta?["mirrorSource"] as? String
      let metaRepo = meta?["repoPath"] as? String
      if meta == nil || metaMirror != activeMirror || metaRepo != desc.repoPath {
        clearPartialFiles(for: modelId)
        existingBytes = 0
      }
    }
    var request = URLRequest(url: remoteURL)
    if existingBytes > 0 {
      request.setValue("bytes=\(existingBytes)-", forHTTPHeaderField: "Range")
      downloadProgressMap[modelId] = min(0.99, max(0.01, Double(existingBytes) / Double(max(1, desc.approxSizeBytes))))
    } else {
      downloadProgressMap[modelId] = 0.0
    }
    downloadErrorMap.removeValue(forKey: modelId)
    let task = session.dataTask(with: request)
    let taskId = task.taskIdentifier
    if let completion {
      completionWaitersByTaskId[taskId] = [completion]
    }
    downloadTasks[modelId] = task
    taskToModelId[taskId] = modelId
    taskRequestedOffset[taskId] = existingBytes
    taskWrittenBytes[taskId] = existingBytes
    taskExpectedBytes[taskId] = desc.approxSizeBytes
    taskExactTotalBytes[taskId] = 0
    taskPartURL[taskId] = partURL
    taskMirrorSource[taskId] = activeMirror
    taskRepoPath[taskId] = desc.repoPath
    lock.unlock()

    task.resume()
    notifyStateChanged()
  }

  private func closeAndRemoveHandleLocked(forTaskId taskId: Int) {
    if let handle = activeHandles.removeValue(forKey: taskId) {
      try? handle.synchronize()
      try? handle.close()
    }
    taskWrittenBytes.removeValue(forKey: taskId)
    taskExpectedBytes.removeValue(forKey: taskId)
    taskExactTotalBytes.removeValue(forKey: taskId)
    taskRequestedOffset.removeValue(forKey: taskId)
    taskPartURL.removeValue(forKey: taskId)
    taskMirrorSource.removeValue(forKey: taskId)
    taskRepoPath.removeValue(forKey: taskId)
  }

  @objc(cancelDownload:)
  public func cancelDownload(_ modelId: String) {
    lock.lock()
    let task = downloadTasks.removeValue(forKey: modelId)
    var waiters: [(Bool, String?) -> Void] = []
    if let task {
      let tid = task.taskIdentifier
      taskToModelId.removeValue(forKey: tid)
      closeAndRemoveHandleLocked(forTaskId: tid)
      waiters = completionWaitersByTaskId.removeValue(forKey: tid) ?? []
    }
    downloadProgressMap.removeValue(forKey: modelId)
    lock.unlock()

    task?.cancel()
    for cb in waiters {
      cb(false, "已暂停下载")
    }
    notifyStateChanged()
  }

  @objc(deleteModel:)
  public func deleteModel(_ modelId: String) {
    cancelDownload(modelId)
    if let url = localFileURL(for: modelId) {
      try? FileManager.default.removeItem(at: url)
    }
    clearPartialFiles(for: modelId)
    lock.lock()
    downloadErrorMap.removeValue(forKey: modelId)
    lock.unlock()
    notifyStateChanged()
  }

  @objc(clearAllModels)
  public func clearAllModels() {
    for desc in Self.catalog {
      deleteModel(desc.id)
    }
    for desc in Self.translationCatalog where !desc.repoPath.isEmpty {
      deleteModel(desc.id)
    }
    deleteModel(Self.vadDescriptor.id)
    notifyStateChanged()
  }

  public func ensureModelAndVAD(
    _ modelId: String,
    isCancelled: @escaping () -> Bool,
    progress: @escaping (Double, String) -> Void
  ) -> Result<(modelURL: URL, vadURL: URL?), Error> {
    let vadId = Self.vadDescriptor.id
    let group = DispatchGroup()

    if !isModelDownloaded(vadId) {
      var vadError: String?
      group.enter()
      downloadModel(vadId) { ok, err in
        if !ok { vadError = err }
        group.leave()
      }
      while group.wait(timeout: .now() + 0.15) == .timedOut {
        if isCancelled() {
          cancelDownload(vadId)
          return .failure(NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError, userInfo: [NSLocalizedDescriptionKey: "已取消生成"]))
        }
        progress(0.02, "正在准备语音检测组件…")
      }
      if vadError != nil {
        // VAD is non-fatal fallback if unreachable, Whisper still runs with energy/entropy thresholds.
      }
    }

    if !isModelDownloaded(modelId) {
      var modelOk = false
      var modelErr: String?
      let modelTitle = descriptor(for: modelId)?.title ?? modelId
      group.enter()
      downloadModel(modelId) { ok, err in
        modelOk = ok
        modelErr = err
        group.leave()
      }
      while group.wait(timeout: .now() + 0.2) == .timedOut {
        if isCancelled() {
          cancelDownload(modelId)
          return .failure(NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError, userInfo: [NSLocalizedDescriptionKey: "已取消生成"]))
        }
        lock.lock()
        let frac = downloadProgressMap[modelId] ?? 0.0
        lock.unlock()
        let pct = Int((frac * 100.0).rounded())
        progress(frac, "正在下载模型 \(modelTitle) (\(pct)%)…")
      }
      if !modelOk {
        return .failure(NSError(
          domain: "OrvexAIModelManager",
          code: 2,
          userInfo: [NSLocalizedDescriptionKey: modelErr ?? "模型下载失败，请检查网络连接或切换下载源"]
        ))
      }
    }

    guard let modelURL = localFileURL(for: modelId), isModelDownloaded(modelId) else {
      return .failure(NSError(
        domain: "OrvexAIModelManager",
        code: 3,
        userInfo: [NSLocalizedDescriptionKey: "模型文件校验失败"]
      ))
    }
    let vadURL = isModelDownloaded(vadId) ? localFileURL(for: vadId) : nil
    return .success((modelURL, vadURL))
  }

  public func ensureTranslationModel(
    _ modelId: String,
    isCancelled: @escaping () -> Bool,
    progress: @escaping (Double, String) -> Void
  ) -> Result<URL, Error> {
    if modelId == Self.appleTranslationModelId {
      return .failure(NSError(
        domain: "OrvexAIModelManager",
        code: 4,
        userInfo: [NSLocalizedDescriptionKey: "当前选择为 Apple 系统翻译，无需下载 GGUF 模型"]
      ))
    }

    if !isModelDownloaded(modelId) {
      var modelOk = false
      var modelErr: String?
      let modelTitle = descriptor(for: modelId)?.title ?? modelId
      let group = DispatchGroup()
      group.enter()
      downloadModel(modelId) { ok, err in
        modelOk = ok
        modelErr = err
        group.leave()
      }
      while group.wait(timeout: .now() + 0.2) == .timedOut {
        if isCancelled() {
          cancelDownload(modelId)
          return .failure(NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError, userInfo: [NSLocalizedDescriptionKey: "已取消生成"]))
        }
        lock.lock()
        let frac = downloadProgressMap[modelId] ?? 0.0
        lock.unlock()
        let pct = Int((frac * 100.0).rounded())
        progress(frac, "正在下载翻译模型 \(modelTitle) (\(pct)%)…")
      }
      if !modelOk {
        return .failure(NSError(
          domain: "OrvexAIModelManager",
          code: 5,
          userInfo: [NSLocalizedDescriptionKey: modelErr ?? "翻译模型下载失败，请检查网络或切换下载源"]
        ))
      }
    }

    guard let modelURL = localFileURL(for: modelId), isModelDownloaded(modelId) else {
      return .failure(NSError(
        domain: "OrvexAIModelManager",
        code: 6,
        userInfo: [NSLocalizedDescriptionKey: "翻译模型文件校验失败"]
      ))
    }
    return .success(modelURL)
  }

  private func serializeCatalogRows(
    _ list: [OrvexAIModelDescriptor],
    selectedId: String,
    tasks: [String: URLSessionDataTask],
    prog: [String: Double],
    errs: [String: String],
    totalBytes: inout Int64
  ) -> [[String: Any]] {
    var rows: [[String: Any]] = []
    for desc in list {
      if desc.id == Self.appleTranslationModelId {
        rows.append([
          "id": desc.id,
          "title": desc.title,
          "detail": desc.detail,
          "fileName": desc.fileName,
          "approxSizeBytes": desc.approxSizeBytes,
          "downloadedBytes": Int64(0),
          "status": "downloaded",
          "progress": 1.0,
          "error": "",
          "selected": desc.id == selectedId,
        ])
        continue
      }
      let downloaded = isModelDownloaded(desc.id)
      let bytes = downloaded ? downloadedSizeBytes(for: desc.id) : 0
      totalBytes += bytes
      let downloading = tasks[desc.id] != nil
      let partialBytes = (!downloaded && !downloading) ? partialSizeBytes(for: desc.id) : 0
      if partialBytes > 0 {
        totalBytes += partialBytes
      }
      let reportedBytes = downloaded ? bytes : partialBytes
      let progressValue = prog[desc.id] ?? (
        downloaded
          ? 1.0
          : (partialBytes > 0 ? min(0.99, max(0.01, Double(partialBytes) / Double(max(1, desc.approxSizeBytes)))) : 0.0)
      )
      let status: String = downloading ? "downloading" : (downloaded ? "downloaded" : "notDownloaded")
      rows.append([
        "id": desc.id,
        "title": desc.title,
        "detail": desc.detail,
        "fileName": desc.fileName,
        "approxSizeBytes": desc.approxSizeBytes,
        "downloadedBytes": reportedBytes,
        "status": status,
        "progress": progressValue,
        "error": errs[desc.id] ?? "",
        "selected": desc.id == selectedId,
      ])
    }
    return rows
  }

  @objc(stateDictionary)
  public func stateDictionary() -> [String: Any] {
    lock.lock()
    let tasks = downloadTasks
    let prog = downloadProgressMap
    let errs = downloadErrorMap
    lock.unlock()

    var totalBytes: Int64 = 0
    let models = serializeCatalogRows(
      Self.catalog,
      selectedId: selectedModelId,
      tasks: tasks,
      prog: prog,
      errs: errs,
      totalBytes: &totalBytes
    )
    let translationModels = serializeCatalogRows(
      Self.translationCatalog,
      selectedId: selectedTranslationModelId,
      tasks: tasks,
      prog: prog,
      errs: errs,
      totalBytes: &totalBytes
    )
    if isModelDownloaded(Self.vadDescriptor.id) {
      totalBytes += downloadedSizeBytes(for: Self.vadDescriptor.id)
    }

    return [
      "selectedModelId": selectedModelId,
      "selectedModelTitle": selectedModelTitle(),
      "selectedTranslationModelId": selectedTranslationModelId,
      "selectedTranslationModelTitle": selectedTranslationModelTitle(),
      "outputMode": outputMode,
      "sourceLanguage": sourceLanguage,
      "mirrorSource": mirrorSource,
      "vadDownloaded": isModelDownloaded(Self.vadDescriptor.id),
      "totalDownloadedBytes": totalBytes,
      "models": models,
      "translationModels": translationModels,
    ]
  }

  // MARK: - URLSessionDataDelegate

  private func parseTotalLength(fromContentRange header: String?) -> Int64 {
    guard let header, let slashIdx = header.lastIndex(of: "/") else { return 0 }
    let tail = header[header.index(after: slashIdx)...].trimmingCharacters(in: .whitespacesAndNewlines)
    if tail == "*" { return 0 }
    return Int64(tail) ?? 0
  }

  public func urlSession(
    _ session: URLSession,
    dataTask: URLSessionDataTask,
    didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    let taskId = dataTask.taskIdentifier
    lock.lock()
    guard let modelId = taskToModelId[taskId],
          let partURL = taskPartURL[taskId] else {
      lock.unlock()
      completionHandler(.cancel)
      return
    }
    let requestedOffset = taskRequestedOffset[taskId] ?? 0
    let activeMirror = taskMirrorSource[taskId] ?? mirrorSource
    let activeRepoPath = taskRepoPath[taskId] ?? ""
    lock.unlock()

    guard let desc = descriptor(for: modelId) else {
      completionHandler(.cancel)
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "本地路径无效")
      return
    }

    guard let http = response as? HTTPURLResponse else {
      completionHandler(.cancel)
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "服务器响应无效")
      return
    }

    let statusCode = http.statusCode
    if statusCode == 416 {
      try? FileManager.default.removeItem(at: partURL)
      completionHandler(.cancel)
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "断点文件已失效，请重新点击下载")
      return
    }

    guard statusCode == 200 || statusCode == 206 else {
      completionHandler(.cancel)
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "服务器返回错误 (\(statusCode))")
      return
    }

    let fm = FileManager.default
    _ = ensureModelsDirectory()

    do {
      var initialWritten: Int64 = 0
      var exactTotal: Int64 = 0
      var progressTotal: Int64 = desc.approxSizeBytes

      let responseETag = http.value(forHTTPHeaderField: "ETag")?.trimmingCharacters(in: .whitespacesAndNewlines)
      let responseLastMod = http.value(forHTTPHeaderField: "Last-Modified")?.trimmingCharacters(in: .whitespacesAndNewlines)

      if statusCode == 206 {
        let contentRange = http.value(forHTTPHeaderField: "Content-Range")
        if let cr = contentRange?.trimmingCharacters(in: .whitespacesAndNewlines),
           !cr.isEmpty,
           !cr.lowercased().hasPrefix("bytes \(requestedOffset)-") {
          clearPartialFiles(for: modelId)
          completionHandler(.cancel)
          finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "服务器断点偏移不匹配，请重试")
          return
        }
        guard requestedOffset > 0, fm.fileExists(atPath: partURL.path) else {
          completionHandler(.cancel)
          finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "断点续传状态无效，请重试")
          return
        }
        let parsedTotal = parseTotalLength(fromContentRange: contentRange)
        if parsedTotal > 0 {
          exactTotal = parsedTotal
          progressTotal = parsedTotal
        } else if response.expectedContentLength > 0 {
          exactTotal = requestedOffset + response.expectedContentLength
          progressTotal = exactTotal
        }
        if let savedMeta = readPartialMeta(for: modelId) {
          let savedETag = savedMeta["etag"] as? String
          let savedLastMod = savedMeta["lastModified"] as? String
          let savedTotal = (savedMeta["exactTotal"] as? NSNumber)?.int64Value ?? 0
          let etagMismatch = (savedETag != nil && responseETag != nil && savedETag != responseETag)
          let modMismatch = (savedETag == nil && savedLastMod != nil && responseLastMod != nil && savedLastMod != responseLastMod)
          let totalMismatch = (savedTotal > 0 && exactTotal > 0 && savedTotal != exactTotal)
          if etagMismatch || modMismatch || totalMismatch {
            clearPartialFiles(for: modelId)
            completionHandler(.cancel)
            finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "远端模型版本已变更，已清理旧断点，请重试")
            return
          }
        }
        writePartialMeta(
          for: modelId,
          mirrorSource: activeMirror,
          repoPath: activeRepoPath.isEmpty ? desc.repoPath : activeRepoPath,
          etag: responseETag,
          lastModified: responseLastMod,
          exactTotal: exactTotal
        )
        let handle = try FileHandle(forWritingTo: partURL)
        try handle.seek(toOffset: UInt64(requestedOffset))
        try handle.truncate(atOffset: UInt64(requestedOffset))
        initialWritten = requestedOffset

        lock.lock()
        guard taskToModelId[taskId] == modelId else {
          lock.unlock()
          try? handle.close()
          completionHandler(.cancel)
          return
        }
        activeHandles[taskId] = handle
        taskWrittenBytes[taskId] = initialWritten
        taskExpectedBytes[taskId] = progressTotal
        taskExactTotalBytes[taskId] = exactTotal
        lock.unlock()
      } else {
        // HTTP 200: start fresh from byte 0 (creates/truncates .part cleanly).
        if !fm.createFile(atPath: partURL.path, contents: nil) {
          throw NSError(domain: "OrvexAIModelManager", code: 10, userInfo: [NSLocalizedDescriptionKey: "无法创建临时下载文件"])
        }
        var partRes = partURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? partRes.setResourceValues(values)

        if response.expectedContentLength > 0 {
          exactTotal = response.expectedContentLength
          progressTotal = exactTotal
        }
        writePartialMeta(
          for: modelId,
          mirrorSource: activeMirror,
          repoPath: activeRepoPath.isEmpty ? desc.repoPath : activeRepoPath,
          etag: responseETag,
          lastModified: responseLastMod,
          exactTotal: exactTotal
        )
        let handle = try FileHandle(forWritingTo: partURL)

        lock.lock()
        guard taskToModelId[taskId] == modelId else {
          lock.unlock()
          try? handle.close()
          completionHandler(.cancel)
          return
        }
        activeHandles[taskId] = handle
        taskWrittenBytes[taskId] = 0
        taskExpectedBytes[taskId] = progressTotal
        taskExactTotalBytes[taskId] = exactTotal
        downloadProgressMap[modelId] = 0.0
        lock.unlock()
      }

      completionHandler(.allow)
    } catch {
      completionHandler(.cancel)
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: error.localizedDescription)
    }
  }

  public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    let taskId = dataTask.taskIdentifier
    lock.lock()
    guard let modelId = taskToModelId[taskId],
          let handle = activeHandles[taskId] else {
      lock.unlock()
      return
    }
    var writeError: Error?
    do {
      try handle.write(contentsOf: data)
    } catch {
      writeError = error
    }
    if let writeError {
      lock.unlock()
      dataTask.cancel()
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "写入模型缓存失败：\(writeError.localizedDescription)")
      return
    }

    let written = (taskWrittenBytes[taskId] ?? 0) + Int64(data.count)
    taskWrittenBytes[taskId] = written
    let expected = max(1, taskExpectedBytes[taskId] ?? (descriptor(for: modelId)?.approxSizeBytes ?? 1))
    let fraction = min(0.99, max(0.0, Double(written) / Double(expected)))
    let prev = downloadProgressMap[modelId] ?? 0.0
    downloadProgressMap[modelId] = fraction
    let now = CACurrentMediaTime()
    let shouldNotify = (fraction - prev >= 0.02) || (now - lastProgressNotifyAt >= 0.25)
    if shouldNotify {
      lastProgressNotifyAt = now
    }
    lock.unlock()

    if shouldNotify {
      notifyStateChanged()
    }
  }

  public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    let taskId = task.taskIdentifier
    lock.lock()
    guard let modelId = taskToModelId[taskId] else {
      closeAndRemoveHandleLocked(forTaskId: taskId)
      lock.unlock()
      return
    }
    let partURL = taskPartURL[taskId] ?? partialFileURL(for: modelId)
    let exactTotal = taskExactTotalBytes[taskId] ?? 0
    closeAndRemoveHandleLocked(forTaskId: taskId)
    lock.unlock()

    if let error {
      // Preserve .part on disk across network drops or manual pause/cancel so later downloads resume via HTTP Range.
      let nsError = error as NSError
      if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
        finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: nil)
      } else {
        finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: error.localizedDescription)
      }
      return
    }

    guard let desc = descriptor(for: modelId),
          let destURL = localFileURL(for: modelId),
          let partURL else {
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "本地路径无效")
      return
    }

    let fm = FileManager.default
    guard let attrs = try? fm.attributesOfItem(atPath: partURL.path),
          let size = (attrs[.size] as? NSNumber)?.int64Value,
          size >= desc.minValidBytes,
          (exactTotal <= 0 || size >= exactTotal) else {
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: "下载文件不完整，可点击继续或切换下载源")
      return
    }

    do {
      _ = ensureModelsDirectory()
      if fm.fileExists(atPath: destURL.path) {
        _ = try fm.replaceItemAt(destURL, withItemAt: partURL)
      } else {
        try fm.moveItem(at: partURL, to: destURL)
      }
      var resourceDest = destURL
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? resourceDest.setResourceValues(values)
      if let metaURL = partialMetaURL(for: modelId) {
        try? fm.removeItem(at: metaURL)
      }
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: true, errorMessage: nil)
    } catch {
      finishDownload(modelId: modelId, taskIdentifier: taskId, success: false, errorMessage: error.localizedDescription)
    }
  }

  private func finishDownload(modelId: String, taskIdentifier: Int, success: Bool, errorMessage: String?) {
    lock.lock()
    let isCurrentTask = (downloadTasks[modelId]?.taskIdentifier == taskIdentifier)
    if isCurrentTask {
      downloadTasks.removeValue(forKey: modelId)
      if success {
        downloadProgressMap[modelId] = 1.0
        downloadErrorMap.removeValue(forKey: modelId)
      } else {
        downloadProgressMap.removeValue(forKey: modelId)
        if let errorMessage, !errorMessage.isEmpty {
          downloadErrorMap[modelId] = errorMessage
        }
      }
    }
    taskToModelId.removeValue(forKey: taskIdentifier)
    closeAndRemoveHandleLocked(forTaskId: taskIdentifier)
    let waiters = completionWaitersByTaskId.removeValue(forKey: taskIdentifier) ?? []
    lock.unlock()

    for cb in waiters {
      cb(success, errorMessage)
    }
    notifyStateChanged()
  }

  private func notifyStateChanged() {
    DispatchQueue.main.async {
      NotificationCenter.default.post(name: Self.stateChangedNotification, object: self)
    }
  }
}
