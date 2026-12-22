import Testing
@testable import NotchCore

struct TrayNameTests {
    @Test func isolatesTheNameSoItReadsInItsOwnDirection() {
        #expect(TrayName.display("تقرير.pdf") == "\u{2068}تقرير.pdf\u{2069}")
    }
}
