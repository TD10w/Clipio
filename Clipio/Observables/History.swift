// swiftlint:disable file_length
import AppKit.NSRunningApplication
import Defaults
import Foundation
import Logging
import Observation
import Sauce
import Settings
import SwiftData

enum ClipboardFilter: String { case all, favorites }

@Observable
class History: ItemsContainer { // swiftlint:disable:this type_body_length
  static let shared = History()
  let logger: Logger

  // Any reorder here shifts card frames without a real mouse move, which leaves
  // AppKit's hover tracking pointed at the wrong card. Resync it whenever the
  // displayed order actually changes (see FloatingPanel.resyncHoverAfterLayoutChange).
  var items: [HistoryItemDecorator] = [] {
    didSet {
      guard oldValue != items else { return }
      AppState.shared.appDelegate?.panel.resyncHoverAfterLayoutChange()
    }
  }

  private(set) var filter: ClipboardFilter = .all

  /// The star folder currently opened on the shelf; nil shows the folded folders.
  private(set) var expandedStarGroup: StarGroup?

  /// Stars fold into type folders only in the everyday view: all items, no search.
  var isStarFoldingActive: Bool { filter == .all && searchQuery.isEmpty }

  /// Non-empty folders with their star counts, in a fixed order.
  var starGroups: [(group: StarGroup, count: Int)] {
    let pins = pinnedItems
    return StarGroup.allCases.compactMap { group in
      let count = pins.filter { $0.starGroup == group }.count
      return count > 0 ? (group, count) : nil
    }
  }

  @MainActor
  func expandStarGroup(_ group: StarGroup?) {
    guard expandedStarGroup != group else { return }
    expandedStarGroup = group
    refreshFilteredItems(scrollToSelection: false)
    if self === AppState.shared.history {
      AppState.shared.appDelegate?.hidePreviewNow()
      AppState.shared.navigator.select(item: defaultSelection)
    }
  }

  /// What the shelf highlights when it (re)shows its default view.
  var defaultSelection: HistoryItemDecorator? {
    if filter == .favorites { return pinnedItems.first }
    if let group = expandedStarGroup, isStarFoldingActive {
      return pinnedItems.first { $0.starGroup == group }
    }
    return unpinnedItems.first ?? firstVisibleItem
  }

  /// Hides folded stars (or, inside an open folder, everything else) via
  /// `isVisible`, which keyboard navigation and the shelf already respect.
  private func applyStarFolding() {
    if isStarFoldingActive, let group = expandedStarGroup,
       !items.contains(where: { $0.isPinned && $0.starGroup == group }) {
      expandedStarGroup = nil  // the open folder emptied out
    }
    for item in items {
      let visible: Bool
      if !isStarFoldingActive {
        visible = true
      } else if let group = expandedStarGroup {
        visible = item.isPinned && item.starGroup == group
      } else {
        visible = item.isUnpinned
      }
      if item.isVisible != visible { item.isVisible = visible }
    }
  }
  @ObservationIgnored private var resetSearchOnOpening = false

  @MainActor
  func toggleFilter() { setFilter(filter == .all ? .favorites : .all) }

  @MainActor
  func setFilter(_ value: ClipboardFilter) {
    filter = value
    Defaults[.clipboardFilter] = value.rawValue
    resetSearchOnOpening = false
    refreshFilteredItems()
    if self === AppState.shared.history {
      AppState.shared.appDelegate?.hidePreviewNow()
      AppState.shared.navigator.select(item: defaultSelection)
    }
  }

  func prepareForOpening() {
    expandedStarGroup = nil
    filter = ClipboardFilter(rawValue: Defaults[.clipboardFilter]) ?? .all
    if resetSearchOnOpening {
      searchQuery = ""
      resetSearchOnOpening = false
    }
    refreshFilteredItems()
    if self === AppState.shared.history {
      AppState.shared.navigator.select(item: defaultSelection)
    }
  }

  @discardableResult
  @MainActor
  func setFavoriteName(_ item: HistoryItemDecorator, name: String) -> Bool {
    guard item.isPinned else { return false }
    let old = item.item.favoriteName
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    item.item.favoriteName = trimmed.isEmpty ? nil : trimmed
    do { try Storage.shared.context.save() }
    catch { item.item.favoriteName = old; return false }
    item.title = item.item.favoriteName ?? item.item.title
    refreshFilteredItems()
    return true
  }

