import SwiftUI
import WidgetKit

// The Widget: buttons that open the app at a workflow, behind the app lock,
// like the Shortcuts. It shows nothing from the Instance and never talks to
// it (ADR 0003); the app writes only the buttons and their labels to the App
// Group (HomeWidgetLaunch in the Runner target). Small: Scan paper. Medium:
// every button. Lock Screen (iOS 16+): Scan paper. Without buttons (signed
// out): Open app.

private let appGroup = "group.io.github.xxroxxerxx.paperlessAi"
private let contentKey = "homeWidget.content"
private let openAppLink = URL(string: "io.github.xxroxxerxx.paperlessai.widget://open")!

struct WidgetButton: Hashable {
  /// The action id, as `AppShortcut.type` in Dart; nil for "Open app".
  let id: String?
  let title: String
  let link: URL

  var symbol: String {
    switch id {
    case "scanPaper": return "doc.viewfinder"
    case "uploadFile": return "arrow.up.doc"
    case "searchDocuments": return "magnifyingglass"
    case "archiveChat": return "bubble.left.and.bubble.right"
    default: return "arrow.up.forward.app"
    }
  }
}

struct WidgetContent {
  let actions: [WidgetButton]
  let openApp: WidgetButton

  /// The button the small and Lock Screen Widgets show.
  var primary: WidgetButton {
    actions.first { $0.id == "scanPaper" } ?? actions.first ?? openApp
  }

  /// What the app last wrote; only "Open app" before it first did.
  static func load() -> WidgetContent {
    let fallback = WidgetContent(
      actions: [],
      openApp: WidgetButton(id: nil, title: WidgetStrings.openApp, link: openAppLink))
    guard
      let json = UserDefaults(suiteName: appGroup)?.string(forKey: contentKey),
      let data = json.data(using: .utf8),
      let stored = try? JSONDecoder().decode(StoredContent.self, from: data),
      let openApp = stored.openApp.button(id: nil)
    else { return fallback }
    return WidgetContent(
      actions: stored.actions.compactMap { $0.button(id: $0.id) },
      openApp: openApp)
  }
}

/// The JSON the app writes (`HomeWidgetContent.toJson` in Dart).
private struct StoredContent: Decodable {
  struct Button: Decodable {
    let id: String?
    let title: String
    let link: String

    func button(id: String?) -> WidgetButton? {
      guard let url = URL(string: link) else { return nil }
      return WidgetButton(id: id, title: title, link: url)
    }
  }

  let actions: [Button]
  let openApp: Button
}

struct QuickActionsEntry: TimelineEntry {
  let date: Date
  let content: WidgetContent
}

struct QuickActionsProvider: TimelineProvider {
  func placeholder(in context: Context) -> QuickActionsEntry {
    QuickActionsEntry(date: Date(), content: .load())
  }

  func getSnapshot(in context: Context, completion: @escaping (QuickActionsEntry) -> Void) {
    completion(QuickActionsEntry(date: Date(), content: .load()))
  }

  // Never on a timer: the app reloads the timeline when the buttons change.
  func getTimeline(in context: Context, completion: @escaping (Timeline<QuickActionsEntry>) -> Void) {
    completion(Timeline(entries: [QuickActionsEntry(date: Date(), content: .load())], policy: .never))
  }
}

@main
struct QuickActionsWidgetBundle: WidgetBundle {
  var body: some Widget {
    QuickActionsWidget()
  }
}

struct QuickActionsWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "QuickActionsWidget", provider: QuickActionsProvider()) { entry in
      QuickActionsView(content: entry.content)
    }
    .configurationDisplayName(Text(WidgetStrings.name))
    .description(Text(WidgetStrings.description))
    .supportedFamilies(Self.families)
  }

  private static var families: [WidgetFamily] {
    var families: [WidgetFamily] = [.systemSmall, .systemMedium]
    if #available(iOSApplicationExtension 16.0, *) {
      families.append(.accessoryCircular)
    }
    return families
  }
}

/// The app's Iris accent, light and dark: the Widget follows the system
/// theme.
private enum Palette {
  static let tile = Color(
    UIColor { $0.userInterfaceStyle == .dark
      ? UIColor(red: 0.24, green: 0.17, blue: 0.62, alpha: 1)
      : UIColor(red: 0.90, green: 0.87, blue: 1.00, alpha: 1) })
  static let onTile = Color(
    UIColor { $0.userInterfaceStyle == .dark
      ? UIColor(red: 0.90, green: 0.87, blue: 1.00, alpha: 1)
      : UIColor(red: 0.36, green: 0.25, blue: 0.95, alpha: 1) })
}

