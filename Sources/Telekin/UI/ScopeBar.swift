import AppKit
import SwiftUI
import TelekinCore

/// The icons of the apps on this Mac, as values: read when an app can come or go and handed to the views, which
/// never reach the system themselves.
struct AppDirectory {
    var icons: [String: NSImage]
    /// The generic app icon, for an app that can't be found.
    var fallback: NSImage

    static let none = AppDirectory(icons: [:], fallback: NSImage())

    /// The app's icon; the generic app icon while the app can't be found.
    func icon(_ bundleID: String) -> NSImage { icons[bundleID] ?? fallback }
}

/// An item of the scope bar a row can be dropped on: All Apps or one app.
enum ScopeTarget: Hashable {
    case allApps
    case app(String)

    init(_ app: String?) { self = app.map(ScopeTarget.app) ?? .allApps }
    var app: String? { if case let .app(id) = self { id } else { nil } }
}

/// A move or copy that waits for the user (`row.target_conflict`).
struct Placement: Identifiable {
    let id = UUID()
    let row: Mapping
    let target: String?
    let copy: Bool
    /// "“Notes” already has a mapping for ZR + A."
    let question: String
}

/// The scope bar below the toolbar: All Apps, the known apps with their count on this device type, "»" for the
/// apps that don't fit, and "+" to add a running app (`device_page.scope_picker`).
struct ScopeBar: View {
    @Binding var scope: String?
    let apps: [KnownApp]
    /// Mappings per app on this device type.
    let counts: [String: Int]
    let addable: [RunningApp]
    let directory: AppDirectory
    /// The row being dragged, and where it is now (its scope); nil while nothing is dragged.
    let dragged: Mapping?
    @Binding var dropTarget: ScopeTarget?
    let add: (RunningApp) -> Void
    /// The id this drop carries, the row this drag carried when it was dropped, the target scope, and whether it copies;
    /// the receiver checks them with `droppedRow`.
    let drop: (UUID?, Mapping?, String?, Bool) -> Void
    /// Asks to remove an app (`device_page.scope_picker.items` context menu); the confirmation is the window's.
    var remove: (KnownApp) -> Void = { _ in }

    private static let font = NSFont.systemFont(ofSize: 12)

    var body: some View {
        GeometryReader { geometry in
            let (shown, hidden) = split(width: geometry.size.width)
            HStack(spacing: 2) {
                item(.allApps, label: "All Apps", icon: nil, count: 0)
                ForEach(shown, id: \.bundleID) { app in
                    item(.app(app.bundleID), label: app.shownName(), icon: directory.icon(app.bundleID), count: counts[app.bundleID] ?? 0)
                        .contextMenu {
                            ForEach(AppMenu.appContext(app), id: \.title) { item in
                                Button(item.title) {
                                    if case let .removeApp(id) = item.action, let known = apps.first(where: { $0.bundleID == id }) { remove(known) }
                                }
                                .disabled(!item.enabled)
                            }
                        }
                }
                if !hidden.isEmpty { overflow(hidden) }
                addMenu
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: geometry.size.height)
        }
        .frame(height: 30)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func item(_ target: ScopeTarget, label: String, icon: NSImage?, count: Int) -> some View {
        let selected = ScopeTarget(scope) == target
        let empty = target != .allApps && count == 0
        let targeted = dropTarget == target
        return Button { scope = target.app } label: {
            HStack(spacing: 5) {
                if let icon {
                    Image(nsImage: icon).resizable().frame(width: 14, height: 14).opacity(empty ? 0.4 : 1)
                }
                Text(label)
                if count > 0 {
                    Text("\(count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.tertiary)
                }
            }
            .font(.system(size: 12, weight: selected ? .medium : .regular))
            .foregroundStyle(selected || targeted ? AnyShapeStyle(.primary) : empty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background {
                if targeted {
                    RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.15))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1.5))
                } else if selected {
                    RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator, lineWidth: 0.5))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onDrop(of: [.mappingRow], delegate: ScopeDrop(
            target: target, dragged: dragged, accepts: { canDrop($0, onto: target.app) },
            highlighted: Binding(get: { dropTarget == target }, set: { if $0 { dropTarget = target } else if dropTarget == target { dropTarget = nil } }),
            drop: drop))
    }

