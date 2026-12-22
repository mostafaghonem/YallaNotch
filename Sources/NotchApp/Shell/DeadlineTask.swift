import Foundation

/// One pending wake-up. Scheduling again replaces it.
final class DeadlineTask {
    private var task: Task<Void, Never>?

    func schedule(_ deadline: Date?, action: @escaping () -> Void) {
        cancel()
        guard let deadline else { return }
        task = Task {
            try? await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
