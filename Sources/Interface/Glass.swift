import SwiftUI

enum VeylMotion {
  static let selection = Animation.spring(response: 0.30, dampingFraction: 0.92)
  static let change = Animation.easeInOut(duration: 0.20)
  static let hover = Animation.easeOut(duration: 0.13)
  static let press = Animation.easeOut(duration: 0.10)
  static let page = AnyTransition.asymmetric(
    insertion: .opacity.combined(with: .offset(y: 7)),
    removal: .opacity)
  static let row = AnyTransition.opacity.combined(with: .offset(y: 4))
}

extension View {
  func pressFeedback(_ pressed: Bool) -> some View {
    modifier(PressFeedback(pressed: pressed))
  }
}

private struct PressFeedback: ViewModifier {
  let pressed: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced
  func body(content: Content) -> some View {
    content
      .scaleEffect(pressed && !reduced ? 0.978 : 1)
      .opacity(pressed ? 0.82 : 1)
      .animation(reduced ? nil : VeylMotion.press, value: pressed)
  }
}

private struct WindowMaterial: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.blendingMode = .behindWindow
    view.material = .underWindowBackground
    return view
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct VeylBackdrop: View {
  var decoration: Double = 0.18
  @Environment(\.accessibilityReduceTransparency) private var opaque
  var body: some View {
    ZStack {
      #if !VEYL_STATIC_RENDER
        if !opaque { WindowMaterial() }
      #endif
      Color(white: 0.055).opacity(opaque ? 1 : 0.78)
      RadialGradient(
        colors: [.white.opacity(0.17), .clear], center: UnitPoint(x: 0.56, y: -0.2),
        startRadius: 0, endRadius: 560)
      Canvas { context, size in
        let w = size.width
        let h = size.height
        for i in 0..<3 {
          let d = CGFloat(i) * 0.07
          var curve = Path()
          curve.move(to: CGPoint(x: 0, y: h * (0.74 + d)))
          curve.addCurve(
            to: CGPoint(x: w, y: h * (0.06 + d)),
            control1: CGPoint(x: w * 0.39, y: h * (0.1 + d)),
            control2: CGPoint(x: w * 0.74, y: h * (0.65 - d)))
          context.stroke(
            curve,
            with: .linearGradient(
              Gradient(colors: [.clear, .white.opacity(0.12), .clear, .white.opacity(0.18)]),
              startPoint: .zero, endPoint: CGPoint(x: w, y: 0)), lineWidth: 0.8)
          curve.addLine(to: CGPoint(x: w, y: h))
          curve.addLine(to: CGPoint(x: 0, y: h))
          curve.closeSubpath()
          context.fill(
            curve,
            with: .linearGradient(
              Gradient(colors: [.white.opacity(0.09), .clear, .black.opacity(0.1)]),
              startPoint: CGPoint(x: w, y: 0), endPoint: CGPoint(x: w * 0.4, y: h)))
        }
      }
      .opacity(decoration)
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

extension View {
  func surface(radius: CGFloat, highlighted: Bool = false) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    return background(
      LinearGradient(
        colors: [
          .white.opacity(highlighted ? 0.18 : 0.085),
          .white.opacity(highlighted ? 0.1 : 0.035),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing), in: shape
    )
    .overlay(
      shape.strokeBorder(
        .linearGradient(
          colors: [.white.opacity(0.2), .white.opacity(0.04), .white.opacity(0.1)],
          startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8
      )
      .allowsHitTesting(false))
  }
}

struct MarkLens: View {
  var body: some View {
    ZStack {
      Circle().fill(
        .radialGradient(
          colors: [.white.opacity(0.24), .clear], center: .center, startRadius: 20, endRadius: 106))
      Circle().strokeBorder(
        .linearGradient(
          colors: [.white.opacity(0.42), .clear, .white.opacity(0.13)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
      )
      .frame(width: 188, height: 188)
      Image(nsImage: NSApp.applicationIconImage)
        .resizable().interpolation(.high).frame(width: 120, height: 120)
        .shadow(color: .black.opacity(0.4), radius: 9, y: 7)
        .frame(width: 158, height: 158).veylGlass(radius: 79)
    }.frame(width: 212, height: 212).accessibilityHidden(true)
  }
}

enum VeylColor {
  static let accent = Color(red: 0.24, green: 0.70, blue: 0.50)
  static let warning = Color(red: 0.96, green: 0.71, blue: 0.30)
}

struct StatusDot: View {
  let on: Bool
  var body: some View {
    Circle().fill(on ? VeylColor.accent : Color.white.opacity(0.3))
      .frame(width: 6, height: 6).accessibilityHidden(true)
  }
}

struct PageHeader: View {
  let title: String
  let subtitle: String
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(title).font(VeylLayout.pageTitle)
      Text(subtitle).font(.callout).foregroundStyle(.secondary)
    }
  }
}

struct SectionTitle: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.8)
      .foregroundStyle(.secondary).padding(.leading, 4)
      .accessibilityAddTraits(.isHeader)
  }
}

struct SettingsGroup<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionTitle(title)
      VStack(alignment: .leading, spacing: 12) { content() }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .surface(radius: 18)
    }
  }
}

