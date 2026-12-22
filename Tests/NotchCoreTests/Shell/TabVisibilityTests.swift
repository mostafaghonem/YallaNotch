import Testing

@testable import NotchCore

struct TabVisibilityTests {
    @Test func nothingIsVisibleWhileClosed() {
        var visibility = TabVisibility()
        let change = visibility.update(tab: .camera, isExpanded: false)
        #expect(change == nil)
    }

    @Test func openingChangingAndClosingEachReportOnce() {
        var visibility = TabVisibility()
        let changes = [
            visibility.update(tab: .home, isExpanded: true),
            visibility.update(tab: .home, isExpanded: true),
            visibility.update(tab: .camera, isExpanded: true),
            visibility.update(tab: .camera, isExpanded: false),
            visibility.update(tab: .camera, isExpanded: false),
        ]
        #expect(changes == [
            .init(hidden: nil, shown: .home), nil, .init(hidden: .home, shown: .camera),
            .init(hidden: .camera, shown: nil), nil,
        ])
    }
}