  private func refreshFilteredItems(scrollToSelection: Bool = true) {
    let scope = filter == .favorites ? all.filter(\.isPinned) : all
    updateItems(search.search(string: searchQuery, within: scope))
    if self === AppState.shared.history {
      let visible = Set(visibleItems.map(\.id))
      let navigator = AppState.shared.navigator
      if navigator.selection.items.contains(where: { !visible.contains($0.id) }) {
        if scrollToSelection {
          navigator.select(item: defaultSelection)
        } else {
          navigator.selectWithoutScrolling(item: defaultSelection)
        }
      }
    }
  }

  var pinnedItems: [HistoryItemDecorator] { items.filter(\.isPinned) }
  var unpinnedItems: [HistoryItemDecorator] { items.filter(\.isUnpinned) }

  var searchQuery: String = "" {
    didSet {
      // Searching looks across everything, so it leaves any open star folder.
      if !searchQuery.isEmpty { expandedStarGroup = nil }
      throttler.throttle { [self] in
        refreshFilteredItems()

        if searchQuery.isEmpty {
          AppState.shared.navigator.select(item: defaultSelection)
        } else {
          AppState.shared.navigator.highlightFirst()
        }

        AppState.shared.popup.needsResize = true
      }
    }
  }

  var pressedShortcutItem: HistoryItemDecorator? {
    guard let event = NSApp.currentEvent else {
      return nil
    }

    let modifierFlags = event.modifierFlags
      .intersection(.deviceIndependentFlagsMask)
      .subtracting(.capsLock)

    guard HistoryItemAction(modifierFlags) != .unknown else {
      return nil
    }

    let key = Sauce.shared.key(for: Int(event.keyCode))
    return items.first { $0.shortcuts.contains(where: { $0.key == key }) }
  }

  private let search = Search()
  private let sorter = Sorter()
  private let throttler = Throttler(minimumDelay: 0.2)

  @ObservationIgnored
  private var sessionLog: [Int: HistoryItem] = [:]

  // The distinction between `all` and `items` is the following:
  // - `all` stores all history items, even the ones that are currently hidden by a search
  // - `items` stores only visible history items, updated during a search
  @ObservationIgnored
  var all: [HistoryItemDecorator] = []

  init(logger: Logger = Logger(label: "com.clipio.app")) {
    self.logger = logger

    Task {
      for await _ in Defaults.updates(.pasteByDefault, initial: false) {
        updateShortcuts()
      }
    }

    Task {
      for await _ in Defaults.updates(.sortBy, initial: false) {
        try? await load()
      }
    }

    Task {
      for await _ in Defaults.updates(.pinTo, initial: false) {
        try? await load()
      }
    }

    Task {
      for await _ in Defaults.updates(.showSpecialSymbols, initial: false) {
        for item in items {
          await updateTitle(item: item, title: item.item.generateTitle())
        }
      }
    }

    Task {
      for await _ in Defaults.updates(.imageMaxHeight, initial: false) {
        for item in items {
          await item.cleanupImages()
        }
      }
    }
  }

