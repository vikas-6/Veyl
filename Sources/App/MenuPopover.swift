import SwiftUI

struct MenuPopover: View {
  @ObservedObject var guardian: Guardian
  let menu: NSMenu
  let close: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var hover: Int?

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
        Text("Veyl").font(.system(size: 16, weight: .semibold))
        Spacer()
      }.padding(.horizontal, 8).padding(.vertical, 6)
      Divider().padding(.vertical, 6)
      HStack {
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 6) {
            StatusDot(on: guardian.count > 0)
            Text(
              guardian.paused
                ? "Protection paused"
                : guardian.count == 0 ? "Protection ready" : "Protection active"
            )
            .font(.system(size: 13, weight: .medium))
          }
          Text(
            guardian.paused
              ? "Resume to lock your apps"
              : "\(guardian.count) protected app" + (guardian.count == 1 ? "" : "s")
          )
          .font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Toggle(
          "Protection",
          isOn: Binding(
            get: { !guardian.paused },
            set: { enabled in
              close()
              guardian.setProtection(enabled)
            })
        ).labelsHidden().toggleStyle(.switch).controlSize(.small)
          .disabled(!guardian.paused && guardian.count == 0)
      }.padding(10)
      ForEach(1..<menu.items.count, id: \.self) { index in
        let entry = menu.items[index]
        if entry.isSeparatorItem {
          Divider().padding(.vertical, 6)
        } else {
          Button {
            close()
            menu.performActionForItem(at: index)
          } label: {
            HStack(spacing: 10) {
              if let image = entry.image {
                Image(nsImage: image).renderingMode(.template).frame(width: 18)
              }
              Text(entry.title)
              Spacer()
              if !entry.keyEquivalent.isEmpty {
                Text("⌘" + entry.keyEquivalent.uppercased()).foregroundStyle(.secondary)
              }
            }.padding(.horizontal, 10).frame(height: 31)
              .background(
                .white.opacity(hover == index ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 8)
              )
              .animation(reduced ? nil : VeylMotion.hover, value: hover == index)
              .contentShape(Rectangle())
          }.buttonStyle(.plain).disabled(!entry.isEnabled)
            .onHover { inside in
              if inside { hover = index } else if hover == index { hover = nil }
            }
        }
      }
    }.padding(10).frame(width: 266).environment(\.colorScheme, .dark)
  }
}
