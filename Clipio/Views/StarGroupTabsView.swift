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
    HStack(spacing: 6) {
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
    Button(action: onTap) {
      HStack(spacing: 4) {
        Image(systemName: group.symbol)
          .font(.system(size: 11.5, weight: .medium))
        Text("\(count)")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(isOpen ? Color.primary : starGold)
      }
      .padding(.horizontal, 9)
      .frame(height: FloatingGlassStyle.toolbarControlSize)
      .background(.regularMaterial, in: shape)
      .overlay(shape.fill(starGold.opacity(isOpen ? 0.4 : (isHovered ? 0.14 : 0))).allowsHitTesting(false))
      .overlay(shape.strokeBorder(isOpen ? starGold.opacity(0.8) : Color.primary.opacity(0.12), lineWidth: isOpen ? 1 : 0.8))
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
