import Foundation

public enum MCPAlert {
    public static func make(text: String, now: Date, enabled: Bool) throws -> NotchAlert {
        guard enabled else { throw MCPFailure.alertsOff }
        return NotchAlert(
            kind: .aiMessage, symbol: "sparkles", message: text, trailing: "AI",
            tint: .neutral, createdAt: now)
    }
}
