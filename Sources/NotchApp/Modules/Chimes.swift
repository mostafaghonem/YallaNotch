import AppKit

/// The sounds that come by themselves, which never play together: a prayer's wins.
enum Chimes {
    private static let timer = NSSound(named: "Glass")
    private static var isPrayerPlaying = false
    /// Told when a prayer's sound begins and ends, for the radio, which is quiet meanwhile.
    static var prayerSoundChanged: ((_ isPlaying: Bool) -> Void)?

    static func timerFinished() {
        if !isPrayerPlaying { timer?.play() }
    }

    static func prayerBegan() {
        timer?.stop()
        isPrayerPlaying = true
        prayerSoundChanged?(true)
    }

    static func prayerEnded() {
        isPrayerPlaying = false
        prayerSoundChanged?(false)
    }
}
