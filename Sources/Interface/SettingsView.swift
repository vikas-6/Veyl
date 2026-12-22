import SwiftUI

struct SettingsView: View {
  @ObservedObject var guardian: Guardian
  @State private var editing = false
  @State private var removingPassword = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: VeylLayout.sectionSpacing) {
        PageHeader(title: "Settings", subtitle: "Choose how Veyl locks and unlocks your apps.")
        authentication
        locking
        NotificationPrivacy(apps: guardian.apps)
        startup
      }.padding(VeylLayout.inset).frame(maxWidth: 680, alignment: .leading).frame(
        maxWidth: .infinity)
    }.toggleStyle(.switch)
      .onAppear { guardian.refreshLogin() }
      .sheet(isPresented: $editing) { PasswordEditor(guardian: guardian) }
      .alert("Remove Veyl password?", isPresented: $removingPassword) {
        Button("Remove", role: .destructive) { guardian.changePassword(nil) }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text("Protected apps will still require Mac authentication.")
      }
  }

  private var authentication: some View {
    SettingsGroup(title: "Authentication") {
      SettingRow(
        title: "Veyl password",
        detail: guardian.hasPassword
          ? "Set. Stored as a salted hash in your Keychain."
          : "Optional PIN or password, separate from your Mac."
      ) {
        if guardian.saving { ProgressView().controlSize(.small) }
        if guardian.hasPassword && !guardian.passwordOnly {
          Button("Remove…") { removingPassword = true }.veylButton().disabled(guardian.saving)
        }
        Button(guardian.hasPassword ? "Change…" : "Set Password…") { editing = true }
          .veylButton().disabled(guardian.saving)
      }
      Divider()
      SettingRow(
        title: "Veyl password only",
        detail: guardian.hasPassword
          ? "Required for apps, settings and quitting. There is no Mac recovery in this mode. Changing this locks all apps."
          : "Set a Veyl PIN or password to enable this option."
      ) {
        Toggle(
          "Veyl password only",
          isOn: Binding(get: { guardian.passwordOnly }, set: guardian.setPasswordOnly)
        )
        .labelsHidden().disabled(!guardian.hasPassword || guardian.saving)
      }
      if !guardian.passwordOnly {
        Divider()
        SettingRow(
          title: "Apple Watch", detail: "Allow unlocking with a paired Apple Watch when available."
        ) {
          Toggle("Apple Watch", isOn: $guardian.watch).labelsHidden()
        }
      }
    }
  }

  private var locking: some View {
    SettingsGroup(title: "Automatic locking") {
      SettingRow(
        title: "Require authentication again",
        detail: "Windows hide immediately. Choose when to ask for authentication again."
      ) {
        Picker(
          "Require authentication again",
          selection: Binding(
            get: { guardian.grace },
            set: {
              guardian.grace = $0
              guardian.resetSessions()
            })
        ) {
          Text("Immediately").tag(0)
          ForEach([15, 30, 60, 300], id: \.self) {
            Text($0 < 60 ? "After \($0) seconds" : "After \($0 / 60) min").tag($0)
          }
        }.labelsHidden().frame(width: 160)
      }
      Divider()
      SettingRow(
        title: "Lock all when idle", detail: "Locks everything after no keyboard or pointer input."
      ) {
        Picker("Lock all when idle", selection: $guardian.idle) {
          Text("Off").tag(0)
          ForEach([1, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0 * 60) }
        }.labelsHidden().frame(width: 160)
      }
      Divider()
      SettingRow(
        title: "Sleep, screen lock and user switching",
        detail: "All protected apps lock automatically."
      ) {
        Text("Always").font(.callout).foregroundStyle(.secondary)
      }
    }
  }

  private var startup: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingsGroup(title: "Startup") {
        SettingRow(
          title: "Open at login",
          detail: guardian.loginNeedsApproval
            ? "Waiting for your approval in System Settings."
            : "Recommended, so protection is on after a restart."
        ) {
          if guardian.loginNeedsApproval {
            Button("Open Login Items") { guardian.openLoginItems() }.veylButton()
          }
          Toggle("Open at login", isOn: Binding(get: { guardian.login }, set: guardian.setLogin))
            .labelsHidden()
        }
      }
      Text(
        "Veyl hides apps after they activate, so content may appear briefly. Quitting Veyl stops protection."
      )
      .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
    }
  }
}
