import Defaults
import KeyboardShortcuts
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
  var panel: FloatingPanel<ContentView>!
  lazy var previewPopup = PreviewPopupPanel()
  private var previewShowWork: DispatchWorkItem?
  private var collectionAccess: CollectionAccessController?
  @MainActor private lazy var onboarding = OnboardingController()

  @MainActor func showOnboarding() {
    hidePreviewNow()
    panel.close()
    onboarding.show()
  }

  // Delay before the preview first appears on hover (seconds).
  private let previewHoverDelay: TimeInterval = 0.8

  // Show the hover preview for `item`, positioned just below the shelf. The first
  // appearance waits `previewHoverDelay`; once visible, moving between cards switches
  // content instantly.
  func showPreview(for item: HistoryItemDecorator) {
    guard panel.isPresented else { return }
    previewShowWork?.cancel()

    if previewPopup.isVisible {
      previewPopup.show(item: item, below: panel.frame)
      return
    }

    let work = DispatchWorkItem { [weak self] in
      guard let self, self.panel.isPresented else { return }
      self.previewPopup.show(item: item, below: self.panel.frame)
    }
    previewShowWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + previewHoverDelay, execute: work)
  }

  func hidePreviewSoon(for item: HistoryItemDecorator) {
    previewShowWork?.cancel()
    previewPopup.scheduleHide(forItemId: item.id)
  }

  func hidePreviewNow() {
    previewShowWork?.cancel()
    previewPopup.hideNow()
  }

  @objc
  private lazy var statusItem: NSStatusItem = {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.behavior = .removalAllowed
    statusItem.button?.action = #selector(performStatusItemClick)
    statusItem.button?.image = Defaults[.menuIcon].image
    statusItem.button?.imagePosition = .imageLeft
    statusItem.button?.target = self
    return statusItem
  }()

  private var isStatusItemDisabled: Bool {
    Defaults[.ignoreEvents] || Defaults[.enabledPasteboardTypes].isEmpty
  }

  private var statusItemVisibilityObserver: NSKeyValueObservation?

  private func terminateOtherRunningCopies() {
    guard let bundleID = Bundle.main.bundleIdentifier else { return }

    let myPID = ProcessInfo.processInfo.processIdentifier
    for other in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    where other.processIdentifier != myPID {
      other.forceTerminate()
    }
  }

  func applicationWillFinishLaunching(_ notification: Notification) { // swiftlint:disable:this function_body_length
    // A clipboard manager must be a single instance: multiple copies race on the
    // shared SwiftData store and can crash with a silent abort. Terminate any other
    // running copies (e.g. a launch-at-login build alongside an Xcode run) before we
    // touch the store below, so the newest instance owns it alone.
    if !RuntimeEnvironment.isTesting {
      terminateOtherRunningCopies()
    }

    guard !RuntimeEnvironment.skipsApplicationStartup else { return }

    // Bridge FloatingPanel via AppDelegate.
    AppState.shared.appDelegate = self

    Clipboard.shared.onNewCopy { History.shared.add($0) }
    Clipboard.shared.start()

    Task {
      for await _ in Defaults.updates(.clipboardCheckInterval, initial: false) {
        Clipboard.shared.restart()
      }
    }

    // macOS can remove a status item independently (for example via Command-drag).
    // Keep Clipio's checkbox aligned with the real AppKit visibility state so the
    // setting never claims the icon is shown when the system has removed it.
    statusItemVisibilityObserver = observe(\.statusItem.isVisible, options: .new) { _, change in
      if let newValue = change.newValue, Defaults[.showInStatusBar] != newValue {
        Defaults[.showInStatusBar] = newValue
      }
    }

    updateStatusItemAppearance()

    if RuntimeEnvironment.isUITesting {
      statusItem.isVisible = true
    } else {
      Task {
        for await value in Defaults.updates(.showInStatusBar) {
          statusItem.isVisible = value
        }
      }
    }

    Task { @MainActor in
      for await _ in Defaults.updates(.menuIcon, initial: false) {
        updateStatusItemAppearance()
      }
    }

    synchronizeMenuIconText()
    Task { @MainActor in
      for await _ in Defaults.updates(.showRecentCopyInMenuBar) {
        updateStatusItemAppearance()
      }
    }

    Task {
      for await _ in Defaults.updates(.ignoreEvents) {
        statusItem.button?.appearsDisabled = isStatusItemDisabled
      }
    }

    Task {
      for await _ in Defaults.updates(.enabledPasteboardTypes) {
        statusItem.button?.appearsDisabled = isStatusItemDisabled
      }
    }
  }

  func applicationDidFinishLaunching(_ aNotification: Notification) {
    guard !RuntimeEnvironment.skipsApplicationStartup else { return }

    SoftwareUpdater.shared.start()

    migrateUserDefaults()
    if Defaults[.migrations]["2026-11-09-collection-shortcuts"] != true {
      Popup.migrateLegacyDefaultShortcut()
      Defaults[.migrations]["2026-11-09-collection-shortcuts"] = true
    }
    disableUnusedGlobalHotkeys()

    Defaults.reset(.windowSize)
    Defaults.reset(.popupPosition)
    Defaults.reset(.windowPosition)
    // One-time rebrand away from the Maccy logo; leaves any other choice the user makes alone.
    if Defaults[.menuIcon] == .maccy {
      Defaults[.menuIcon] = .clipboard
    }
    panel = FloatingPanel(
      contentRect: NSRect(origin: .zero, size: Defaults[.windowSize]),
      identifier: Bundle.main.bundleIdentifier ?? "com.clipio.app",
      statusBarButton: statusItem.button,
      onClose: { AppState.shared.popup.reset() }
    ) {
      ContentView()
    }

    if !RuntimeEnvironment.isTesting || ProcessInfo.processInfo.environment["CLIPIO_UI_TEST_COLLECTION_ENTRY"] == "1" {
      collectionAccess = CollectionAccessController(store: AppState.shared.collection)
    }

    // Populate the shelf while Clipio is sitting quietly in the menu bar, rather
    // than making the first shortcut press pay for the SwiftData fetch and view setup.
    Task { @MainActor in
      try? await AppState.shared.history.load()
      if RuntimeEnvironment.isUITesting {
        let environment = ProcessInfo.processInfo.environment
        // Pins push the newest card off-screen; a realistic tail of older unpinned
        // cards leaves room to its right so it can actually be centered.
        let pinnedCount = Int(environment["CLIPIO_UI_TEST_PINNED_COUNT"] ?? "") ?? 0
        let fillerCount = pinnedCount > 0 ? 60 : 0
        for index in 0..<(fillerCount + pinnedCount) {
          let content = HistoryItemContent(
            type: NSPasteboard.PasteboardType.string.rawValue,
            value: "Fixture \(index)".data(using: .utf8)
          )
          let item = HistoryItem(contents: [content])
          item.title = item.generateTitle()
          let decorator = AppState.shared.history.add(item)
          if index >= fillerCount { AppState.shared.history.togglePin(decorator) }
        }
        for key in ["CLIPIO_UI_TEST_OLDER_ITEM", "CLIPIO_UI_TEST_NEWER_ITEM"] {
          if let fixture = environment[key] {
            let content = HistoryItemContent(
              type: NSPasteboard.PasteboardType.string.rawValue,
              value: fixture.data(using: .utf8)
            )
            let item = HistoryItem(contents: [content])
            item.title = item.generateTitle()
            AppState.shared.history.add(item)
          }
        }
      }
      if RuntimeEnvironment.isUITesting,
         ProcessInfo.processInfo.environment["CLIPIO_UI_TEST_COLLECTION_FIXTURE"] == "1" {
        let store = AppState.shared.collection
        store.perform {
          try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
          let fixture = store.directory.appendingPathComponent("collection-fixture.txt")
          try Data("Synthetic collection fixture".utf8).write(to: fixture)
          try store.addFile(fixture)
        }
      }
      panel.prewarm()
      if RuntimeEnvironment.isUITesting,
         CommandLine.arguments.contains("open-ui-testing-shelf") {
        panel.open(height: AppState.shared.popup.height, at: .statusItem)
      }
      onboarding.showIfNeeded()
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if onboarding.isVisible {
      onboarding.show()
      return true
    }
    panel.toggle(height: AppState.shared.popup.height)
    return true
  }

  func applicationWillTerminate(_ notification: Notification) {
    collectionAccess = nil
    if RuntimeEnvironment.isUITesting {
      try? FileManager.default.removeItem(at: AppState.shared.collection.directory)
    }
    if Defaults[.clearOnQuit] {
      AppState.shared.history.clear()
    }
  }

  private func migrateUserDefaults() {
    if Defaults[.migrations]["2024-07-01-version-2"] != true {
      // Start 2.x from scratch.
      Defaults.reset(.migrations)

      // Inverse hide* configuration keys.
      Defaults[.showFooter] = !UserDefaults.standard.bool(forKey: "hideFooter")
      Defaults[.showSearch] = !UserDefaults.standard.bool(forKey: "hideSearch")
      Defaults[.showTitle] = !UserDefaults.standard.bool(forKey: "hideTitle")
      UserDefaults.standard.removeObject(forKey: "hideFooter")
      UserDefaults.standard.removeObject(forKey: "hideSearch")
      UserDefaults.standard.removeObject(forKey: "hideTitle")

      Defaults[.migrations]["2024-07-01-version-2"] = true
    }

    // The following defaults are not used in Maccy 2.x
    // and should be removed in 3.x.
    // - LaunchAtLogin__hasMigrated
    // - avoidTakingFocus
    // - saratovSeparator
    // - maxMenuItemLength
    // - maxMenuItems
  }

  @objc
  private func performStatusItemClick() {
    if let event = NSApp.currentEvent {
      let modifierFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

      if modifierFlags.contains(.option) {
        Defaults[.ignoreEvents].toggle()

        if modifierFlags.contains(.shift) {
          Defaults[.ignoreOnlyNextEvent] = Defaults[.ignoreEvents]
        }

        return
      }
    }

    panel.toggle(height: AppState.shared.popup.height, at: .statusItem)
  }

  private func synchronizeMenuIconText() {
    _ = withObservationTracking {
      AppState.shared.menuIconText
    } onChange: {
      DispatchQueue.main.async {
        self.updateStatusItemAppearance()
        self.synchronizeMenuIconText()
      }
    }
  }

  private func updateStatusItemAppearance() {
    guard let button = statusItem.button else { return }

    button.setAccessibilityLabel("Clipio")
    let showRecentCopy = Defaults[.showRecentCopyInMenuBar]
    let menuIcon = Defaults[.menuIcon]

    if menuIcon == .scissors {
      // On recent macOS versions an image-only custom asset can occupy a status
      // item slot without drawing. A text glyph follows the reliable title path.
      button.image = nil
      button.title = showRecentCopy
        ? "✂︎ \(AppState.shared.menuIconText)"
        : "✂︎"
    } else {
      button.image = menuIcon.image
      button.title = showRecentCopy ? AppState.shared.menuIconText : ""
    }
    button.imagePosition = menuIcon.statusItemImagePosition
  }

  private func disableUnusedGlobalHotkeys() {
    let names: [KeyboardShortcuts.Name] = [.delete, .pin]
    KeyboardShortcuts.disable(names)

    NotificationCenter.default.addObserver(
      forName: Notification.Name("KeyboardShortcuts_shortcutByNameDidChange"),
      object: nil,
      queue: nil
    ) { notification in
      if let name = notification.userInfo?["name"] as? KeyboardShortcuts.Name, names.contains(name) {
        KeyboardShortcuts.disable(name)
      }
    }
  }
}
