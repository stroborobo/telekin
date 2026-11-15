import Foundation

/// Whether an app's `LSApplicationCategoryType` marks it as a game: the games
/// category or one of its subcategories (`public.app-category.*-games`), the
/// same marker macOS uses for Game Mode.
public func isGameCategory(_ category: String?) -> Bool {
    guard let category else { return false }
    let prefix = "public.app-category."
    guard category.hasPrefix(prefix) else { return false }
    let name = category.dropFirst(prefix.count)
    return name == "games" || (name.hasSuffix("-games") && name.count > "-games".count)
}

/// The 8-way direction of an analog stick (already past the dead zone; zero
/// means neutral), for a Joy-Con in simple stick mode that is held in the full
/// report mode. Each direction owns a 45° sector around its axis or diagonal.
public func hat(fromStick stick: StickVector) -> Hat? {
    guard stick.x != 0 || stick.y != 0 else { return nil }
    let order: [Hat] = [.right, .upRight, .up, .upLeft, .left, .downLeft, .down, .downRight]
    let sector = Int((atan2(stick.y, stick.x) / (.pi / 4)).rounded())
    return order[(sector + 8) % 8]
}