    private func overflow(_ hidden: [KnownApp]) -> some View {
        Menu {
            ForEach(AppMenu.overflow(hidden: hidden, counts: counts), id: \.action) { item in
                if case let .select(id) = item.action {
                    Button { scope = id } label: {
                        Label { Text(item.title) } icon: { Image(nsImage: directory.icon(id)) }
                    }
                }
            }
        } label: {
            Text("»").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 6)
        }
        .chipMenu()
        .help("More Apps")
    }

    private var addMenu: some View {
        let menu = AppMenu.add(addable: addable)
        return Menu {
            if let empty = menu.emptyTitle {
                Text(empty)
            }
            ForEach(menu.items, id: \.action) { item in
                if case let .add(id) = item.action, let app = addable.first(where: { $0.bundleID == id }) {
                    Button { add(app) } label: {
                        Label { Text(item.title) } icon: { Image(nsImage: directory.icon(id)) }
                    }
                }
            }
        } label: {
            Image(systemName: "plus").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 3)
        }
        .chipMenu()
        .help("Add App")
        .accessibilityLabel("Add App")
    }

    /// The apps that fit the bar, in order, and the rest for "»"; the selected app always stays in the bar.
    private func split(width: CGFloat) -> (shown: [KnownApp], hidden: [KnownApp]) {
        let fixed = 24 + Self.width(of: "All Apps", count: 0, icon: false) + 30
        let overflowWidth: CGFloat = 26
        return splitApps(apps, selected: scope) { shown, overflow in
            fixed + (overflow ? overflowWidth : 0)
                + shown.reduce(0) { $0 + Self.width(of: $1.shownName(), count: counts[$1.bundleID] ?? 0, icon: true) } <= width
        }
    }

    private static func width(of name: String, count: Int, icon: Bool) -> CGFloat {
        let text = (name as NSString).size(withAttributes: [.font: font]).width
        let number = count > 0 ? ("\(count)" as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11)]).width + 5 : 0
        return ceil(text + number + (icon ? 19 : 0) + 18 + 2)
    }
}

/// Takes a dragged row on one scope bar item or one list area: highlights it and proposes copy or move from ⌥ and ⌘.
struct ScopeDrop: DropDelegate {
    let target: ScopeTarget
    let dragged: Mapping?
    /// Whether the target takes this row: the one rule in the core (`canDrop`, `ListArea.accepts`).
    let accepts: (Mapping) -> Bool
    @Binding var highlighted: Bool
    let drop: (UUID?, Mapping?, String?, Bool) -> Void

    private var copies: Bool {
        let flags = NSEvent.modifierFlags
        return dropCopies(to: target.app, option: flags.contains(.option), command: flags.contains(.command))
    }

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.mappingRow]) && dragged.map(accepts) ?? false
    }
    func dropEntered(info: DropInfo) { if validateDrop(info: info) { highlighted = true } }
    func dropExited(info: DropInfo) { highlighted = false }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        validateDrop(info: info) ? DropProposal(operation: copies ? .copy : .move) : DropProposal(operation: .forbidden)
    }
    func performDrop(info: DropInfo) -> Bool {
        highlighted = false
        guard validateDrop(info: info), let provider = info.itemProviders(for: [.mappingRow]).first else { return false }
        // Read now: the keys may be let go before the payload arrives.
        let copies = copies, app = target.app, drop = drop, carried = dragged
        _ = provider.loadDataRepresentation(for: .mappingRow) { data, _ in
            let id = data.flatMap { UUID(uuidString: String(decoding: $0, as: UTF8.self)) }
            DispatchQueue.main.async { drop(id, carried, app, copies) }
        }
        return true
    }
}

/// The hint above the general rows of an app without mappings on this device type (`layers.scope.app.empty`).
struct AppHint: View {
    let name: String
    /// The app includes the general mappings; if not, the last sentence says that nothing from All Apps works.
    var includesGeneral = true

    var body: some View {
        VStack(spacing: 3) {
            Text("No Mappings for \(name)").font(.system(size: 14, weight: .semibold))
            Text("Press + and then the buttons on your controller. "
                 + (includesGeneral ? "The mappings from All Apps below keep working." : "Nothing from All Apps works here."))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.init(top: 18, leading: 20, bottom: 6, trailing: 20))
    }
}
