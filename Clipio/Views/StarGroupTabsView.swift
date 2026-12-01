import SwiftUI

/// All, then one segment per type of star. Inline beside ⭐ while it is on, or
/// floating over the search field while the pointer rests on ⭐. Picking a type
/// opens the ⭐ view narrowed to it; ⭐ again (or Esc) returns to the newest copies.
/// Unselected types show icon + count; the selected one adds its name.
struct StarGroupTabsView: View {
  /// Floating over the search field from a hover on ⭐ (rather than inline in the ⭐ view).
  var floating = false
  var onPick: () -> Void = {}

  @Environment(AppState.self) private var appState

  private func pick(_ group: StarGroup?) {
    let history = appState.history
    if history.filter != .favorites { history.setFilter(.favorites) }
    history.setStarGroupFilter(group)
    onPick()
  }

  var body: some View {
    let history = appState.history
    let inStarView = history.filter == .favorites
    let selected = history.starGroupFilter
    HStack(spacing: 0) {
      StarSegment(
        id: "all", isSelected: inStarView && selected == nil,
        label: Text("star_all"), help: Text("star_all")
      ) {
        pick(nil)
      } content: {
        Text("star_all")
        Text("\(history.starCount)").foregroundStyle(.secondary)
      }

      ForEach(history.starGroups, id: \.group) { entry in
        let isSelected = inStarView && selected == entry.group
        StarSegment(
          id: entry.group.rawValue, isSelected: isSelected,
          label: Text(entry.group.titleKey), help: Text(entry.group.titleKey)
        ) {
          pick(entry.group)
        } content: {
          Image(systemName: entry.group.symbol).font(.system(size: 12, weight: .medium))
          if isSelected { Text(entry.group.titleKey) }
          Text("\(entry.count)").foregroundStyle(.secondary)
        }
      }
    }
    .padding(2)
    .background {
      let shape = Capsule(style: .continuous)
      if floating {
        shape.fill(.regularMaterial)
          .overlay(shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.8))
          .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
      } else {
        shape.fill(Color.primary.opacity(0.07))
      }
    }
    .animation(.easeOut(duration: 0.16), value: selected)
  }
}

private struct StarSegment<Content: View>: View {
  let id: String
  let isSelected: Bool
  let label: Text
  let help: Text
  let onTap: () -> Void
  @ViewBuilder let content: () -> Content

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    Button(action: onTap) {
      HStack(spacing: 4) { content() }
        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        .foregroundStyle(.primary)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 9)
        .frame(height: FloatingGlassStyle.toolbarControlSize - 4)
        .background {
          if isSelected {
            shape.fill(.background).shadow(color: .black.opacity(0.14), radius: 1.5, y: 0.5)
          } else if isHovered {
            shape.fill(Color.primary.opacity(0.06))
          }
        }
        .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .help(help)
    .accessibilityIdentifier("star-group-\(id)")
    .accessibilityLabel(label)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
