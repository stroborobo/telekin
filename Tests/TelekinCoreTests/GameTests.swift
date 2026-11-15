import Testing
@testable import TelekinCore

@Test(arguments: ["public.app-category.games", "public.app-category.role-playing-games",
                  "public.app-category.action-games"])
func gameCategoriesCountAsGames(category: String) {
    #expect(isGameCategory(category))
}

@Test(arguments: [nil, "", "public.app-category.utilities", "public.app-category.games-foo",
                  "public.app-category.-games", "com.example.games", "public.app-category.developer-tools"] as [String?])
func otherCategoriesAreNoGames(category: String?) {
    #expect(!isGameCategory(category))
}

@Test func aNeutralStickHasNoHat() {
    #expect(hat(fromStick: .zero) == nil)
}

@Test(arguments: [
    (1.0, 0.0, Hat.right), (0.7, 0.7, .upRight), (0.0, 1.0, .up), (-0.7, 0.7, .upLeft),
    (-1.0, 0.0, .left), (-0.7, -0.7, .downLeft), (0.0, -1.0, .down), (0.7, -0.7, .downRight),
])
func theEightAxesGiveTheirHat(x: Double, y: Double, expected: Hat) {
    #expect(hat(fromStick: StickVector(x: x, y: y)) == expected)
}

@Test func sectorBordersSplitAt22AndAHalfDegrees() {
    #expect(hat(fromStick: StickVector(x: 1, y: 0.40)) == .right)
    #expect(hat(fromStick: StickVector(x: 1, y: 0.42)) == .upRight)
}