  @MainActor
  func load() async throws {
    let descriptor = FetchDescriptor<HistoryItem>()
    let results = try Storage.shared.context.fetch(descriptor)
    all = sorter.sort(results).map { HistoryItemDecorator($0) }
    refreshFilteredItems()

    limitHistorySize(to: Defaults[.size])

    updateShortcuts()
    // Ensure that panel size is proper *after* loading all items.
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  private func limitHistorySize(to maxSize: Int) {
    let unpinned = all.filter(\.isUnpinned)
    if unpinned.count >= maxSize {
      unpinned[maxSize...].forEach(delete)
    }
  }

  @MainActor
  func insertIntoStorage(_ item: HistoryItem) throws {
    logger.info("Inserting clipboard item")
    Storage.shared.context.insert(item)
    Storage.shared.context.processPendingChanges()
    try? Storage.shared.context.save()
  }

  @discardableResult
  @MainActor
  func add(_ item: HistoryItem) -> HistoryItemDecorator {
    if !item.fromMaccy {
      Defaults[.clipboardFilter] = ClipboardFilter.all.rawValue
      resetSearchOnOpening = true
    }
    if #available(macOS 15.0, *) {
      try? insertIntoStorage(item)
    } else {
      // On macOS 14 the history item needs to be inserted into storage directly after creating it.
      // It was already inserted after creation in Clipboard.swift
    }

    var removedItemIndex: Int?
    if let existingHistoryItem = findSimilarItem(item) {
      if isModified(item) == nil {
        item.contents = existingHistoryItem.contents
      }
      item.firstCopiedAt = existingHistoryItem.firstCopiedAt
      item.numberOfCopies += existingHistoryItem.numberOfCopies
      item.pin = existingHistoryItem.pin
      item.title = existingHistoryItem.title
      item.favoriteName = existingHistoryItem.favoriteName
      if !item.fromMaccy {
        item.application = existingHistoryItem.application
      }
      logger.info("Removing duplicate clipboard item")
      Storage.shared.context.delete(existingHistoryItem)
      removedItemIndex = all.firstIndex(where: { $0.item == existingHistoryItem })
      if let removedItemIndex {
        all.remove(at: removedItemIndex)
      }
    } else {
      Task {
        Notifier.play(sound: .write)
      }
    }

    // Remove exceeding items. Do this after the item is added to avoid removing something
    // if a duplicate was found as then the size already stayed the same.
    limitHistorySize(to: Defaults[.size] - 1)

    sessionLog[Clipboard.shared.changeCount] = item

    var itemDecorator: HistoryItemDecorator
    if let pin = item.pin {
      itemDecorator = HistoryItemDecorator(item, shortcuts: KeyShortcut.create(character: pin))
      // Keep pins in the same place.
      if let removedItemIndex {
        all.insert(itemDecorator, at: removedItemIndex)
      }
    } else {
      itemDecorator = HistoryItemDecorator(item)

      let sortedItems = sorter.sort(all.map(\.item) + [item])
      if let index = sortedItems.firstIndex(of: item) {
        all.insert(itemDecorator, at: index)
      }

      refreshFilteredItems()
      updateUnpinnedShortcuts()
      AppState.shared.popup.needsResize = true
      // A full horizontal shelf keeps its current scroll offset when the oldest
      // card is replaced. Reveal the newly copied card so collection does not
      // appear to stop at the history-size limit.
      if items.contains(itemDecorator) { AppState.shared.navigator.scrollTarget = itemDecorator.id }
    }

    refreshFilteredItems()
    return itemDecorator
  }

  @MainActor
  private func withLogging(_ msg: String, _ block: () throws -> Void) rethrows {
    func dataCounts() -> String {
      let historyItemCount = try? Storage.shared.context.fetchCount(FetchDescriptor<HistoryItem>())
      let historyContentCount = try? Storage.shared.context.fetchCount(FetchDescriptor<HistoryItemContent>())
      return "HistoryItem=\(historyItemCount ?? 0) HistoryItemContent=\(historyContentCount ?? 0)"
    }

    logger.info("\(msg) Before: \(dataCounts())")
    try? block()
    logger.info("\(msg) After: \(dataCounts())")
  }

