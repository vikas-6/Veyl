import SwiftUI

struct AboutVeyl: View {
  var info: [String: Any] = Bundle.main.infoDictionary ?? [:]
  var body: some View {
    VStack(spacing: 0) {
      DialogIcon(image: NSApp.applicationIconImage)
      Text("Veyl").font(VeylLayout.dialogTitle).padding(.top, 12)
      Text(
        "Version \(info["CFBundleShortVersionString"] as? String ?? "") · Build \(info["CFBundleVersion"] as? String ?? "")"
      )
      .font(.body).foregroundStyle(.secondary).padding(.top, 6)
      Text(info["NSHumanReadableCopyright"] as? String ?? "© 2026 Vikas Kumar")
        .font(.caption).foregroundStyle(.secondary).lineSpacing(2).padding(.top, 16)
      Text("Open source · MIT License")
        .font(.caption).foregroundStyle(.secondary).padding(.top, 10)
    }
    .padding(.top, 36).padding(.bottom, 26)
    .dialogSurface().ignoresSafeArea()
  }
}
