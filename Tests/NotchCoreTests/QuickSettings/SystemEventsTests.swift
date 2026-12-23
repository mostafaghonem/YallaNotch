import Foundation
import Testing

@testable import NotchCore

/// The events are only built and read here, never sent.
struct SystemEventsTests {
    private func code(_ text: String) -> UInt32 {
        text.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    @Test(arguments: [
        (DesktopSetting.darkMode, "aprp", "thme"), (DesktopSetting.dockAutohide, "dpas", "dahd"),
    ])
    func setsThePropertyOfThePreferences(setting: DesktopSetting, object: String, property: String) throws {
        let event = SystemEvents.event(setting, value: true)
        #expect(event.eventClass == code("core"))
        #expect(event.eventID == code("setd"))
        #expect(event.paramDescriptor(forKeyword: code("data"))?.booleanValue == true)
        let target = try #require(event.paramDescriptor(forKeyword: code("----")))
        #expect(target.descriptorType == code("obj "))
        #expect(target.forKeyword(code("seld"))?.typeCodeValue == code(property))
        let container = try #require(target.forKeyword(code("from")))
        #expect(container.forKeyword(code("seld"))?.typeCodeValue == code(object))
        #expect(container.forKeyword(code("from"))?.descriptorType == code("null"))
    }

    @Test func onlyNotPermittedIsARefusal() {
        #expect(SystemEvents.result(of: 0) == .sent)
        #expect(SystemEvents.result(of: -1743) == .refused)
        #expect(SystemEvents.result(of: -1712) == .noAnswer)
        #expect(SystemEvents.result(of: -600) == .failed)
    }

    @Test func readsThePermissionCheck() {
        #expect(SystemEvents.permission(of: 0) == .granted)
        #expect(SystemEvents.permission(of: -1743) == .refused)
        #expect(SystemEvents.permission(of: -1744) == .willAsk)
        #expect(SystemEvents.permission(of: -600) == .unknown)
    }
}
