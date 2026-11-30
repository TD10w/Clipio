import AppKit
import SwiftHEXColors
import SwiftUI
import UniformTypeIdentifiers

/// Automatic folders for starred clipboard items, derived from content alone
/// (no stored tags), so existing favorites sort themselves with no migration.
enum StarGroup: String, CaseIterable, Identifiable {
  case media, link, text, color, file

  var id: String { rawValue }

  var symbol: String {
    switch self {
    case .media: return "photo.on.rectangle"
    case .link: return "link"
    case .text: return "text.alignleft"
    case .color: return "paintpalette"
    case .file: return "doc"
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .media: return "star_group_media"
    case .link: return "star_group_links"
    case .text: return "star_group_text"
    case .color: return "star_group_colors"
    case .file: return "star_group_files"
    }
  }

  static func classify(_ item: HistoryItem, text: String) -> StarGroup {
    if item.hasImage { return .media }

    let files = item.fileURLs
    if !files.isEmpty {
      let allMedia = files.allSatisfy { url in
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .audiovisualContent)
      }
      return allMedia ? .media : .file
    }

    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if NSColor(hexString: trimmed) != nil { return .color }
    if isLink(trimmed) { return .link }
    return .text
  }

  /// A single web address, nothing else around it.
  static func isLink(_ string: String) -> Bool {
    guard !string.isEmpty, string.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
      return false
    }
    if string.lowercased().hasPrefix("www."), string.count > 4 { return true }
    guard let url = URL(string: string), let scheme = url.scheme?.lowercased() else { return false }
    return ["http", "https"].contains(scheme) && !(url.host ?? "").isEmpty
  }
}
