import Foundation
import Testing
@testable import TelekinCore

// The effect menu as the Core describes it (spec 1.8.2, R11): titles, symbols, order, checkmark and the Ignore rule.

private func lines(_ menu: EffectMenu) -> [String] {
    menu.entries.map { entry in
        switch entry {
        case let .item(item): "\(item.title) [\(item.symbol)]\(item.selected ? " ✓" : "")"
        case let .section(title, items): title + " ▸ " + items.map { "\($0.title)\($0.selected ? " ✓" : "")" }.joined(separator: ", ")
        case .divider: "---"
        }
    }
}

@Test func theEffectMenuInAllAppsHasNoIgnore() {
    #expect(lines(EffectMenu.make(current: nil, inApp: false)) == [
        "Key Combination [keyboard]", "Mission Control [rectangle.3.group]", "Left Click [cursorarrow.click]",
        "Right Click [cursorarrow.click.2]", "Middle Click [cursorarrow.click]", "---",
        "Free Stick Only ▸ Move Mouse, Scroll",
    ])
}

@Test func inAnAppsViewIgnoreComesLastAfterADivider() {
    let menu = lines(EffectMenu.make(current: nil, inApp: true))
    #expect(menu.suffix(2) == ["---", "Ignore [nosign]"])
    #expect(menu.count == 9)
}

@Test func aRowThatAlreadyIgnoresStillShowsIgnoreUnderAllApps() {
    let menu = lines(EffectMenu.make(current: .ignore, inApp: false))
    #expect(menu.suffix(2) == ["---", "Ignore [nosign] ✓"])
}

@Test func theCurrentEffectAloneIsChecked() {
    #expect(lines(EffectMenu.make(current: .rightClick, inApp: true)).filter { $0.contains("✓") }
            == ["Right Click [cursorarrow.click.2] ✓"])
    #expect(lines(EffectMenu.make(current: .scroll, inApp: false))[6] == "Free Stick Only ▸ Move Mouse, Scroll ✓")
}

@Test func everyEffectHasATitleAndASymbol() {
    #expect(Effect.allCases.map(effectLabel) == ["Key Combination", "Mission Control", "Left Click", "Right Click",
                                                 "Middle Click", "Move Mouse", "Scroll", "Ignore"])
    #expect(effectSymbol(.mouseMove) == "arrow.up.and.down.and.arrow.left.and.right")
}
