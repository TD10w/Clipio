import SwiftUI

private let starGold = Color(red: 1, green: 0.83, blue: 0.47)

/// A folded star folder on the shelf: a small deck of cards with the type's
/// icon, name and star count. Clicking it opens that folder.
struct StarGroupCardView: View {
  let group: StarGroup
  let count: Int
  let onOpen: () -> Void

  @State private var isHovered = false

  private static let peek: CGFloat = 10
  private var radius: CGFloat { CardItemView.cardRadius }

  var body: some View {
    let width = CardItemView.cardWidth
    let height = CardItemView.cardHeight

    ZStack(alignment: .bottom) {
      // Two sheets peeking above the front card read as "a stack of items".
      sheet.frame(width: width - 28, height: height - Self.peek)
        .offset(y: -Self.peek).opacity(0.45)
      sheet.frame(width: width - 14, height: height - Self.peek)
        .offset(y: -Self.peek / 2).opacity(0.7)

      VStack(alignment: .leading, spacing: 0) {
        Image(systemName: group.symbol)
          .font(.system(size: 22, weight: .medium))
          .foregroundStyle(.primary.opacity(0.85))
        Spacer(minLength: 0)
        Text(group.titleKey)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)
        HStack(spacing: 3) {
          Image(systemName: "star.fill").font(.system(size: 9, weight: .semibold))
          Text("\(count)").font(.system(size: FloatingGlassStyle.metadataFontSize, weight: .semibold))
        }
        .foregroundStyle(starGold)
        .padding(.top, 2)
      }
      .padding(14)
      .frame(width: width, height: height - Self.peek, alignment: .topLeading)
      .modifier(FloatingGlassCardBackground(isHovered: isHovered))
    }
    .frame(width: width, height: height, alignment: .bottom)
    .contentShape(Rectangle())
    .onHover { isHovered = $0 }
    .onTapGesture(perform: onOpen)
    .animation(.easeOut(duration: 0.16), value: isHovered)
    .help(Text(group.titleKey))
    .accessibilityElement(children: .ignore)
    .accessibilityIdentifier("star-group-\(group.rawValue)")
    .accessibilityLabel(Text(group.titleKey))
    .accessibilityValue(Text("\(count)"))
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { onOpen() }
  }

  private var sheet: some View {
    RoundedRectangle(cornerRadius: radius, style: .continuous)
      .fill(.regularMaterial)
      .overlay(
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
      )
  }
}

/// Leads an opened star folder; clicking it (or pressing Esc) folds it back.
struct StarGroupBackCardView: View {
  let group: StarGroup
  let onClose: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: CardItemView.cardRadius, style: .continuous)
    VStack(spacing: 8) {
      Image(systemName: "chevron.left")
        .font(.system(size: 16, weight: .semibold))
      Image(systemName: group.symbol)
        .font(.system(size: 15, weight: .medium))
      Text(group.titleKey)
        .font(.system(size: 11.5, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .foregroundStyle(.primary)
    .padding(.horizontal, 6)
    .frame(width: 76, height: CardItemView.cardHeight)
    .background(.regularMaterial, in: shape)
    .overlay(shape.fill(starGold.opacity(isHovered ? 0.24 : 0.14)).allowsHitTesting(false))
    .overlay(shape.strokeBorder(starGold.opacity(0.5), lineWidth: 1))
    .contentShape(shape)
    .onHover { isHovered = $0 }
    .onTapGesture(perform: onClose)
    .animation(.easeOut(duration: 0.16), value: isHovered)
    .help(Text("star_group_back"))
    .accessibilityElement(children: .ignore)
    .accessibilityIdentifier("star-group-back")
    .accessibilityLabel(Text("star_group_back"))
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { onClose() }
  }
}
