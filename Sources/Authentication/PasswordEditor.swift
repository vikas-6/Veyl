import SwiftUI

struct PasswordEditor: View {
  @ObservedObject var guardian: Guardian
  @Environment(\.dismiss) var dismiss
  @State private var password = ""
  @State private var confirmation = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label(
        guardian.hasPassword ? "Change Veyl Password" : "Set Veyl Password", systemImage: "key.fill"
      ).font(VeylLayout.dialogTitle)
      Text(
        "Use a PIN of 4 or more digits, or a password of at least 8 characters. A longer password is stronger."
      ).foregroundStyle(.secondary)
      SecureField("New PIN or password", text: $password).passwordField()
      SecureField("Confirm PIN or password", text: $confirmation).passwordField()
      Group {
        if !password.isEmpty && !AppPassword.valid(password) {
          Text("Enter at least 4 digits or 8 characters.").foregroundStyle(.secondary)
        } else if !confirmation.isEmpty && confirmation != password {
          Text("Passwords don’t match.").foregroundStyle(.secondary)
        } else {
          Text(" ")
        }
      }.font(.callout).frame(height: 16)
      HStack(spacing: 10) {
        Spacer()
        Button("Cancel") { dismiss() }.veylButton(dialog: true).keyboardShortcut(.cancelAction)
        Button("Continue") {
          let newValue = password
          dismiss()
          guardian.changePassword(newValue)
        }.veylButton(primary: true, dialog: true).keyboardShortcut(.defaultAction).disabled(
          !AppPassword.valid(password) || password != confirmation)
      }
    }.padding(VeylLayout.inset).frame(width: 352).background { VeylBackdrop() }.environment(
      \.colorScheme, .dark
    ).tint(.white)
  }
}
