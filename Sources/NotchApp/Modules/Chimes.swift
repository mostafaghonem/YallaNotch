import AppKit

/// The sounds that come by themselves, which never play together: a prayer's wins.
enum Chimes {
    private static let timer = NSSound(named: "Glass")
    private static var isPrayerPlaying = false

    static func timerFinished() {
        if !isPrayerPlaying { timer?.play() }
    }

    static func prayerBegan() {
        timer?.stop()
        isPrayerPlaying = true
    }

    static func prayerEnded() {
        isPrayerPlaying = false
    }
}
