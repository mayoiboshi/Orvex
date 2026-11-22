import XCTest

final class OrvexRNUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testPlayerBrowserSearchUnplayedAndQueueIntegrity() throws {
    try requireVideoImportFixtures()
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()
    // Use a fresh generated folder per run; do not erase existing simulator history.
    guard let fixture = ProcessInfo.processInfo.environment["ORVEX_BROWSER_FILTER_FIXTURE"], !fixture.isEmpty else {
      throw XCTSkip("Requires ORVEX_BROWSER_FILTER_FIXTURE naming a fresh generated simulator folder")
    }
    func reach(_ element: XCUIElement, up: Bool = true) {
      for _ in 0..<10 {
        if element.isHittable { break }
        let above = element.exists && element.frame.maxY < app.frame.minY + 60
        let below = element.exists && element.frame.minY > app.frame.maxY - 40
        if above || (!below && !up) { app.swipeDown() } else { app.swipeUp() }
      }
      XCTAssertTrue(element.isHittable)
    }
    tapPlayer(app.descendants(matching: .any).matching(identifier: "tab-library").firstMatch)
    let root = app.buttons["浏览文件夹 " + fixture]
    if !root.exists {
      tapPlayer(app.buttons["添加文件夹"])
      XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20))
      let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "浏览"])).firstMatch
      if browse.exists { tapPlayer(browse) }
      let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "我的 iPhone", "我的iPhone", "On My iPad", "我的 iPad", "我的iPad"])).firstMatch
      if local.exists { tapPlayer(local) }
      tapPlayer(app.cells.matching(NSPredicate(format: "label CONTAINS %@", fixture)).firstMatch)
      tapPlayer(app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "打开", "选取", "Choose"])).firstMatch)
      if !root.waitForExistence(timeout: 8) {
        let confirm = app.buttons.matching(identifier: "DOCPicker.actionButton").firstMatch
        if confirm.exists { tapPlayer(confirm) }
      }
    }
    XCTAssertTrue(root.waitForExistence(timeout: 25)); reach(root); tapPlayer(root)
    let episode1 = app.buttons["播放 BrowserParity.S01E01.mkv"].firstMatch
    XCTAssertTrue(episode1.waitForExistence(timeout: 20)); reach(episode1); tapPlayer(episode1)
    let time = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{2}:[0-9]{2} / 02:00")).firstMatch
    XCTAssertTrue(time.waitForExistence(timeout: 30))
    Thread.sleep(forTimeInterval: 4)
    if !app.buttons["暂停"].firstMatch.isHittable { app.descendants(matching: .any).matching(identifier: "播放器播放").firstMatch.tap() }
    tapPlayer(app.buttons["暂停"].firstMatch)
    let search = app.textFields["player-browser-search"]
    reach(search)
    let unplayed = app.switches["player-browser-unplayed"]
    func collectionRow(_ episode: String) -> XCUIElement {
      app.buttons.matching(NSPredicate(format: "(identifier BEGINSWITH %@ OR identifier BEGINSWITH %@) AND label CONTAINS %@", "player-detail-collection-", "player-detail-entry-", episode)).firstMatch
    }
    func searchFor(_ value: String) { reach(search, up: false); tapPlayer(search); search.typeText(value + "\n") }
    func clearSearch() { let clear = app.buttons["player-browser-clear-search"]; reach(clear, up: false); tapPlayer(clear) }
    print("Browser initial hierarchy: \(app.debugDescription)")
    XCTAssertTrue(collectionRow("S01E01").exists)
    reach(unplayed); tapPlayer(unplayed)
    XCTAssertEqual(unplayed.value as? String, "1")
    XCTAssertFalse(collectionRow("S01E01").exists, "Actual playback history must hide the watched item")
    XCTAssertTrue(collectionRow("S01E02").exists)
    searchFor("  s01e03  ")
    XCTAssertTrue(collectionRow("S01E03").exists)
    XCTAssertFalse(collectionRow("S01E02").exists)
    attachScreenshot(app: app, name: "Browser filters trimmed case-insensitive current list search")
    clearSearch()
    XCTAssertTrue(collectionRow("S01E02").exists)
    searchFor("no_such_media")
    XCTAssertTrue(app.staticTexts["没有匹配的视频"].waitForExistence(timeout: 5))
    let reset = app.buttons["player-browser-reset"]; reach(reset); tapPlayer(reset)
    XCTAssertEqual(unplayed.value as? String, "0")
    XCTAssertTrue(collectionRow("S01E01").exists)
    let folderMode = app.buttons["浏览文件夹"]
    if folderMode.exists { reach(folderMode, up: false); tapPlayer(folderMode) }
    reach(unplayed); tapPlayer(unplayed)
    searchFor("no_such_media")
    let nested = app.buttons["打开文件夹 Nested"]
    XCTAssertTrue(nested.exists, "Directories must remain visible despite video filtering")
    reach(nested)
    attachScreenshot(app: app, name: "Browser filters no-match keeps Nested directory")
    tapPlayer(nested)
    XCTAssertFalse(app.buttons["player-browser-clear-search"].exists, "Navigation must clear query")
    XCTAssertEqual(unplayed.value as? String, "1", "Navigation must retain unplayed filter")
    XCTAssertTrue(app.buttons["播放 ChildEpisode.mkv"].exists)
    attachScreenshot(app: app, name: "Browser filters nested directory query reset")
    let rootCrumb = app.buttons["定位到 " + fixture]; reach(rootCrumb, up: false); tapPlayer(rootCrumb)
    let collectionMode = app.buttons["浏览同一剧集"]
    if collectionMode.exists { reach(collectionMode, up: false); tapPlayer(collectionMode) }
    XCTAssertEqual(unplayed.value as? String, "1")
    searchFor("s01e03")
    let third = collectionRow("S01E03"); reach(third); tapPlayer(third)
    let advanced = app.buttons["更多播放设置"]; reach(advanced, up: false); tapPlayer(advanced)
    XCTAssertTrue(app.staticTexts["第 3 集 · 3 / 3"].firstMatch.waitForExistence(timeout: 10), "Filtered row must retain original index and full queue")
    reach(app.staticTexts["第 3 集 · 3 / 3"].firstMatch)
    attachScreenshot(app: app, name: "Browser filters original full queue index")
    reach(advanced, up: false); tapPlayer(advanced)
    Thread.sleep(forTimeInterval: 4)
    reach(search)
    if unplayed.value as? String != "1" { reach(unplayed); tapPlayer(unplayed) }
    XCTAssertFalse(collectionRow("S01E03").exists, "Newly played item must disappear from unplayed view")
    XCTAssertTrue(collectionRow("S01E02").exists)
    attachScreenshot(app: app, name: "Browser filters new playback excluded without shrinking queue")
  }

  @MainActor
  func testUnifiedBrandAcrossMainTabs() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()
    let brand = app.staticTexts["orvex-brand-wordmark"]
    XCTAssertTrue(brand.waitForExistence(timeout: 20))
    let reference = brand.frame
    for tab in ["home", "library", "history", "settings"] {
      tapPlayer(app.descendants(matching: .any).matching(identifier: "tab-" + tab).firstMatch)
      XCTAssertTrue(brand.waitForExistence(timeout: 5))
      for _ in 0..<6 { if brand.isHittable { break }; app.swipeDown() }
      XCTAssertTrue(brand.isHittable)
      XCTAssertEqual(brand.frame.width, reference.width, accuracy: 1, "Brand width should match home on " + tab)
      XCTAssertEqual(brand.frame.height, reference.height, accuracy: 1, "Brand height should match home on " + tab)
      XCTAssertEqual(brand.frame.minX, reference.minX, accuracy: 1, "Brand left alignment should match home on " + tab)
      attachScreenshot(app: app, name: "Unified brand " + tab)
      print("Unified brand \(tab): \(brand.frame)")
    }
  }

  @MainActor
  func testTabsAndNativeVideoPickerPresentationAndCancellation() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()

    let homeTab = app.descendants(matching: .any).matching(identifier: "tab-home").firstMatch
    XCTAssertTrue(homeTab.waitForExistence(timeout: 20), "Home tab should be visible after launch")
    XCTAssertTrue(app.staticTexts["首页"].exists, "The Home heading should be visible")
    let homeSearch = app.buttons["搜索媒体"]
    XCTAssertTrue(homeSearch.waitForExistence(timeout: 5), "Home search should be visible beside the heading")
    XCTAssertTrue(homeSearch.isHittable, "Home search should be reachable beside the heading")
    attachScreenshot(app: app, name: "Home heading and actions")

    let libraryTab = app.descendants(matching: .any).matching(identifier: "tab-library").firstMatch
    tap(homeSearch)
    XCTAssertTrue(app.textFields["搜索作品或文件名"].waitForExistence(timeout: 5), "Home search should open the existing library search")
    tap(homeTab)
    let localLibrary = app.buttons["打开本地媒体库"]
    XCTAssertTrue(localLibrary.waitForExistence(timeout: 5))
    for _ in 0..<6 {
      if localLibrary.isHittable { break }
      app.swipeUp()
    }
    XCTAssertTrue(localLibrary.isHittable)
    localLibrary.tap()
    XCTAssertTrue(app.textFields["搜索作品或文件名"].waitForExistence(timeout: 5))
    tap(homeTab)
    tap(libraryTab)
    XCTAssertTrue(app.textFields["搜索作品或文件名"].waitForExistence(timeout: 5), "Library tab should remain functional")

    tap(app.descendants(matching: .any).matching(identifier: "tab-history").firstMatch)
    XCTAssertTrue(app.staticTexts["最近播放"].waitForExistence(timeout: 5), "History page should be visible")

    tap(app.descendants(matching: .any).matching(identifier: "tab-settings").firstMatch)
    XCTAssertTrue(app.staticTexts["外观"].waitForExistence(timeout: 5), "Settings page should be visible")

    tap(homeTab)
    let homeImport = app.buttons["导入视频"].firstMatch
    XCTAssertTrue(homeImport.waitForExistence(timeout: 5), "Home import entry should be visible")
    for _ in 0..<8 {
      if homeImport.isHittable { break }
      app.swipeDown()
    }
    XCTAssertTrue(homeImport.isHittable)
    homeImport.tap()

    let nativePickerButton = app.buttons["选择视频"]
    XCTAssertTrue(nativePickerButton.waitForExistence(timeout: 10), "Opening the player should mount the native VLC view")
    XCTAssertTrue(nativePickerButton.isHittable, "The native picker button should not be covered by player detail copy")
    XCTAssertTrue(app.staticTexts["播放器"].exists, "The player page heading should be visible")
    let pickerFrame = nativePickerButton.frame
    tap(nativePickerButton)
    print("Native picker button frame: \(pickerFrame), hittable: \(nativePickerButton.isHittable)")
    print("App AX hierarchy after picker tap:\n\(app.debugDescription)")
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    print("SpringBoard AX hierarchy after picker tap:\n\(springboard.debugDescription)")
    attachScreenshot(app: app, name: "After native picker tap")

    let pickerNavigationBar = app.navigationBars.firstMatch
    XCTAssertTrue(pickerNavigationBar.waitForExistence(timeout: 10), "The system document picker should be presented")

    let cancelPredicate = NSPredicate(format: "label == %@ OR label == %@", "取消", "Cancel")
    let cancelButton = app.buttons.matching(cancelPredicate).firstMatch
    if !cancelButton.waitForExistence(timeout: 5) {
      let overflow = app.buttons["TopOverflowBarButtonItem"]
      if overflow.exists { tapPlayer(overflow) }
    }
    XCTAssertTrue(cancelButton.waitForExistence(timeout: 5), "The picker should expose a cancel action")
    tap(cancelButton)

    XCTAssertTrue(nativePickerButton.waitForExistence(timeout: 5), "Cancelling the picker should return to the mounted player")
    XCTAssertTrue(nativePickerButton.isHittable, "The player should be interactive after picker cancellation")
  }

  @MainActor
  func testLibraryImportEntriesAndFolderCancellation() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()
    let library = app.descendants(matching: .any).matching(identifier: "tab-library").firstMatch
    XCTAssertTrue(library.waitForExistence(timeout: 20))
    tap(library)
    tap(app.buttons["添加文件夹"])
    let cancel = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "取消", "Cancel")).firstMatch
    XCTAssertTrue(cancel.waitForExistence(timeout: 10))
    attachScreenshot(app: app, name: "Library folder picker")
    tap(cancel)
    XCTAssertTrue(app.buttons["添加文件夹"].waitForExistence(timeout: 10))
    tap(app.buttons["导入视频"].firstMatch)
    let choose = app.buttons["选择视频"]
    XCTAssertTrue(choose.waitForExistence(timeout: 10))
    tap(choose)
    XCTAssertTrue(cancel.waitForExistence(timeout: 10))
    attachScreenshot(app: app, name: "Library video picker")
    tap(cancel)
    XCTAssertTrue(choose.waitForExistence(timeout: 10))
  }

  @MainActor
  func testExpoNativeButtonRepeatedPressAndRelaunch() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--expo-ui-p0"]
    app.launch()
    let button = app.buttons["Expo P0 press"]
    XCTAssertTrue(button.waitForExistence(timeout: 20))
    tap(button)
    XCTAssertTrue(app.staticTexts["Expo P0 count 1"].waitForExistence(timeout: 5))
    tap(button)
    XCTAssertTrue(app.staticTexts["Expo P0 count 2"].waitForExistence(timeout: 5))
    app.terminate()
    app.launch()
    XCTAssertTrue(app.staticTexts["Expo P0 count 0"].waitForExistence(timeout: 20))
  }

  @MainActor
  func testHomeP2InMemoryCallbacksAndLayout() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--home-p2"]
    app.launch()
    let resume = app.buttons["继续播放"]
    XCTAssertTrue(resume.waitForExistence(timeout: 20))
    for _ in 0..<4 {
      if resume.isHittable { break }
      app.swipeUp()
    }
    XCTAssertTrue(resume.isHittable)
    attachScreenshot(app: app, name: "P2 in-memory home at current system text size")
    tap(resume)
    XCTAssertTrue(app.staticTexts["P2 event 续播回调 home-p2-memory-0（未播放）"].waitForExistence(timeout: 5))
    let grid = app.descendants(matching: .any).matching(identifier: "home-recent-grid").firstMatch
    for _ in 0..<5 {
      if app.buttons["播放 没有封面的旅途.mkv"].isHittable { break }
      app.swipeUp()
    }
    XCTAssertTrue(grid.exists)
    let missingCover = app.buttons["播放 没有封面的旅途.mkv"]
    XCTAssertTrue(missingCover.isHittable)
    attachScreenshot(app: app, name: "P2 in-memory poster grid with missing covers and long title")
    tap(missingCover)
    XCTAssertTrue(app.staticTexts["P2 event 播放回调 home-p2-memory-4（未播放）"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testHomeP3FullPageAccessibilityAndMaterials() throws {
    let app = XCUIApplication()
    app.launch()
    let home = app.descendants(matching: .any).matching(identifier: "tab-home").firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 20))
    setReducedTransparency(app: app, enabled: false)
    XCTAssertTrue(app.buttons["搜索媒体"].isHittable)
    XCTAssertTrue(app.buttons["导入视频"].firstMatch.isHittable)
    attachScreenshot(app: app, name: "P3 full home native glass current system text size")
    try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait, .textClipped])
    setReducedTransparency(app: app, enabled: true)
    XCTAssertTrue(app.buttons["搜索媒体"].isHittable)
    attachScreenshot(app: app, name: "P3 full home reduced transparency")
    try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait, .textClipped])
    tap(app.buttons["搜索媒体"])
    XCTAssertTrue(app.textFields["搜索作品或文件名"].waitForExistence(timeout: 5))
    tap(app.descendants(matching: .any).matching(identifier: "tab-history").firstMatch)
    XCTAssertTrue(app.staticTexts["最近播放"].waitForExistence(timeout: 5))
    setReducedTransparency(app: app, enabled: false)
    let localLibrary = app.buttons["打开本地媒体库"]
    let navigation = app.descendants(matching: .any).matching(identifier: "bottom-tab-bar").firstMatch
    for _ in 0..<6 {
      if localLibrary.isHittable && localLibrary.frame.maxY <= navigation.frame.minY { break }
      app.swipeUp()
    }
    XCTAssertTrue(localLibrary.isHittable)
    XCTAssertLessThanOrEqual(localLibrary.frame.maxY, navigation.frame.minY, "Last home card must scroll fully above measured navigation")
    attachScreenshot(app: app, name: "P3 bottom content clears measured navigation")
    for _ in 0..<6 {
      if localLibrary.isHittable { break }
      app.swipeUp()
    }
    XCTAssertTrue(localLibrary.isHittable)
    localLibrary.tap()
    XCTAssertTrue(app.textFields["搜索作品或文件名"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testHomeP4RealMediaImportAndResume() throws {
    #if !targetEnvironment(simulator)
    throw XCTSkip("Synthetic fixture verification is simulator-only")
    #endif
    try XCTSkipUnless(ProcessInfo.processInfo.environment["ORVEX_P4_MEDIA"] == "1", "Requires generated fixture in an isolated simulator; never enable on a personal device")
    let fixtureName = ProcessInfo.processInfo.environment["ORVEX_P4_FILENAME"] ?? "OrvexP4Synthetic"
    let app = XCUIApplication()
    app.launch()
    tap(app.buttons["导入视频"].firstMatch)
    let brand = app.descendants(matching: .any).matching(identifier: "orvex-brand-mark-player").firstMatch
    XCTAssertTrue(brand.waitForExistence(timeout: 5))
    XCTAssertGreaterThanOrEqual(brand.frame.minY, app.frame.minY + 18, "Player heading must respect top safe-area padding")
    tap(app.buttons["选择视频"])
    let browse = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Browse", "浏览")).firstMatch
    if browse.waitForExistence(timeout: 3) { tap(browse) }
    let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "我的 iPhone", "我的iPhone", "On My iPad", "我的 iPad", "我的iPad"])).firstMatch
    if local.waitForExistence(timeout: 3) { tap(local) }
    print("P4 picker hierarchy: \(app.debugDescription)")
    let fixture = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fixtureName)).firstMatch
    XCTAssertTrue(fixture.waitForExistence(timeout: 10), "Generated fixture must be visible in isolated Files")
    tap(fixture)
    let time = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{2}:[0-9]{2} / 02:00")).firstMatch
    XCTAssertTrue(time.waitForExistence(timeout: 30), "Real VLC must report fixture duration")
    let video = app.descendants(matching: .any).matching(identifier: "播放器播放").firstMatch
    var first = -1
    for _ in 0..<25 {
      if !time.exists { tap(video) }
      if time.exists { first = mediaSeconds(time.label) }
      if first >= 12 { break }
      Thread.sleep(forTimeInterval: 1)
    }
    XCTAssertGreaterThanOrEqual(first, 12)
    attachScreenshot(app: app, name: "P4 real synthetic playback after 12 seconds")
    Thread.sleep(forTimeInterval: 4)
    if !time.exists { tap(video) }
    XCTAssertTrue(time.waitForExistence(timeout: 3))
    XCTAssertGreaterThanOrEqual(mediaSeconds(time.label), first + 3)
    attachScreenshot(app: app, name: "P4 real synthetic playback advanced")
    tap(app.buttons["最小化播放器"])
    let home = app.descendants(matching: .any).matching(identifier: "tab-home").firstMatch
    tap(home)
    XCTAssertTrue(app.buttons["继续播放"].waitForExistence(timeout: 10))
    attachScreenshot(app: app, name: "P4 real imported home and progress")
    app.terminate()
    app.launch()
    let resume = app.buttons["继续播放"]
    XCTAssertTrue(resume.waitForExistence(timeout: 20), "Stored real history must survive cold launch")
    let hero = app.descendants(matching: .any).matching(identifier: "home-hero").firstMatch
    XCTAssertTrue(hero.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", fixtureName)).firstMatch.exists, "Cold-launch hero must identify this run’s imported fixture")
    let readyThumbnail = hero.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "thumbnail-", "-ready-visible")).firstMatch
    let thumbnailReady = readyThumbnail.waitForExistence(timeout: 35)
    print("P4 hero after thumbnail wait: \(hero.debugDescription)")
    attachScreenshot(app: app, name: "P4 persisted home after relaunch")
    XCTAssertTrue(thumbnailReady, "Real imported media must produce a visible ready hero thumbnail")
    let resumeStarted = ProcessInfo.processInfo.systemUptime
    tap(resume)
    XCTAssertTrue(time.waitForExistence(timeout: 20))
    var resumedPosition = -1
    var resumedElapsed: TimeInterval = 0
    for _ in 0..<8 {
      if !time.exists { tap(video) }
      if time.exists {
        resumedPosition = mediaSeconds(time.label)
        resumedElapsed = ProcessInfo.processInfo.systemUptime - resumeStarted
        if resumedPosition >= first && Double(resumedPosition) > resumedElapsed + 5 { break }
      }
      Thread.sleep(forTimeInterval: 1)
    }
    XCTAssertGreaterThanOrEqual(resumedPosition, first)
    XCTAssertGreaterThan(Double(resumedPosition), resumedElapsed + 5, "Playback from zero must not satisfy resume verification")
    if !time.exists { tap(video) }
    attachScreenshot(app: app, name: "P4 resumed real playback")
    print("P4 resumed position: \(resumedPosition), elapsed after tap: \(resumedElapsed), previous lower bound: \(first)")
  }

  @MainActor
  func testLibraryFolderSelectionAndScan() throws {
    try requireVideoImportFixtures()
    let app = XCUIApplication()
    app.launch()
    tap(app.descendants(matching: .any).matching(identifier: "tab-library").firstMatch)
    tap(app.buttons["添加文件夹"])
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20))
    let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "浏览"])).firstMatch
    if browse.exists { tap(browse) }
    let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "我的 iPhone", "我的iPhone", "On My iPad", "我的 iPad", "我的iPad"])).firstMatch
    if local.exists { tap(local) }
    let folder = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "OrvexFolderCheck")).firstMatch
    XCTAssertTrue(folder.waitForExistence(timeout: 15))
    tap(folder)
    attachScreenshot(app: app, name: "Folder picker inside generated folder")
    let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "打开", "选取", "Choose"])).firstMatch
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    tap(open)
    let root = app.buttons["浏览文件夹 OrvexFolderCheck"]
    XCTAssertTrue(root.waitForExistence(timeout: 20))
    tap(root)
    let episode = app.buttons["播放 FolderEpisode.mkv"].firstMatch
    XCTAssertTrue(episode.waitForExistence(timeout: 20))
    attachScreenshot(app: app, name: "Imported folder scan MKV visible")
    tap(episode)
    let time = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{2}:[0-9]{2} / 02:00")).firstMatch
    XCTAssertTrue(time.waitForExistence(timeout: 30))
    attachScreenshot(app: app, name: "Folder MKV real VLC playback")
  }

  @MainActor
  func testMKVImportAndVLCPlayback() throws { try verifyVideoImportFixture("OrvexMKVCheck") }

  @MainActor
  func testUppercaseMKVImportAndVLCPlayback() throws { try verifyVideoImportFixture("OrvexUppercase") }

  @MainActor
  func testMP4ImportAndVLCPlayback() throws { try verifyVideoImportFixture("OrvexMP4Check") }

  @MainActor
  func testMOVImportAndVLCPlayback() throws { try verifyVideoImportFixture("OrvexMOVCheck") }

  @MainActor
  func testPlayerReferenceOverlayRealMKV() throws {
    try verifyPlayerReferenceOverlay(onlyPausedSeek: false)
  }

  @MainActor
  func testPlayerReferencePausedSeek() throws {
    try verifyPlayerReferenceOverlay(onlyPausedSeek: true)
  }

  @MainActor
  private func verifyPlayerReferenceOverlay(onlyPausedSeek: Bool) throws {
    try requireVideoImportFixtures()
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()
    openLocalVideoPicker(app)
    let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "OrvexMKVCheck")).firstMatch
    XCTAssertTrue(file.waitForExistence(timeout: 20))
    tapPlayer(file)
    let time = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{2}:[0-9]{2} / 02:00")).firstMatch
    XCTAssertTrue(time.waitForExistence(timeout: 30))
    let pause = app.buttons["暂停"].firstMatch
    if pause.exists { tapPlayer(pause) }
    attachScreenshot(app: app, name: "Player reference portrait real MKV")
    tapPlayer(app.buttons["全屏"].firstMatch)
    XCUIDevice.shared.orientation = .landscapeLeft
    Thread.sleep(forTimeInterval: 2)
    let exit = app.buttons["退出全屏"].firstMatch
    XCTAssertTrue(exit.waitForExistence(timeout: 10))
    XCTAssertTrue(exit.isHittable)
    attachScreenshot(app: app, name: "Player reference landscape controls")
    XCUIDevice.shared.orientation = .landscapeRight
    Thread.sleep(forTimeInterval: 2)
    XCTAssertTrue(exit.isHittable)
    XCTAssertTrue(app.buttons["锁定控件"].firstMatch.isHittable)
    attachScreenshot(app: app, name: "Player reference landscape right safe area")
    XCUIDevice.shared.orientation = .landscapeLeft
    Thread.sleep(forTimeInterval: 2)
    let before = mediaSeconds(time.label)
    if onlyPausedSeek {
      let target = app.staticTexts["player-paused-seek-target"]
      func targetSeconds() -> Int { mediaSeconds(target.label.replacingOccurrences(of: "定位目标 ", with: "")) }
      tapPlayer(app.buttons["前进 10 秒"].firstMatch)
      XCTAssertTrue(target.waitForExistence(timeout: 5))
      XCTAssertEqual(targetSeconds(), before + 10)
      Thread.sleep(forTimeInterval: 2)
      attachScreenshot(app: app, name: "Player reference paused forward target and frame")
      tapPlayer(app.buttons["前进 10 秒"].firstMatch)
      XCTAssertEqual(targetSeconds(), before + 20, "Repeated seek must accumulate on the explicit target")
      Thread.sleep(forTimeInterval: 2)
      attachScreenshot(app: app, name: "Player reference paused repeated target and frame")
      tapPlayer(app.buttons["后退 10 秒"].firstMatch)
      XCTAssertEqual(targetSeconds(), before + 10)
      Thread.sleep(forTimeInterval: 2)
      attachScreenshot(app: app, name: "Player reference paused backward target and frame")
      XCTAssertTrue(app.buttons["播放"].firstMatch.exists, "Seeking must preserve paused state")
      tapPlayer(app.buttons["播放"].firstMatch)
      let reconciled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: target)
      XCTAssertEqual(XCTWaiter.wait(for: [reconciled], timeout: 8), .completed)
      Thread.sleep(forTimeInterval: 2)
      if !app.buttons["暂停"].firstMatch.isHittable { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap() }
      tapPlayer(app.buttons["暂停"].firstMatch)
      XCTAssertGreaterThanOrEqual(mediaSeconds(time.label), before + 10, "Confirmed elapsed must reconcile after playback resumes")
      XCTAssertFalse(target.exists)
      attachScreenshot(app: app, name: "Player reference seek reconciled actual playback")
      return
    }
    tapPlayer(app.buttons["锁定控件"].firstMatch)
    XCTAssertTrue(app.buttons["解锁控件"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["前进 10 秒"].firstMatch.isHittable)
    attachScreenshot(app: app, name: "Player reference locked controls")
    tapPlayer(app.buttons["解锁控件"].firstMatch)
    for _ in 0..<2 {
      tapPlayer(app.buttons["字幕"].firstMatch)
      XCTAssertTrue(app.buttons["加载本地字幕"].waitForExistence(timeout: 5))
      attachScreenshot(app: app, name: "Player reference subtitle popover")
      tapPlayer(app.buttons["关闭播放菜单"].firstMatch)
      tapPlayer(app.buttons["音轨"].firstMatch)
      XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 5))
      attachScreenshot(app: app, name: "Player reference audio popover")
      tapPlayer(app.buttons["关闭播放菜单"].firstMatch)
    }
    tapPlayer(app.buttons["播放设置"].firstMatch)
    tapPlayer(app.buttons["完整显示"].firstMatch)
    XCTAssertTrue(exit.waitForExistence(timeout: 5))
    tapPlayer(app.buttons["播放"].firstMatch)
    Thread.sleep(forTimeInterval: 5)
    if !app.buttons["暂停"].firstMatch.isHittable {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
    }
    tapPlayer(app.buttons["暂停"].firstMatch)
    XCTAssertGreaterThan(mediaSeconds(time.label), before + 2)
    attachScreenshot(app: app, name: "Player reference playback advanced")
    tapPlayer(exit)
    XCUIDevice.shared.orientation = .portrait
    XCTAssertTrue(app.buttons["最小化播放器"].waitForExistence(timeout: 10))
    Thread.sleep(forTimeInterval: 2)
    XCTAssertTrue(time.exists)
    let restoredPosition = mediaSeconds(time.label)
    attachScreenshot(app: app, name: "Player reference restored portrait frame")
    tapPlayer(app.buttons["播放"].firstMatch)
    Thread.sleep(forTimeInterval: 4)
    let inlineVideo = app.descendants(matching: .any).matching(identifier: "播放器播放").firstMatch
    if !app.buttons["暂停"].firstMatch.isHittable { inlineVideo.tap() }
    tapPlayer(app.buttons["暂停"].firstMatch)
    XCTAssertGreaterThan(mediaSeconds(time.label), restoredPosition + 1)
    attachScreenshot(app: app, name: "Player reference restored portrait advanced")
    tapPlayer(app.buttons["最小化播放器"])
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tab-home").firstMatch.waitForExistence(timeout: 5))
  }

  @MainActor
  func testPlayerReferenceCorruptFolderThumbnail() throws {
    try requireVideoImportFixtures()
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()
    tapPlayer(app.descendants(matching: .any).matching(identifier: "tab-library").firstMatch)
    tapPlayer(app.buttons["添加文件夹"])
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20))
    let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "浏览"])).firstMatch
    if browse.exists { tapPlayer(browse) }
    let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "我的 iPhone", "我的iPhone", "On My iPad", "我的 iPad", "我的iPad"])).firstMatch
    if local.exists { tapPlayer(local) }
    tapPlayer(app.cells.matching(NSPredicate(format: "label CONTAINS %@", "OrvexCorruptThumbnail")).firstMatch)
    tapPlayer(app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "打开", "选取", "Choose"])).firstMatch)
    let root = app.buttons["浏览文件夹 OrvexCorruptThumbnail"]
    if !root.waitForExistence(timeout: 8) {
      let confirm = app.buttons.matching(identifier: "DOCPicker.actionButton").firstMatch
      if confirm.exists { tapPlayer(confirm) }
    }
    XCTAssertTrue(root.waitForExistence(timeout: 25))
    for _ in 0..<6 { if root.isHittable { break }; app.swipeUp() }
    tapPlayer(root)
    XCTAssertTrue(app.buttons["播放 CorruptThumbnail.mkv"].firstMatch.waitForExistence(timeout: 20))
    Thread.sleep(forTimeInterval: 28)
    attachScreenshot(app: app, name: "Player reference corrupt thumbnail fallback remains responsive")
    XCTAssertTrue(app.buttons["播放 CorruptThumbnail.mkv"].firstMatch.isHittable)
    print("Corrupt thumbnail bounded observation complete; lifecycle release must be independently checked in simulator log")
  }

  @MainActor
  func testPlayerReferenceEpisodeRail() throws {
    try requireVideoImportFixtures()
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launch()
    tapPlayer(app.descendants(matching: .any).matching(identifier: "tab-library").firstMatch)
    if !app.buttons["浏览文件夹 OrvexPlayerQueue"].exists {
    tapPlayer(app.buttons["添加文件夹"])
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20))
    let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "浏览"])).firstMatch
    if browse.exists { tapPlayer(browse) }
    let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "我的 iPhone", "我的iPhone", "On My iPad", "我的 iPad", "我的iPad"])).firstMatch
    if local.exists { tapPlayer(local) }
    tapPlayer(app.cells.matching(NSPredicate(format: "label CONTAINS %@", "OrvexPlayerQueue")).firstMatch)
    tapPlayer(app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "打开", "选取", "Choose"])).firstMatch)
    if !app.buttons["浏览文件夹 OrvexPlayerQueue"].waitForExistence(timeout: 8) {
      let confirm = app.buttons.matching(identifier: "DOCPicker.actionButton").firstMatch
      if confirm.exists { tapPlayer(confirm) }
    }
    XCTAssertTrue(app.buttons["浏览文件夹 OrvexPlayerQueue"].waitForExistence(timeout: 25))
    }
    let queueRoot = app.buttons["浏览文件夹 OrvexPlayerQueue"]
    for _ in 0..<4 {
      if queueRoot.isHittable { break }
      app.swipeUp()
    }
    tapPlayer(queueRoot)
    tapPlayer(app.buttons["播放 PlayerReference.S01E01.mkv"].firstMatch)
    XCTAssertTrue(app.buttons["全屏"].firstMatch.waitForExistence(timeout: 30))
    let pause = app.buttons["暂停"].firstMatch
    if pause.exists { tapPlayer(pause) }
    tapPlayer(app.buttons["全屏"].firstMatch)
    XCUIDevice.shared.orientation = .landscapeLeft
    Thread.sleep(forTimeInterval: 2)
    tapPlayer(app.buttons["前进 10 秒"].firstMatch)
    XCTAssertTrue(app.staticTexts["player-paused-seek-target"].waitForExistence(timeout: 5))
    tapPlayer(app.buttons["选集"].firstMatch)
    Thread.sleep(forTimeInterval: 8)
    attachScreenshot(app: app, name: "Player reference thumbnail episode rail")
    print("Episode rail hierarchy: \(app.debugDescription)")
    let second = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "第 2 集")).firstMatch
    XCTAssertTrue(second.waitForExistence(timeout: 10))
    XCTAssertTrue(second.isHittable)
    tapPlayer(second)
    XCTAssertTrue(app.buttons["退出全屏"].firstMatch.waitForExistence(timeout: 15))
    XCTAssertFalse(app.staticTexts["player-paused-seek-target"].exists, "Changing media must clear previous seek intent")
    attachScreenshot(app: app, name: "Player reference selected second episode")
    tapPlayer(app.buttons["退出全屏"].firstMatch)
    XCUIDevice.shared.orientation = .portrait
  }

  @MainActor
  private func requireVideoImportFixtures() throws {
    #if !targetEnvironment(simulator)
    throw XCTSkip("Generated fixtures are simulator-only")
    #endif
    try XCTSkipUnless(ProcessInfo.processInfo.environment["ORVEX_VIDEO_IMPORT_FIXTURES"] == "1", "Requires isolated simulator fixtures")
  }

  @MainActor
  private func openLocalVideoPicker(_ app: XCUIApplication) {
    tap(app.buttons["导入视频"].firstMatch)
    tap(app.buttons["选择视频"])
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 30))
    let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "浏览"])).firstMatch
    if browse.exists { tap(browse) }
    let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "我的 iPhone", "我的iPhone", "On My iPad", "我的 iPad", "我的iPad"])).firstMatch
    if local.exists { tap(local) }
  }

  @MainActor
  private func verifyVideoImportFixture(_ name: String) throws {
    try requireVideoImportFixtures()
    let app = XCUIApplication()
    app.launch()
    openLocalVideoPicker(app)
    let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    XCTAssertTrue(file.waitForExistence(timeout: 15))
    attachScreenshot(app: app, name: "Import selectable \(name)")
    tap(file)
    let time = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{2}:[0-9]{2} / 02:00")).firstMatch
    XCTAssertTrue(time.waitForExistence(timeout: 30), "VLC must open the selected real video")
    let video = app.descendants(matching: .any).matching(identifier: "播放器播放").firstMatch
    if !time.exists { tap(video) }
    let toggle = video.buttons.matching(NSPredicate(format: "label IN %@", ["播放", "暂停"])).firstMatch
    tap(toggle)
    XCTAssertTrue(time.waitForExistence(timeout: 5))
    let before = mediaSeconds(time.label)
    attachScreenshot(app: app, name: "Imported frame \(name)")
    tap(toggle)
    Thread.sleep(forTimeInterval: 5)
    if !time.exists { tap(video) }
    tap(toggle)
    XCTAssertTrue(time.waitForExistence(timeout: 5))
    let after = mediaSeconds(time.label)
    XCTAssertGreaterThanOrEqual(after, before + 2, "Real VLC playback must advance")
    attachScreenshot(app: app, name: "Advanced frame \(name)")
    print("Video import \(name): \(before) -> \(after) seconds")
    tap(app.buttons["最小化播放器"])
    tap(app.descendants(matching: .any).matching(identifier: "tab-home").firstMatch)
    let hero = app.descendants(matching: .any).matching(identifier: "home-hero").firstMatch
    XCTAssertTrue(hero.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.waitForExistence(timeout: 10))
    attachScreenshot(app: app, name: "Imported home \(name)")
  }

  @MainActor
  func testNonVideoPickerProtectionAndCancellation() throws {
    try requireVideoImportFixtures()
    let app = XCUIApplication()
    app.launch()
    openLocalVideoPicker(app)
    for name in ["OrvexNotVideo", "OrvexSubtitle"] {
      let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
      if file.exists {
        tap(file)
        XCTAssertTrue(app.navigationBars.firstMatch.exists, "Non-video must remain unselected in the picker")
      }
    }
    attachScreenshot(app: app, name: "Non-video files rejected by video filter")
    let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "取消"])).firstMatch
    tap(cancel)
    XCTAssertTrue(app.buttons["选择视频"].waitForExistence(timeout: 5))
  }

  private func mediaSeconds(_ label: String) -> Int {
    let parts = label.components(separatedBy: " / ")[0].split(separator: ":")
    guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Int(parts[1]) else { return -1 }
    return minutes * 60 + seconds
  }

  @MainActor
  private func setReducedTransparency(app: XCUIApplication, enabled: Bool) {
    tap(app.descendants(matching: .any).matching(identifier: "tab-settings").firstMatch)
    let toggle = app.switches["减少透明效果"]
    for _ in 0..<6 {
      if toggle.isHittable { break }
      app.swipeUp()
    }
    XCTAssertTrue(toggle.isHittable)
    if (toggle.value as? String == "1") != enabled { tap(toggle) }
    XCTAssertEqual(toggle.value as? String, enabled ? "1" : "0")
    tap(app.descendants(matching: .any).matching(identifier: "tab-home").firstMatch)
  }

  @MainActor
  func testHomeP3HeroThumbnailVisibilityTransitions() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--home-p3-scroll"]
    app.launch()
    let hero = app.descendants(matching: .any).matching(identifier: "home-hero").firstMatch
    XCTAssertTrue(hero.waitForExistence(timeout: 20))
    let visible = hero.descendants(matching: .any).matching(identifier: "thumbnail-home-p2-memory-0-pending-visible").firstMatch
    XCTAssertTrue(visible.waitForExistence(timeout: 5), "Absolute hero thumbnail should have a measured visible frame")
    let hidden = hero.descendants(matching: .any).matching(identifier: "thumbnail-home-p2-memory-0-pending-hidden").firstMatch
    for _ in 0..<8 {
      if hidden.exists { break }
      app.swipeUp()
    }
    XCTAssertTrue(hidden.waitForExistence(timeout: 5), "Hero should stop requesting thumbnails outside viewport")
    for _ in 0..<8 {
      if visible.exists { break }
      app.swipeDown()
    }
    XCTAssertTrue(visible.waitForExistence(timeout: 5), "Hero should become visible again after scrolling back")
  }

  @MainActor
  private func attachScreenshot(app: XCUIApplication, name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    if name.hasPrefix("Player reference") {
      let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      screen.name = name + " full display"
      screen.lifetime = .keepAlways
      add(screen)
      print("Player screenshot app frame: \(app.frame)")
    }
  }

  @MainActor
  private func tapPlayer(_ element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 10))
    XCTAssertTrue(element.isHittable, "Player control must be physically reachable")
    element.tap()
  }

  @MainActor
  private func tap(_ element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 5), "Expected tappable UI element: \(element)")
    element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
  }
}
