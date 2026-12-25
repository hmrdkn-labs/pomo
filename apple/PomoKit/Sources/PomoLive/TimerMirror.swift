import Foundation
import PomoUI

/// The system side of the Live Activity (ActivityKit in the app, a fake in tests).
public protocol LiveActivityShowing: Sendable {
    /// Starts, updates or ends the activity so that it shows `timer`, observed at `nowMs`.
    func update(timer: TimerState, nowMs: Int64) async
}

/// The Home Screen widget's side (the App Group and WidgetKit in the app, a fake in tests).
public protocol SnapshotWriting: Sendable {
    func write(status: Status) async
}

/// Keeps everything that shows the Timer outside the app in step with it: the pending notification, the Live
/// Activity and the widget. The app and the Lock Screen button share one.
public actor TimerMirror {
    private let status: @Sendable () async -> Status?
    private let notifications: NotificationCoordinator
    private let activity: any LiveActivityShowing
    private let snapshots: any SnapshotWriting
    private var running: Task<Void, Never>?
    private var waiting: Task<Void, Never>?

    public init(
        status: @escaping @Sendable () async -> Status?, notifications: any NotificationScheduling,
        activity: any LiveActivityShowing, snapshots: any SnapshotWriting
    ) {
        self.status = status; self.notifications = NotificationCoordinator(scheduler: notifications)
        self.activity = activity; self.snapshots = snapshots
    }

    /// Call after every state change. Passes run one after the other, and each reads the Timer when its turn comes,
    /// so the newest state is always the last one shown. Returns after a pass that began after this call; callers
    /// that wait at the same time share one.
    public func reconcile() async {
        if let waiting { return await waiting.value }
        let pass = Task {
            await running?.value
            running = waiting
            waiting = nil
            await show()
        }
        waiting = pass
        await pass.value
    }

    private func show() async {
        guard let s = await status() else { return }
        await notifications.update(timer: s.timer, nowMs: s.nowMs)
        await activity.update(timer: s.timer, nowMs: s.nowMs)
        await snapshots.write(status: s)
    }
}
