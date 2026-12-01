import SwiftUI

private let starGold = Color(red: 1, green: 0.83, blue: 0.47)

/// Star folders as small tabs in the header: icon plus star count. Clicking one
/// swaps the shelf to that folder; clicking it again (or Esc) goes back.
/// They take no room on the shelf itself, so it always opens on the newest copy.
struct StarGroupTabsView: View {
  @Environment(AppState.self) private var appState

  var body: some View {
    let history = appState.history
    let active = history.isStarFoldingActive
    HStack(spacing: 0) {
      ForEach(history.starGroups, id: \.group) { entry in
        StarGroupTab(
          group: entry.group,
          count: entry.count,
          isOpen: active && history.expandedStarGroup == entry.group
        ) {
          history.expandStarGroup(history.expandedStarGroup == entry.group ? nil : entry.group)
        }
      }
    }
    // Search and the ⭐ filter already show every star flat; the tabs rest then.
    .disabled(!active)
    .opacity(active ? 1 : 0.45)
  }
}

private struct StarGroupTab: View {
  let group: StarGroup
  let count: Int
  let isOpen: Bool
  let onTap: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    // Plain like the clipboard and ⭐ icons beside it; only the open tab gets a fill.
    Button(action: onTap) {
      HStack(alignment: .firstTextBaseline, spacing: 3) {
        Image(systemName: group.symbol)
          .font(.system(size: 13.5, weight: .medium))
        Text("\(count)")
          .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
          .foregroundStyle(.secondary)
      }
      .foregroundStyle(.primary)
      .padding(.horizontal, 8)
      .frame(height: FloatingGlassStyle.toolbarControlSize)
      .background(
        shape.fill(isOpen ? starGold.opacity(0.45) : Color.primary.opacity(isHovered ? 0.07 : 0))
      )
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .animation(.easeOut(duration: 0.14), value: isHovered)
    .animation(.easeOut(duration: 0.14), value: isOpen)
    .help(isOpen ? Text("star_group_back") : Text(group.titleKey))
    .accessibilityIdentifier("star-group-\(group.rawValue)")
    .accessibilityLabel(Text(group.titleKey))
    .accessibilityValue(Text("\(count)"))
    .accessibilityAddTraits(isOpen ? .isSelected : [])
  }
}
