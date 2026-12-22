import Foundation
import Testing

@testable import NotchCore

/// Stands in for the system. The real service would change the user's login items.
@MainActor
private final class FakeLoginItem: LoginItemService {
    struct Refused: LocalizedError {
        var errorDescription: String? { "not allowed" }
    }

    var status: LoginItemStatus
    var failure: Refused?
    /// What the system reports after a switch; nil follows the request.
    var statusAfterSwitch: LoginItemStatus?
    private(set) var calls: [String] = []

    init(_ status: LoginItemStatus) {
        self.status = status
    }

    func register() throws { try change("register", to: .on) }
    func unregister() throws { try change("unregister", to: .off) }
    func openSystemSettings() { calls.append("open") }

    private func change(_ call: String, to new: LoginItemStatus) throws {
        calls.append(call)
        if let failure {
            status = statusAfterSwitch ?? status
            throw failure
        }
        status = statusAfterSwitch ?? new
    }
}

@MainActor
struct LaunchAtLoginTests {
    @Test(arguments: [
        (LoginItemStatus.off, false), (.on, true), (.requiresApproval, true), (.notFound, false),
    ])
    func theSwitchFollowsTheSystem(status: LoginItemStatus, isOn: Bool) {
        let model = LaunchAtLogin(service: FakeLoginItem(status))
        #expect(model.status == status)
        #expect(model.isOn == isOn)
        #expect(model.failure == nil)
    }

    @Test func switchingRegistersAndUnregisters() {
        let service = FakeLoginItem(.off)
        let model = LaunchAtLogin(service: service)
        model.setOn(true)
        #expect(model.status == .on)
        model.setOn(false)
        #expect(model.status == .off)
        #expect(service.calls == ["register", "unregister"])
    }

    @Test func aFailedSwitchShowsTheTruthAndSaysWhy() {
        let service = FakeLoginItem(.off)
        service.failure = .init()
        let model = LaunchAtLogin(service: service)
        model.setOn(true)
        #expect(!model.isOn)
        #expect(model.failure == "not allowed")
    }

    @Test func aRefusalThatOnlyNeedsApprovalIsNotAnError() {
        let service = FakeLoginItem(.off)
        service.failure = .init()
        service.statusAfterSwitch = .requiresApproval
        let model = LaunchAtLogin(service: service)
        model.setOn(true)
        #expect(model.status == .requiresApproval)
        #expect(model.failure == nil)
    }

    @Test func refreshingReadsTheSystemAgain() {
        let service = FakeLoginItem(.requiresApproval)
        let model = LaunchAtLogin(service: service)
        service.status = .on
        #expect(model.status == .requiresApproval)
        model.refresh()
        #expect(model.status == .on)
        #expect(service.calls == [])
    }

    @Test func refreshingDropsAnErrorThatNoLongerHolds() {
        let service = FakeLoginItem(.off)
        service.failure = .init()
        let model = LaunchAtLogin(service: service)
        model.setOn(true)
        model.refresh()
        #expect(model.failure == "not allowed")
        service.status = .on
        model.refresh()
        #expect(model.failure == nil)
    }

    @Test func theNextSwitchClearsTheError() {
        let service = FakeLoginItem(.off)
        service.failure = .init()
        let model = LaunchAtLogin(service: service)
        model.setOn(true)
        service.failure = nil
        model.setOn(true)
        #expect(model.failure == nil)
        #expect(model.isOn)
    }

    @Test func openingSystemSettingsAsksTheService() {
        let service = FakeLoginItem(.requiresApproval)
        LaunchAtLogin(service: service).openSystemSettings()
        #expect(service.calls == ["open"])
    }
}
