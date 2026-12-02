import Testing
import TelekinCore

// UI.yaml layers.follow scroll: only when the row is not fully visible.

private let viewport = VerticalExtent(top: 100, bottom: 500)
private func row(_ top: Double, _ height: Double = 36) -> VerticalExtent { VerticalExtent(top: top, bottom: top + height) }

@Test func aRowFullyInsideTheViewportStaysWhereItIs() {
    #expect(!rowNeedsScroll(row: row(200, 36), viewport: viewport))
    #expect(!rowNeedsScroll(row: row(100, 400), viewport: viewport), "exactly the viewport")
}

@Test func aRowCutOffAtAnyEdgeScrolls() {
    #expect(rowNeedsScroll(row: row(90, 36), viewport: viewport), "cut at the top")
    #expect(rowNeedsScroll(row: row(480, 36), viewport: viewport), "cut at the bottom")
    #expect(rowNeedsScroll(row: row(600, 36), viewport: viewport), "below")
    #expect(rowNeedsScroll(row: row(0, 36), viewport: viewport), "above")
}

@Test func aHalfPointOfRoundingDoesNotScroll() {
    #expect(!rowNeedsScroll(row: row(99.6, 36), viewport: viewport))
    #expect(rowNeedsScroll(row: row(98, 36), viewport: viewport))
}

@Test func aRowTheViewCannotPlaceScrolls() {
    #expect(rowNeedsScroll(row: nil, viewport: viewport), "not built yet (lazy)")
    #expect(rowNeedsScroll(row: row(200, 36), viewport: nil), "no viewport known")
}