  @MainActor
  func clear() {
    withLogging("Clearing history") {
      all.forEach { item in
        if item.isUnpinned {
          cleanup(item)
        }
      }
      all.removeAll(where: \.isUnpinned)
      sessionLog.removeValues { $0.pin == nil }
      refreshFilteredItems()

      try? Storage.shared.context.transaction {
        try? Storage.shared.context.delete(
          model: HistoryItem.self,
          where: #Predicate { $0.pin == nil }
        )
        try? Storage.shared.context.delete(
          model: HistoryItemContent.self,
          where: #Predicate { $0.item?.pin == nil }
        )
      }
      Storage.shared.context.processPendingChanges()
      try? Storage.shared.context.save()
    }

    Clipboard.shared.clear()
    AppState.shared.popup.close()
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  func clearAll() {
    withLogging("Clearing all history") {
      all.forEach { item in
        cleanup(item)
      }
      all.removeAll()
      sessionLog.removeAll()
      refreshFilteredItems()

      try? Storage.shared.context.delete(model: HistoryItem.self)
      Storage.shared.context.processPendingChanges()
      try? Storage.shared.context.save()
    }

    Clipboard.shared.clear()
    AppState.shared.popup.close()
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  func delete(_ item: HistoryItemDecorator?) {
    guard let item else { return }

    cleanup(item)
    withLogging("Removing history item") {
      Storage.shared.context.delete(item.item)
      Storage.shared.context.processPendingChanges()
      try? Storage.shared.context.save()
    }

    all.removeAll { $0 == item }
    items.removeAll { $0 == item }
    sessionLog.removeValues { $0 == item.item }

    updateUnpinnedShortcuts()
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  private func cleanup(_ item: HistoryItemDecorator) {
    item.cleanupImages()
  }

  private func currentModifierFlags() -> NSEvent.ModifierFlags {
    return NSApp.currentEvent?.modifierFlags
      .intersection(.deviceIndependentFlagsMask)
      .subtracting([.capsLock, .numericPad, .function]) ?? []
  }

  /// Post ⌘V only once the shelf is gone and focus is back in the app the user was in.
  @MainActor
  private static func pasteAfterShelfCloses() {
    if let panel = AppState.shared.appDelegate?.panel {
      panel.performAfterClose { Clipboard.shared.paste() }
    } else {
      Clipboard.shared.paste()
    }
  }

  @MainActor
  func select(_ item: HistoryItemDecorator?) {
    guard let item else {
      return
    }

    let modifierFlags = currentModifierFlags()

    if modifierFlags.isEmpty {
      AppState.shared.popup.close()
      Clipboard.shared.copy(item.item, removeFormatting: Defaults[.removeFormattingByDefault])
      if Defaults[.pasteByDefault] {
        Self.pasteAfterShelfCloses()
      }
    } else {
      switch HistoryItemAction(modifierFlags) {
      case .copy:
        AppState.shared.popup.close()
        Clipboard.shared.copy(item.item)
      case .paste:
        AppState.shared.popup.close()
        Clipboard.shared.copy(item.item)
        Self.pasteAfterShelfCloses()
      case .pasteWithoutFormatting:
        AppState.shared.popup.close()
        Clipboard.shared.copy(item.item, removeFormatting: true)
        Self.pasteAfterShelfCloses()
      case .unknown:
        return
      }
    }

    Task {
      searchQuery = ""
    }
  }

  @MainActor
  func togglePin(_ item: HistoryItemDecorator?) {
    guard let item else { return }

    item.togglePin()

    let sortedItems = sorter.sort(all.map(\.item))
    if let currentIndex = all.firstIndex(of: item),
       let newIndex = sortedItems.firstIndex(of: item.item) {
      all.remove(at: currentIndex)
      all.insert(item, at: newIndex)
    }

    // Star changes reorder cards, but must not move the viewport to follow them.
    refreshFilteredItems(scrollToSelection: false)
    updateUnpinnedShortcuts()
    if filter == .favorites, item.isUnpinned, self === AppState.shared.history {
      AppState.shared.navigator.selectWithoutScrolling(item: items.first)
    }
  }

  @MainActor
  private func findSimilarItem(_ item: HistoryItem) -> HistoryItem? {
    let descriptor = FetchDescriptor<HistoryItem>()
    if let all = try? Storage.shared.context.fetch(descriptor) {
      let duplicates = all.filter({ $0 == item || $0.supersedes(item) })
      if duplicates.count > 1 {
        return duplicates.first(where: { $0 != item })
      } else {
        return isModified(item)
      }
    }

    return item
  }

  private func isModified(_ item: HistoryItem) -> HistoryItem? {
    if let modified = item.modified, sessionLog.keys.contains(modified) {
      return sessionLog[modified]
    }

    return nil
  }

  private func updateItems(_ newItems: [Search.SearchResult]) {
    items = newItems.map { result in
      let item = result.object
      item.highlight(searchQuery, result.ranges)

      return item
    }

    applyStarFolding()
    updateUnpinnedShortcuts()
  }

  private func updateShortcuts() {
    for item in pinnedItems {
      if let pin = item.item.pin {
        item.shortcuts = KeyShortcut.create(character: pin)
      }
      item.numericShortcut = nil
    }
    updateUnpinnedShortcuts()
  }

  private func updateUnpinnedShortcuts() {
    for item in pinnedItems {
      item.numericShortcut = nil
    }

    let visibleUnpinned = unpinnedItems.filter(\.isVisible)
    for item in visibleUnpinned {
      item.shortcuts = []
      item.numericShortcut = nil
    }

    var index = 1
    for item in visibleUnpinned.prefix(9) {
      item.shortcuts = KeyShortcut.create(character: String(index))
      item.numericShortcut = index
      index += 1
    }
  }

  @MainActor
  private func updateTitle(item: HistoryItemDecorator, title: String) {
    item.title = title
    item.item.title = title
  }
}