struct QuickActionsView: View {
  @Environment(\.widgetFamily) private var family
  let content: WidgetContent

  var body: some View {
    switch family {
    case .systemMedium:
      medium.widgetBackground(Color(UIColor.systemBackground))
    case .systemSmall:
      ButtonTile(button: content.primary, large: true)
        .padding(12)
        .widgetURL(content.primary.link)
        .widgetBackground(Color(UIColor.systemBackground))
    default:
      if #available(iOSApplicationExtension 16.0, *) {
        circular
      }
    }
  }

  private var medium: some View {
    let buttons = content.actions.isEmpty ? [content.openApp] : content.actions
    return HStack(spacing: 8) {
      ForEach(buttons, id: \.self) { button in
        Link(destination: button.link) {
          ButtonTile(button: button, large: buttons.count < 3)
        }
      }
    }
    .padding(12)
  }

  @available(iOSApplicationExtension 16.0, *)
  private var circular: some View {
    let button = content.primary
    return ZStack {
      AccessoryWidgetBackground()
      Image(systemName: button.symbol)
        .font(.system(size: 22, weight: .semibold))
        .widgetAccentable()
    }
    .accessibilityLabel(Text(button.title))
    .widgetURL(button.link)
    .widgetBackground(Color.clear)
  }
}

private struct ButtonTile: View {
  let button: WidgetButton
  let large: Bool

  var body: some View {
    VStack(spacing: 6) {
      Image(systemName: button.symbol)
        .font(.system(size: large ? 28 : 22, weight: .medium))
      Text(button.title)
        .font(.system(size: large ? 15 : 12, weight: .medium))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
    }
    .foregroundColor(Palette.onTile)
    .padding(6)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.tile)
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
  }
}

extension View {
  /// The Widget's background: iOS 17 asks for it as a container background.
  @ViewBuilder
  fileprivate func widgetBackground(_ color: Color) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      containerBackground(for: .widget) { color }
    } else {
      background(color)
    }
  }
}

/// The texts the system shows before the app first wrote the Widget's
/// labels: its name and description in the widget gallery and the "Open
/// app" button. In the device's language, as far as the app has it.
enum WidgetStrings {
  private static let table: [String: (name: String, description: String, openApp: String)] = [
    "en": ("Quick actions", "Scan, upload, search and chat with one tap.", "Open app"),
    "de": ("Schnellaktionen", "Scannen, hochladen, suchen und chatten mit einem Tipp.", "App öffnen"),
    "fr": ("Actions rapides", "Numérisez, envoyez, recherchez et discutez d’un geste.", "Ouvrir l’app"),
    "es": ("Acciones rápidas", "Escanea, sube, busca y chatea con un toque.", "Abrir la app"),
    "it": ("Azioni rapide", "Scansiona, carica, cerca e chatta con un tocco.", "Apri l’app"),
    "nl": ("Snelle acties", "Scan, upload, zoek en chat met één tik.", "App openen"),
    "pl": ("Szybkie akcje", "Skanuj, przesyłaj, szukaj i czatuj jednym dotknięciem.", "Otwórz aplikację"),
    "pt": ("Ações rápidas", "Digitalize, envie, pesquise e converse com um toque.", "Abrir o app"),
    "zh": ("快捷操作", "一键扫描、上传、搜索和聊天。", "打开应用"),
    "ja": ("クイックアクション", "ワンタップでスキャン、アップロード、検索、チャット。", "アプリを開く"),
  ]

  private static var current: (name: String, description: String, openApp: String) {
    for language in Locale.preferredLanguages {
      let code = String(language.prefix { $0 != "-" && $0 != "_" })
      // Traditional Chinese falls back to English, as in the app.
      if code == "zh", language.contains("Hant") || language.hasSuffix("TW")
        || language.hasSuffix("HK") || language.hasSuffix("MO")
      {
        continue
      }
      if let strings = table[code] { return strings }
    }
    return table["en"]!
  }

  static var name: String { current.name }
  static var description: String { current.description }
  static var openApp: String { current.openApp }
}
