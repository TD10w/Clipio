import Defaults
import KeyboardShortcuts
import SwiftUI

struct ListHeaderView: View {
  @FocusState.Binding var searchFocused: Bool
  @Binding var searchQuery: String

  @Environment(AppState.self) private var appState
  @Environment(\.scenePhase) private var scenePhase

  @Default(.showTitle) private var showTitle
  @State private var starHover = false
  @State private var starHoverTask: Task<Void, Never>?

  /// Fades in place and grows slightly out of ⭐, like a native popover,
  /// instead of sliding sideways across the header.
  static let starTypesTransition: AnyTransition = .opacity.combined(with: .scale(scale: 0.94, anchor: .leading))

  private var showsFloatingStarTypes: Bool {
    starHover && appState.history.filter == .all && appState.history.starCount > 0
  }

  /// Opens after a short rest so passing over ⭐ doesn't flash the row, and closes
  /// after a short grace so the pointer can travel from ⭐ onto the row.
  private func setStarHover(_ hovering: Bool) {
    starHoverTask?.cancel()
    starHoverTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(hovering ? 200 : 180))
      guard !Task.isCancelled else { return }
      withAnimation(hovering ? .easeOut(duration: 0.14) : .easeIn(duration: 0.1)) { starHover = hovering }
    }
  }

  var body: some View {
    HStack(spacing: 12) {
      if showTitle {
        Text("Clipio")
          .font(.system(size: FloatingGlassStyle.wordmarkFontSize, weight: .semibold))
          .foregroundStyle(.primary.opacity(0.92))
          .padding(.leading, 2)
      }

      Button {
        appState.switchShelf(to: appState.shelfMode.other)
      } label: {
        Image(systemName: appState.shelfMode.symbol)
          .font(.system(size: 13, weight: .medium))
          .frame(width: FloatingGlassStyle.toolbarControlSize, height: FloatingGlassStyle.toolbarControlSize)
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("switch-shelf")
      .accessibilityLabel(Text(appState.shelfMode == .clipboard ? "collection_switch_to_collection" : "collection_switch_to_clipboard"))
      .help(Text("collection_switch_hint"))

      if appState.shelfMode == .clipboard {
        Button {
          appState.history.toggleFilter()
        } label: {
          Image(systemName: appState.history.filter == .favorites ? "star.fill" : "star")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(appState.history.filter == .favorites ? Color(red: 1, green: 0.83, blue: 0.47) : .primary)
            .frame(width: FloatingGlassStyle.toolbarControlSize, height: FloatingGlassStyle.toolbarControlSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(appState.history.filter == .favorites ? "star_show_all" : "star_show_favorites"))
        .accessibilityLabel(Text(appState.history.filter == .favorites ? "star_show_all" : "star_show_favorites"))
        .accessibilityValue(Text(appState.history.filter == .favorites ? "star_favorites" : "star_all"))
        .accessibilityIdentifier("clipboard-filter")
        .onHover { setStarHover($0) }
        // Resting on ⭐ floats the star types over the search field, so any type
        // is one click away without the header changing width.
        .overlay(alignment: .leading) {
          if showsFloatingStarTypes {
            StarGroupTabsView(floating: true) { starHover = false }
              .fixedSize()
              .offset(x: FloatingGlassStyle.toolbarControlSize + 4)
              .onHover { setStarHover($0) }
              .transition(Self.starTypesTransition)
          }
        }
        .zIndex(1)

        if appState.history.filter == .favorites, appState.history.starCount > 0 {
          StarGroupTabsView()
            .padding(.leading, -4)
            .transition(Self.starTypesTransition)
        }
      }

      SearchFieldView(placeholder: "search_placeholder", query: $searchQuery)
        .id(appState.shelfMode)
        .focused($searchFocused)
        .frame(maxWidth: .infinity)
        .onChange(of: scenePhase) {
          if scenePhase == .background && !searchQuery.isEmpty {
            searchQuery = ""
          }
        }
        // Only reliable way to disable the cursor. allowsHitTesting() does not work
        .offset(y: appState.searchVisible ? 0 : -Popup.itemHeight)
    }
    .animation(.easeOut(duration: 0.14), value: appState.history.filter)
    .onChange(of: appState.shelfExpanded) {
      starHoverTask?.cancel()
      starHover = false
    }
  }
}
