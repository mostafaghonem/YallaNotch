import AppKit

/// What the tray asks of AirDrop. Behind a protocol, so that nothing but the real app ever opens it.
protocol AirDropSharing: AnyObject {
    /// Whether AirDrop could send these now. Shows nothing.
    func canShare(_ urls: [URL]) -> Bool
    /// Opens the AirDrop window. `completion` is called once, with nil when the files were sent.
    func share(_ urls: [URL], completion: @escaping (Error?) -> Void)
}

final class SystemAirDrop: NSObject, AirDropSharing, NSSharingServiceDelegate {
    /// The services that are open. Each holds its delegate weakly, so both are kept here.
    private var open: [ObjectIdentifier: (service: NSSharingService, completion: (Error?) -> Void)] = [:]

    func canShare(_ urls: [URL]) -> Bool {
        NSSharingService(named: .sendViaAirDrop)?.canPerform(withItems: urls) ?? false
    }

    func share(_ urls: [URL], completion: @escaping (Error?) -> Void) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            completion(CocoaError(.featureUnsupported))
            return
        }
        service.delegate = self
        open[ObjectIdentifier(service)] = (service, completion)
        // The app is never active by itself, and the user has just asked for this window.
        NSApplication.shared.activate()
        service.perform(withItems: urls)
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        finish(sharingService, error: nil)
    }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
        finish(sharingService, error: error)
    }

    private func finish(_ service: NSSharingService, error: Error?) {
        open.removeValue(forKey: ObjectIdentifier(service))?.completion(error)
    }
}
