import Testing

@testable import NotchCore

struct TabMemoryTests {
    @Test func openingOnTheCameraTabShowsHomeInstead() {
        #expect(TabMemory.tab(.camera, wasExpanded: false, isExpanded: true) == .home)
    }

    @Test(arguments: ModuleID.allCases.filter { $0 != .camera })
    func everyOtherTabIsRemembered(tab: ModuleID) {
        #expect(TabMemory.tab(tab, wasExpanded: false, isExpanded: true) == tab)
    }

    /// The surface is told that it is open again on every event.
    @Test func theCameraTabStaysWhileTheSurfaceStaysOpen() {
        #expect(TabMemory.tab(.camera, wasExpanded: true, isExpanded: true) == .camera)
    }

    /// Changing it here would show Home while the content fades out.
    @Test(arguments: [true, false])
    func closingChangesNothing(wasExpanded: Bool) {
        #expect(TabMemory.tab(.camera, wasExpanded: wasExpanded, isExpanded: false) == .camera)
    }

    @Test func aSelectedTabThatIsNotOfferedFallsBackToHome() {
        #expect(TabMemory.shown(.timer, offered: [.home, .timer]) == .timer)
        #expect(TabMemory.shown(.tray, offered: [.home, .timer]) == .home)
    }
}