struct SettingRow<Control: View>: View {
  let title: String
  let detail: String
  @ViewBuilder let control: () -> Control
  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.system(size: 13, weight: .medium))
        Text(detail).font(.caption).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 12)
      control()
    }
  }
}

struct HoverCard: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    HoverContent(configuration: configuration)
  }
  fileprivate struct HoverContent: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
      configuration.label
        .surface(radius: 16, highlighted: hovering)
        .offset(y: hovering && !reduced ? -1 : 0)
        .animation(reduced ? nil : VeylMotion.hover, value: hovering)
        .pressFeedback(configuration.isPressed)
        .onHover { hovering = $0 }
    }
  }
}

struct StatCard: View {
  let title: String
  let value: String
  let symbol: String
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 8) {
        Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(.secondary).frame(
          height: 20)
        Text(value).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        Text(title).font(.caption).foregroundStyle(.secondary)
      }.padding(14).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }.buttonStyle(HoverCard()).accessibilityElement(children: .combine)
  }
}

// Horizontal shake used to reject a wrong password.
struct Shake: GeometryEffect {
  var animatableData: CGFloat
  func effectValue(size: CGSize) -> ProjectionTransform {
    ProjectionTransform(CGAffineTransform(translationX: 7 * sin(animatableData * .pi * 6), y: 0))
  }
}

enum VeylLayout {
  static let dialogWidth: CGFloat = 280
  static let dialogRadius: CGFloat = 22
  static let inset: CGFloat = 24
  static let sectionSpacing: CGFloat = 16
  static let pageTitle = Font.system(size: 26, weight: .semibold)
  static let dialogTitle = Font.system(size: 18, weight: .semibold)
}

struct DialogIcon: View {
  let image: NSImage
  var body: some View {
    Image(nsImage: image).resizable().interpolation(.high)
      .frame(width: 68, height: 68).accessibilityHidden(true)
  }
}

extension View {
  func dialogSurface() -> some View {
    frame(width: VeylLayout.dialogWidth)
      .multilineTextAlignment(.center)
      .veylGlass(radius: VeylLayout.dialogRadius)
      .environment(\.colorScheme, .dark).tint(.white)
  }

  func passwordField() -> some View {
    textFieldStyle(.roundedBorder).controlSize(.large)
      .multilineTextAlignment(.leading).frame(minHeight: 32)
  }
}

struct VeylAction: ButtonStyle {
  let primary: Bool
  let dialog: Bool
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    let bright = enabled && primary
    return configuration.label
      .font(.system(size: 13, weight: .semibold))
      .lineLimit(1)
      .padding(.horizontal, 16)
      .frame(minWidth: dialog ? 106 : nil)
      .frame(height: 34)
      .foregroundStyle(bright ? Color.black : Color(white: enabled ? 1 : 0.72))
      .background(bright ? Color.white : Color.white.opacity(enabled ? 0.13 : 0.065), in: Capsule())
      .overlay(
        RoundedRectangle(cornerRadius: 17, style: .circular).strokeBorder(
          .white.opacity(enabled ? 0.21 : 0.10))
      )
      .contentShape(Capsule())
      .pressFeedback(configuration.isPressed)
  }
}

extension View {
  // Offscreen bitmap tests cannot composite native glass layers.
  private var useGlass: Bool {
    #if VEYL_STATIC_RENDER
      return false
    #else
      return !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    #endif
  }

  func veylButton(primary: Bool = false, dialog: Bool = false) -> some View {
    buttonStyle(VeylAction(primary: primary, dialog: dialog))
  }

  @ViewBuilder func veylGlass(radius: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    if #available(macOS 26, *), useGlass {
      self.glassEffect(.regular, in: shape)
    } else {
      self.background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.12)))
    }
  }
}
