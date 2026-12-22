import SwiftUI

/// macOS owns notification previews. Never show a success badge from a settings link:
/// opening the pane tells us nothing about what the user selected there.
struct NotificationPrivacy: View {
  let apps: [Entry]
  @State private var expanded = false
  @State private var showDirections = false

  static func protectedNames(_ apps: [Entry]) -> [String] {
    apps.filter { $0.enabled }.map { $0.name }.sorted {
      $0.localizedStandardCompare($1) == .orderedAscending
    }
  }

  var body: some View {
    SettingsGroup(title: "Notification privacy") {
      SettingRow(
        title: "Hide message previews",
        detail:
          "In System Settings → Notifications, select each app and set Show previews to Never. This also hides previews while the app is unlocked."
      ) {
        Button("Open Notifications…") {
          let pane = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!
          showDirections = !NSWorkspace.shared.open(pane)
        }.veylButton()
      }
      if showDirections {
        Text("Open the Apple menu → System Settings → Notifications.").font(.callout)
      }
      DisclosureGroup(
        "Protected apps (\(apps.lazy.filter { $0.enabled }.count))", isExpanded: $expanded
      ) {
        if expanded {
          let names = Self.protectedNames(apps)
          Text(names.isEmpty ? "Add an app to Veyl to see it here." : names.joined(separator: ", "))
            .font(.callout).foregroundStyle(.secondary).frame(
              maxWidth: .infinity, alignment: .leading)
          Text(
            "Veyl can’t check these settings. Apps that haven’t requested notifications may be missing from System Settings."
          )
          .font(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }
}
