import AppKit
import SwiftUI
import TelekinCore
import UniformTypeIdentifiers

extension UTType {
    /// A dragged mapping row: its id, visible to Telekin's own process only (`only_its_own_row`). Declared in
    /// Info.plist; nothing from another app conforms to it, so such a drag is refused.
    static let mappingRow = UTType(exportedAs: "de.kbct.autoforge.telekin.mapping-row")
}

/// What the views know of the apps on this Mac; the composition root fills it from the Edge (R5: views call no
/// system API).
struct AppDirectory {
    /// The apps running now that have a Dock icon.
    var running: () -> [RunningApp]
    /// The app's icon; the generic app icon while the app can't be found.
    var icon: (String) -> NSImage

    static let none = AppDirectory(running: { [] }, icon: { _ in NSImage() })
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
    /// "“Claude” already has a mapping for ZR + A."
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
    /// The id this drop carries, the target scope, and whether it copies. The id is checked by the receiver.
    let drop: (UUID?, String?, Bool) -> Void

    private static let font = NSFont.systemFont(ofSize: 12)

    var body: some View {
        GeometryReader { geometry in
            let (shown, hidden) = split(width: geometry.size.width)
            HStack(spacing: 2) {
                item(.allApps, label: "All Apps", icon: nil, count: 0)
                ForEach(shown, id: \.bundleID) { app in
                    item(.app(app.bundleID), label: app.name, icon: directory.icon(app.bundleID), count: counts[app.bundleID] ?? 0)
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
        .onDrop(of: [.mappingRow], delegate: ScopeDrop(target: target, dragged: dragged, dropTarget: $dropTarget, drop: drop))
    }

    private func overflow(_ hidden: [KnownApp]) -> some View {
        Menu {
            ForEach(hidden, id: \.bundleID) { app in
                let count = counts[app.bundleID] ?? 0
                Button { scope = app.bundleID } label: {
                    Label { Text(count > 0 ? "\(app.name)  \(count)" : app.name) } icon: { Image(nsImage: directory.icon(app.bundleID)) }
                }
            }
        } label: {
            Text("»").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 6)
        }
        .chipMenu()
        .help("More Apps")
    }

    private var addMenu: some View {
        Menu {
            if addable.isEmpty {
                Text("No Other Apps Running")
            }
            ForEach(addable, id: \.bundleID) { app in
                Button { add(app) } label: {
                    Label { Text(app.name) } icon: { Image(nsImage: directory.icon(app.bundleID)) }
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
        func fits(_ apps: [KnownApp], reserve: CGFloat) -> Bool {
            fixed + reserve + apps.reduce(0) { $0 + Self.width(of: $1.name, count: counts[$1.bundleID] ?? 0, icon: true) } <= width
        }
        if fits(apps, reserve: 0) { return (apps, []) }
        var shown: [KnownApp] = []
        for app in apps {
            guard fits(shown + [app], reserve: overflowWidth) else { break }
            shown.append(app)
        }
        if let selected = apps.first(where: { $0.bundleID == scope }), !shown.contains(selected) {
            while !shown.isEmpty, !fits(shown + [selected], reserve: overflowWidth) { shown.removeLast() }
            shown.append(selected)
        }
        return (shown, apps.filter { !shown.contains($0) })
    }

    private static func width(of name: String, count: Int, icon: Bool) -> CGFloat {
        let text = (name as NSString).size(withAttributes: [.font: font]).width
        let number = count > 0 ? ("\(count)" as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11)]).width + 5 : 0
        return ceil(text + number + (icon ? 19 : 0) + 18 + 2)
    }
}

/// Takes a dragged row on one scope bar item: highlights it and proposes copy or move from ⌥ and ⌘.
private struct ScopeDrop: DropDelegate {
    let target: ScopeTarget
    let dragged: Mapping?
    @Binding var dropTarget: ScopeTarget?
    let drop: (UUID?, String?, Bool) -> Void

    private var copies: Bool {
        let flags = NSEvent.modifierFlags
        return dropCopies(to: target.app, option: flags.contains(.option), command: flags.contains(.command))
    }

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.mappingRow]) && dragged.map { $0.forApp != target.app } ?? false
    }
    func dropEntered(info: DropInfo) { if validateDrop(info: info) { dropTarget = target } }
    func dropExited(info: DropInfo) { if dropTarget == target { dropTarget = nil } }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        validateDrop(info: info) ? DropProposal(operation: copies ? .copy : .move) : DropProposal(operation: .forbidden)
    }
    func performDrop(info: DropInfo) -> Bool {
        dropTarget = nil
        guard validateDrop(info: info), let provider = info.itemProviders(for: [.mappingRow]).first else { return false }
        // Read now: the keys may be let go before the payload arrives.
        let copies = copies, app = target.app, drop = drop
        _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.mappingRow.identifier) { data, _ in
            let id = data.flatMap { UUID(uuidString: String(decoding: $0, as: UTF8.self)) }
            DispatchQueue.main.async { drop(id, app, copies) }
        }
        return true
    }
}

/// The hint above the general rows of an app without mappings on this device type (`layers.scope.app.empty`).
struct AppHint: View {
    let name: String

    var body: some View {
        VStack(spacing: 3) {
            Text("No Mappings for \(name)").font(.system(size: 14, weight: .semibold))
            Text("Press + and then the buttons on your controller. The mappings from All Apps below keep working.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.init(top: 18, leading: 20, bottom: 6, trailing: 20))
    }
}
