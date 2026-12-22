import Combine
import SwiftUI

private final class Artwork {
  static let shared = Artwork()
  let cache = NSCache<NSString, NSImage>()
  init() { cache.countLimit = 100 }
  func icon(_ path: String) -> NSImage {
    if let hit = cache.object(forKey: path as NSString) { return hit }
    let image = NSWorkspace.shared.icon(forFile: path)
    cache.setObject(image, forKey: path as NSString)
    return image
  }
}

struct Dashboard: View {
  @ObservedObject var guardian: Guardian
  enum Page { case overview, apps, settings }
  @State var page: Page = .overview
  var navigation = PassthroughSubject<Page, Never>()
  @Namespace private var selection
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovered: Page?
  @FocusState private var searching: Bool
  @State private var query = ""
  @State private var removing: Entry?
  private static let suggestions = [
    "/System/Applications/Messages.app", "/System/Applications/Photos.app",
    "/System/Applications/Mail.app", "/System/Applications/Notes.app", "/Applications/Safari.app",
    "/System/Applications/Calendar.app", "/System/Applications/FaceTime.app",
    "/System/Applications/Reminders.app",
  ].compactMap { path -> Entry? in
    let url = URL(fileURLWithPath: path)
    guard let id = Bundle(url: url)?.bundleIdentifier else { return nil }
    return Entry(id: id, name: url.deletingPathExtension().lastPathComponent, path: path)
  }

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      VStack(spacing: 0) {
        if guardian.paused {
          HStack {
            Label("Protection paused", systemImage: "lock.open")
            Spacer()
            Button("Resume and Lock") { guardian.seal() }.veylButton()
          }.padding(.horizontal, 24)
        }
        if !guardian.message.isEmpty { banner }
        ZStack {
          Group {
            switch page {
            case .overview: overview
            case .apps: library
            case .settings: SettingsView(guardian: guardian)
            }
          }
          .id(page)
          .transition(reduceMotion ? .identity : VeylMotion.page)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : VeylMotion.change, value: page)
      }.padding(.top, 22).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .onReceive(navigation) { navigate($0) }
    .frame(minWidth: 800, minHeight: 540)
    .background { VeylBackdrop(decoration: page == .overview ? 1 : 0.18) }
    .ignoresSafeArea()
    .environment(\.colorScheme, .dark).tint(VeylColor.accent)
    .alert(item: $removing) { entry in
      Alert(
        title: Text("Remove \(entry.name)?"), message: Text("Veyl will stop protecting this app."),
        primaryButton: .destructive(Text("Remove")) {
          guardian.apps.removeAll { $0.id == entry.id }
          guardian.resetSessions()
        }, secondaryButton: .cancel())
    }
  }

  // MARK: Chrome

  private var status: String {
    let n = guardian.count
    if guardian.paused { return "Protection paused" }
    if n == 0 { return "Not protecting yet" }
    return "Protecting \(n) app" + (n == 1 ? "" : "s")
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
          Text("Veyl").font(.system(size: 20, weight: .semibold))
          HStack(spacing: 5) {
            StatusDot(on: guardian.count > 0)
            Text(status).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
          }
        }
      }.padding(.leading, 4).padding(.bottom, 24)
      tab("Overview", "shield.lefthalf.filled", .overview)
      tab("Applications", "square.grid.2x2", .apps)
      tab("Settings", "gearshape", .settings)
      Spacer()
      Button {
        guardian.seal()
      } label: {
        Label("Lock All Now", systemImage: "lock.fill")
          .frame(maxWidth: .infinity)
      }.veylButton().disabled(guardian.count == 0).keyboardShortcut("l")
        .help("Hide every protected app and require authentication again (⌘L)")
    }
    .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 16)
    .frame(width: 208).veylGlass(radius: 22).padding(10).padding(.top, 20)
  }

  private var banner: some View {
    HStack(spacing: 10) {
      Image(systemName: "info.circle.fill").foregroundStyle(VeylColor.warning)
      Text(guardian.message).font(.callout).fixedSize(horizontal: false, vertical: true)
      Spacer()
      if guardian.loginNeedsApproval {
        Button("Open Login Items") { guardian.openLoginItems() }.veylButton()
      }
      Button("Dismiss") { guardian.message = "" }.veylButton()
    }.padding(12).surface(radius: 14).padding(.horizontal, VeylLayout.inset)
  }

  private func navigate(_ destination: Page) {
    guard destination != page else { return }
    searching = false
    withAnimation(reduceMotion ? nil : VeylMotion.selection) {
      page = destination
    }
  }

  private func tab(_ name: String, _ symbol: String, _ value: Page) -> some View {
    Button {
      navigate(value)
    } label: {
      HStack(spacing: 11) {
        Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 22)
        Text(name).font(.system(size: 13, weight: .medium))
        Spacer()
      }
      .foregroundStyle(page == value ? Color.white : Color.white.opacity(0.72))
      .padding(.horizontal, 12).frame(height: 40)
      .background {
        if page == value {
          Color.clear.surface(radius: 12, highlighted: true)
            .matchedGeometryEffect(id: "selection", in: selection)
        } else if hovered == value {
          RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.065))
        }
      }
      .animation(reduceMotion ? nil : VeylMotion.hover, value: hovered == value)
      .onHover { inside in
        if inside { hovered = value } else if hovered == value { hovered = nil }
      }
      .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityAddTraits(value == page ? .isSelected : [])
  }

  // MARK: Overview

  private var lockSummary: String {
    switch guardian.grace {
    case 0: return "Immediately"
    case 1..<60: return "After \(guardian.grace) sec"
    default: return "After \(guardian.grace / 60) min"
    }
  }
  private var methodSummary: String {
    guardian.passwordOnly ? "Veyl password" : guardian.hasPassword ? "Mac or Veyl" : "Mac account"
  }

  private var overview: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      MarkLens()
      Text(
        guardian.paused
          ? "Protection is paused"
          : guardian.count == 0 ? "Keep your apps private" : "Your apps are protected"
      )
      .font(.system(size: 30, weight: .semibold)).padding(.top, 10)
      Text(
        guardian.paused
          ? "Resume protection to lock your selected apps."
          : guardian.count == 0
            ? "Choose the apps that should ask for authentication before they open."
            : "They ask for authentication each time you come back to them."
      )
      .font(.system(size: 14)).foregroundStyle(.secondary).padding(.top, 8)
      Button {
        navigate(.apps)
      } label: {
        Label(
          guardian.apps.isEmpty ? "Choose Apps" : "Manage Apps",
          systemImage: guardian.apps.isEmpty ? "plus" : "square.grid.2x2")
      }.veylButton(primary: true).padding(.top, 22)
      HStack(spacing: 12) {
        StatCard(title: "Protected", value: "\(guardian.count)", symbol: "lock.shield") {
          navigate(.apps)
        }
        StatCard(title: "Locks", value: lockSummary, symbol: "timer") { navigate(.settings) }
        StatCard(title: "Unlock with", value: methodSummary, symbol: "touchid") {
          navigate(.settings)
        }
      }.frame(maxWidth: 560).padding(.top, 30)
      Spacer(minLength: 0)
    }.multilineTextAlignment(.center).padding(VeylLayout.inset)
  }

  // MARK: Applications

  private var library: some View {
    let ids = Set(guardian.apps.map(\.id))
    let matches: (Entry) -> Bool = {
      query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
    }
    let entries = guardian.apps.filter(matches).sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
    let available = Self.suggestions.filter { !ids.contains($0.id) && matches($0) }
    return VStack(alignment: .leading, spacing: VeylLayout.sectionSpacing) {
      HStack {
        PageHeader(
          title: "Applications",
          subtitle: guardian.paused
            ? "Protection paused"
            : guardian.count == 0
              ? "Choose which apps require authentication."
              : "\(guardian.count) protected  ·  Locks " + lockSummary.lowercased())
        Spacer()
        Button {
          guardian.add()
        } label: {
          Label("Add Apps", systemImage: "plus")
        }.veylButton(primary: true).keyboardShortcut("n")
      }
      searchField
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 8) {
          if guardian.apps.isEmpty && query.isEmpty { emptyState }
          ForEach(entries) { entry in
            row(entry).transition(reduceMotion ? .identity : VeylMotion.row)
          }
          if !available.isEmpty {
            SectionTitle("Suggested").padding(.top, 10)
            LazyVGrid(
              columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
              spacing: 8
            ) {
              ForEach(available) { entry in suggestion(entry) }
            }
          }
          if entries.isEmpty && available.isEmpty && !query.isEmpty {
            Text("No apps match “\(query)”. Use Add Apps to browse your Mac.")
              .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(24)
          }
        }.padding(.bottom, VeylLayout.inset)
          .animation(
            reduceMotion || !query.isEmpty ? nil : VeylMotion.change, value: guardian.apps.count)
      }
    }.padding(.horizontal, VeylLayout.inset).padding(.top, VeylLayout.inset)
  }

  private var searchField: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
      TextField("Search apps", text: $query).textFieldStyle(.plain).focused($searching)
      if !query.isEmpty {
        Button {
          query = ""
          searching = true
        } label: {
          Image(systemName: "xmark.circle.fill")
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
      }
    }.padding(.horizontal, 14).frame(height: 38).surface(radius: 19)
      .overlay(
        Capsule().strokeBorder(VeylColor.accent.opacity(searching ? 0.6 : 0)).allowsHitTesting(
          false))
  }

  private var emptyState: some View {
    VStack(spacing: 8) {
      Image(systemName: "lock.open").font(.system(size: 28, weight: .light)).foregroundStyle(
        .secondary)
      Text("No protected apps yet").font(.headline)
      Text("Pick a suggestion below, or use Add Apps to choose any app.")
        .font(.callout).foregroundStyle(.secondary)
    }.frame(maxWidth: .infinity).padding(24).surface(radius: 16)
  }

  private func suggestion(_ entry: Entry) -> some View {
    Button {
      guardian.include([URL(fileURLWithPath: entry.path)])
    } label: {
      HStack(spacing: 11) {
        Image(nsImage: Artwork.shared.icon(entry.path)).resizable().frame(width: 30, height: 30)
        Text(entry.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
        Spacer()
        Image(systemName: "plus.circle.fill").font(.system(size: 18)).foregroundStyle(
          .white.opacity(0.85))
      }.padding(.horizontal, 14).frame(height: 48).contentShape(Rectangle())
    }.buttonStyle(HoverCard()).accessibilityLabel("Protect " + entry.name)
  }

  private func row(_ entry: Entry) -> some View {
    HStack(spacing: 12) {
      Image(nsImage: Artwork.shared.icon(entry.path)).resizable().frame(width: 36, height: 36)
        .saturation(entry.enabled ? 1 : 0)
        .animation(reduceMotion ? nil : VeylMotion.change, value: entry.enabled)
      VStack(alignment: .leading, spacing: 3) {
        Text(entry.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
        HStack(spacing: 5) {
          StatusDot(on: entry.enabled && !guardian.paused)
          Text(entry.enabled && !guardian.paused ? "Protected" : "Paused").font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      Spacer()
      Toggle(
        "Protect " + entry.name,
        isOn: Binding(
          get: { entry.enabled },
          set: { value in
            guard let i = guardian.apps.firstIndex(where: { $0.id == entry.id }) else { return }
            guardian.apps[i].enabled = value
            guardian.resetSessions()
            if value { guardian.hideExisting(entry.id) }
          })
      ).toggleStyle(.switch).labelsHidden()
      Button {
        removing = entry
      } label: {
        Image(systemName: "trash").frame(width: 28, height: 28).contentShape(Rectangle())
      }.buttonStyle(.plain).foregroundStyle(.secondary)
        .help("Remove " + entry.name).accessibilityLabel("Remove " + entry.name)
    }.padding(.horizontal, 14).frame(height: 58).surface(radius: 16)
      .contextMenu {
        Button("Show in Finder") {
          NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)])
        }
        Button("Remove…") { removing = entry }
      }
  }
}
