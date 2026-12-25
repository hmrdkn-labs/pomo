import PomoCoreFFI
import PomoLive

extension PomoEngine {
    /// Pauses or resumes block `blockId` for the user, then brings what is shown outside the app in step. The button
    /// that asks may be out of date: when that block is not the live one, is over, or is already in the wanted state,
    /// nothing is written and it is no error. Returns whether the Timer changed.
    public func perform(_ action: BlockAction, blockId: String, then mirror: TimerMirror) async throws -> Bool {
        let result = Result { try change(action, blockId: blockId) }
        await mirror.reconcile()
        return try result.get()
    }

    private func change(_ action: BlockAction, blockId: String) throws -> Bool {
        let (from, command): (CoreTimerStatus, CoreCommand) = switch action {
        case .pause: (.running, .pause)
        case .resume: (.paused, .resume)
        }
        do {
            let timer = try core.timer()
            guard timer.block?.id == blockId, timer.status == from else { return false }
            _ = try core.send(command: command, source: "user", commandKey: nil)
            return true
        } catch CoreError.InvalidState {
            return false  // Something else came first.
        } catch {
            throw apiError(error)
        }
    }
}
