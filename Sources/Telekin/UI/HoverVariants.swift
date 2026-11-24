import SwiftUI

/// Switches for one live measuring session of the rows' hover cost: each leaves out one candidate part of a row.
/// Read once at launch from `--hover-variants=a,b` or the environment variable `TELEKIN_HOVER_VARIANTS`; names:
/// `tooltips`, `drag`, `menu`, `switch`, `geometry`, `all`. Nothing set: nothing changes. Never touches the settings.
// TODO(refactor): remove with the measuring session once the cause is found.
enum HoverVariants {
    static let off: Set<String> = {
        let prefix = "--hover-variants="
        let fromArgument = CommandLine.arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        let raw = fromArgument ?? ProcessInfo.processInfo.environment["TELEKIN_HOVER_VARIANTS"] ?? ""
        let names = Set(raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        return names.contains("all") ? ["tooltips", "drag", "menu", "switch", "geometry"] : names
    }()
    static let tooltips = !off.contains("tooltips")
    static let drag = !off.contains("drag")
    static let menu = !off.contains("menu")
    static let switchControl = !off.contains("switch")
    static let geometry = !off.contains("geometry")
}

extension View {
    @ViewBuilder func rowHelp(_ text: String) -> some View {
        if HoverVariants.tooltips { help(text) } else { self }
    }

    @ViewBuilder func rowDrag(_ data: @escaping () -> NSItemProvider) -> some View {
        if HoverVariants.drag { onDrag(data) } else { self }
    }

    @ViewBuilder func rowContextMenu<M: View>(@ViewBuilder _ menu: () -> M) -> some View {
        if HoverVariants.menu { contextMenu(menuItems: menu) } else { self }
    }
}
